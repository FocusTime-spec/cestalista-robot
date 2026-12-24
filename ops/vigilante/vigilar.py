"""
Vigilante externo de cestalista.com (24/12/2026). Corre en GitHub (fuera del
servidor), comprobando cada 5 minutos durante ~55 minutos por ejecución.
Si la web falla 2 veces seguidas: abre un aviso en GitHub y manda una
notificación push a la app CestaLista del iPhone de Cristina (por Apple, igual
que los avisos de la oficina). Cuando vuelve a funcionar, avisa también.
Los datos para el push están en el secreto ALERTA_PUSH (nunca en el código).
"""
import base64, json, os, time, urllib.request, urllib.error
from datetime import datetime
from zoneinfo import ZoneInfo

REPO = os.environ["GITHUB_REPOSITORY"]; GH = os.environ["GITHUB_TOKEN"]
DURACION = int(os.environ.get("DURACION_MIN", "55")) * 60
CADA = 300

def get(url, timeout=30):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "vigilante-cestalista"}), timeout=timeout) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, b""
    except Exception:
        return 0, b""

def comprobar():
    a, _ = get("https://cestalista.com/proximamente", 20)
    b, _ = get("https://cestalista.com/api/public/recipes", 30)
    s, body = get("https://cestalista.com/api/public/mercadona?q=leche", 40)
    try: n = len(json.loads(body).get("results", []))
    except Exception: n = 0
    c, _ = get("https://cestalista.com/db/auth/v1/health", 20)
    ok = a == 200 and b == 200 and n > 0 and c != 0 and c < 500
    que = []
    if a != 200: que.append("la web")
    if b != 200: que.append("las recetas")
    if n == 0: que.append("el buscador de precios")
    if c == 0 or c >= 500: que.append("la base de datos")
    print(f"{datetime.now(ZoneInfo('Europe/Madrid')):%H:%M} web={a} recetas={b} buscador={n} basedatos={c}", flush=True)
    return ok, que

def gh(method, path, data=None):
    req = urllib.request.Request(f"https://api.github.com/repos/{REPO}{path}", method=method,
        data=json.dumps(data).encode() if data is not None else None,
        headers={"Authorization": f"Bearer {GH}", "Accept": "application/vnd.github+json", "User-Agent": "vigilante-cestalista"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r: return json.loads(r.read() or b"null")
    except Exception as e:
        print("GitHub:", e); return None

def push(titulo, cuerpo):
    raw = os.environ.get("ALERTA_PUSH", "").strip()
    if not raw:
        print("Sin ALERTA_PUSH: no se manda push"); return
    try:
        cfg = json.loads(base64.b64decode(raw))
        import jwt, httpx
        pem = base64.b64decode(cfg["key_b64"]).decode()
        tok = jwt.encode({"iss": cfg["team"], "iat": int(time.time())}, pem, algorithm="ES256", headers={"kid": cfg["kid"]})
        body = {"aps": {"alert": {"title": titulo, "body": cuerpo}, "sound": "default", "interruption-level": "time-sensitive"}, "url": "/oficina"}
        print("Aparatos en el secreto:", len(cfg.get("tokens", [])), flush=True)
        with httpx.Client(http2=True, timeout=20) as cli:
            for t in cfg["tokens"]:
                r = cli.post(f"https://api.push.apple.com/3/device/{t}", json=body, headers={
                    "authorization": f"bearer {tok}", "apns-topic": cfg.get("topic", "com.cestalista.app"),
                    "apns-push-type": "alert", "apns-priority": "10", "apns-collapse-id": "caida-web"})
                print("push", r.status_code, r.text[:80])
    except Exception as e:
        print("Error mandando push:", repr(e)[:200])

def abiertos():
    return gh("GET", "/issues?state=open&labels=caida") or []

hora = lambda: datetime.now(ZoneInfo("Europe/Madrid")).strftime("%H:%M")
inicio = time.time(); fallos = 0
caido = len(abiertos()) > 0
if os.environ.get("PRUEBA_PUSH") == "1":
    print("Prueba de push: secreto presente =", bool(os.environ.get("ALERTA_PUSH", "").strip()), flush=True)
    push("🧪 Prueba del vigilante", "Si ves esto, el aviso de caída de la web te llegará al móvil.")
    raise SystemExit
while True:
    ok, que = comprobar()
    if ok:
        fallos = 0
        if caido:
            for i in abiertos():
                gh("POST", f"/issues/{i['number']}/comments", {"body": f"✅ Vuelve a funcionar ({hora()})."})
                gh("PATCH", f"/issues/{i['number']}", {"state": "closed"})
            push("✅ CestaLista vuelve a funcionar", f"Todo responde bien otra vez ({hora()}).")
            caido = False
    else:
        fallos += 1
        if fallos >= 2 and not caido:
            txt = ", ".join(que) or "la web"
            gh("POST", "/issues", {"title": "🔴 cestalista.com no responde", "labels": ["caida"],
                "body": f"Desde las {hora()} (hora de España) no responde bien: {txt}.\n\nAvisa a Claude. Las copias de seguridad diarias están en el servidor y en el almacén de Oracle «cestalista-copias»."})
            push("🚨 CestaLista no responde", f"Falla: {txt}. Desde las {hora()}. Avisa a Claude.")
            caido = True
    if time.time() - inicio + CADA + 60 > DURACION: break
    time.sleep(CADA if fallos == 0 else 60)
