#!/bin/bash
# Cloud Shell · Crea en Stripe el aviso de pagos (webhook) hacia cestalista.com
# con los mismos tipos de aviso que el de Lovable, y guarda su firma secreta
# DIRECTAMENTE en el servidor (no se enseña). Autorizado por Cristina 20/12.
# Los avisos de Lovable se quedan como están.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
E=/srv/cestalista/.env
export SK=$(grep -E "^STRIPE_SECRET_KEY_LIVE=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
python3 - <<'PY'
import os, json, re, urllib.request, urllib.parse, base64
SK=os.environ["SK"]; AUTH="Basic "+base64.b64encode((SK+":").encode()).decode()
URL="https://cestalista.com/api/public/payments/webhook?env=live"
def api(method, path, data=None):
    body = urllib.parse.urlencode(data, doseq=True).encode() if data else None
    r = urllib.request.Request("https://api.stripe.com/v1"+path, data=body, method=method, headers={"Authorization": AUTH})
    try:
        return json.load(urllib.request.urlopen(r, timeout=30))
    except urllib.error.HTTPError as e:
        return json.loads(e.read() or b"{}")
eps = api("GET", "/webhook_endpoints?limit=50").get("data", [])
if any(e["url"].startswith("https://cestalista.com/") for e in eps):
    print("   Ya existe un aviso hacia cestalista.com. No creo otro."); raise SystemExit
src = next((e for e in eps if "/api/public/payments/webhook" in e["url"]), None)
events = sorted(set((src or {}).get("enabled_events", []) + ["customer.subscription.created","customer.subscription.updated","customer.subscription.deleted","invoice.payment_failed","checkout.session.completed"]))
data = {"url": URL, "enabled_events[]": events, "description": "CestaLista servidor propio"}
if src and src.get("api_version"): data["api_version"] = src["api_version"]
r = api("POST", "/webhook_endpoints", data)
if "error" in r: print("   ERROR de Stripe:", r["error"].get("message","")[:160]); raise SystemExit(1)
sec = r.get("secret","")
if not sec.startswith("whsec_"): print("   ERROR: Stripe no ha dado la firma."); raise SystemExit(1)
f="/srv/cestalista/.env"; s=open(f).read()
old = re.search(r"(?m)^STRIPE_WEBHOOK_SECRET_LIVE=(.*)$", s)
if old and not re.search(r"(?m)^STRIPE_WEBHOOK_SECRET_LIVE_LOVABLE=", s):
    s = s.rstrip("\n")+"\nSTRIPE_WEBHOOK_SECRET_LIVE_LOVABLE="+old.group(1)+"\n"
s = re.sub(r"(?m)^STRIPE_WEBHOOK_SECRET_LIVE=.*$", lambda m: "STRIPE_WEBHOOK_SECRET_LIVE="+sec, s) if old else s.rstrip("\n")+"\nSTRIPE_WEBHOOK_SECRET_LIVE="+sec+"\n"
open(f,"w").write(s)
print("   Aviso creado ✅ ->", URL, "(%d tipos de aviso)" % len(events))
print("   Firma guardada en el servidor ✅ (no se enseña)")
PY
sudo systemctl restart cestalista; sleep 8
echo "   Prueba: un aviso falso tiene que ser rechazado -> $(curl -s -o /dev/null -w '%{http_code}' -X POST 'https://cestalista.com/api/public/payments/webhook?env=live' -H 'stripe-signature: t=1,v1=x' -d '{}')  (400 = bien, comprueba la firma)"
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
