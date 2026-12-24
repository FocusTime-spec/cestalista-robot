#!/bin/bash
# Cloud Shell · 24/12/2026 · Preparar la baja de Lovable:
#  1) Desactiva (sin borrar) los avisos de Stripe que apuntan a Lovable.
#  2) Copia el historial de precios antiguo (antes del 13/12, en la base de
#     Lovable) al historial del servidor propio, sin pisar lo que ya hay.
#     Antes hace una copia de seguridad del historial propio.
# No enseña ninguna clave.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
E=/srv/cestalista/.env; OLD=/srv/cestalista/.env.antes-fase2
g() { sudo grep -E "^$1=" ${2:-$E} | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
export SK=$(g STRIPE_SECRET_KEY_LIVE) LURL=$(g VITE_SUPABASE_URL $OLD) LKEY=$(g VITE_SUPABASE_PUBLISHABLE_KEY $OLD)
DBF=/srv/cestalista/datos/precios.db
OWNER=$(stat -c %U $DBF 2>/dev/null || echo root)
echo " [1/2] Avisos de Stripe que apuntan a Lovable"
python3 - <<'PY'
import os, json, base64, urllib.request, urllib.parse
AUTH = "Basic " + base64.b64encode((os.environ["SK"] + ":").encode()).decode()
def api(m, path, data=None):
    body = urllib.parse.urlencode(data).encode() if data else None
    r = urllib.request.Request("https://api.stripe.com/v1" + path, data=body, method=m, headers={"Authorization": AUTH})
    try: return json.load(urllib.request.urlopen(r, timeout=30))
    except urllib.error.HTTPError as e: return json.loads(e.read() or b"{}")
for w in api("GET", "/webhook_endpoints?limit=50").get("data", []):
    u = w["url"]
    if "lovable" in u:
        if w["status"] == "disabled": print("   ✅ ya estaba desactivado:", u[:60]); continue
        r = api("POST", f"/webhook_endpoints/{w['id']}", {"disabled": "true"})
        print(("   ✅ desactivado: " if r.get("status") == "disabled" else "   ❌ ERROR: ") + u[:60])
    else:
        print(("   ✅ sigue activo (el tuyo): " if w["status"] == "enabled" else "   ⚠️ " + w["status"] + ": ") + u[:60])
PY
echo ""
echo " [2/2] Historial de precios antiguo de Lovable → servidor propio"
if [ -z "$LURL" ] || [ -z "$LKEY" ]; then echo "   ❌ No encuentro los datos de la base de Lovable en la copia del .env"; exit 0; fi
sudo cp $DBF $DBF.antes-lovable-$(date +%Y%m%d%H%M) && echo "   Copia de seguridad del historial propio hecha."
sudo -u $OWNER -E python3 - <<'PY'
import os, json, sqlite3, urllib.request
URL = os.environ["LURL"].rstrip("/") + "/rest/v1/product_price_history"
H = {"apikey": os.environ["LKEY"], "Authorization": "Bearer " + os.environ["LKEY"]}
db = sqlite3.connect("/srv/cestalista/datos/precios.db")
db.execute("""CREATE TABLE IF NOT EXISTS price_history (product_key TEXT NOT NULL, supermarket TEXT NOT NULL, day TEXT NOT NULL,
  price REAL NOT NULL, product_name TEXT, size_value REAL, size_unit TEXT, PRIMARY KEY (product_key, supermarket, day))""")
antes = db.execute("select count(*) from price_history").fetchone()[0]
leidas = nuevas = 0; off = 0; PAGE = 1000; dias = set()
while True:
    q = URL + f"?select=product_key,supermarket,day,price,product_name,size_value,size_unit&order=day.asc,product_key.asc,supermarket.asc&limit={PAGE}&offset={off}"
    try:
        with urllib.request.urlopen(urllib.request.Request(q, headers=H), timeout=60) as r: rows = json.load(r)
    except urllib.error.HTTPError as e:
        print("   ❌ Lovable respondió", e.code, e.read().decode(errors="ignore")[:160]); break
    if not rows: break
    for x in rows:
        if x.get("price") is None: continue
        c = db.execute("INSERT OR IGNORE INTO price_history VALUES (?,?,?,?,?,?,?)",
            (x["product_key"], x["supermarket"], str(x["day"])[:10], x["price"], x.get("product_name"), x.get("size_value"), x.get("size_unit")))
        nuevas += c.rowcount; dias.add(str(x["day"])[:10])
    leidas += len(rows); off += PAGE; db.commit()
    if len(rows) < PAGE: break
db.commit()
despues = db.execute("select count(*) from price_history").fetchone()[0]
rng = db.execute("select min(day), max(day) from price_history").fetchone()
print(f"   Leídas de Lovable: {leidas} · copiadas nuevas: {nuevas} (las que ya estaban no se tocan)")
if dias: print(f"   Días copiados: del {min(dias)} al {max(dias)}")
print(f"   Historial propio: {antes} → {despues} precios, del {rng[0]} al {rng[1]}")
if leidas == 0: print("   ⚠️ Lovable no devolvió ninguna fila (puede que no deje leerla desde fuera). Pásale la captura a Claude.")
else: print("   ✅ Historial antiguo copiado.")
PY
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
