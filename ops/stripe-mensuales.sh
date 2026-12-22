#!/bin/bash
# Cloud Shell · Crea en Stripe los precios MENSUALES de los planes (en los
# mismos productos que los anuales): Mínimo 3,99 €/mes, Ahorrador 8,99 €/mes,
# Max 9,99 €/mes. Usa la clave del servidor sin enseñarla. Se puede repetir.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
export SK=$(grep -E "^STRIPE_SECRET_KEY_LIVE=" /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
python3 - <<'PY'
import os, json, base64, urllib.request, urllib.parse
AUTH = "Basic " + base64.b64encode((os.environ["SK"] + ":").encode()).decode()
def api(m, path, data=None):
    body = urllib.parse.urlencode(data, doseq=True).encode() if data else None
    r = urllib.request.Request("https://api.stripe.com/v1" + path, data=body, method=m, headers={"Authorization": AUTH})
    try: return json.load(urllib.request.urlopen(r, timeout=30))
    except urllib.error.HTTPError as e: return json.loads(e.read() or b"{}")
for tier, cents in [("minimo", 399), ("ahorrador", 899), ("max", 999)]:
    mk = f"cestalista_{tier}_monthly"
    if api("GET", "/prices?" + urllib.parse.urlencode({"lookup_keys[]": mk}))["data"]:
        print(f"   {mk}: ya existe ✅"); continue
    y = api("GET", "/prices?" + urllib.parse.urlencode({"lookup_keys[]": f"cestalista_{tier}_yearly", "expand[]": "data.product"}))["data"]
    if not y: print(f"   {tier}: ERROR no encuentro el precio anual"); continue
    y = y[0]
    d = {"product": y["product"]["id"], "currency": y["currency"], "unit_amount": cents,
         "recurring[interval]": "month", "lookup_key": mk, "nickname": f"{y['product']['name']} mensual"}
    if y.get("tax_behavior") and y["tax_behavior"] != "unspecified": d["tax_behavior"] = y["tax_behavior"]
    r = api("POST", "/prices", d)
    print(f"   {mk}: " + ("creado ✅ " + f"{cents/100:.2f} €/mes".replace('.', ',') if r.get("id") else "ERROR " + r.get("error", {}).get("message", "")[:120]))
PY
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
