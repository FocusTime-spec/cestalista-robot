#!/bin/bash
# Cloud Shell · 24/12/2026 · Archiva en Stripe los precios y productos ANTIGUOS
# (Pro / Super Pro, 59,99 €, 7,99 €/mes, 25 €/mes…). Se quedan activos solo los
# 6 planes actuales (lookup keys cestalista_{minimo,ahorrador,max}_{yearly,monthly}).
# Archivar NO borra nada ni corta a nadie: las suscripciones que ya existan
# siguen igual; solo deja de poder contratarse. Usa la clave del servidor sin enseñarla.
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
def all_(path):
    out, after = [], None
    while True:
        q = path + ("&" if "?" in path else "?") + "limit=100" + (f"&starting_after={after}" if after else "")
        j = api("GET", q); out += j.get("data", [])
        if not j.get("has_more"): return out
        after = out[-1]["id"]
KEEP = {f"cestalista_{t}_{b}" for t in ("minimo", "ahorrador", "max") for b in ("yearly", "monthly")}
prices = all_("/prices?active=true&expand[]=data.product")
found = {p.get("lookup_key") for p in prices}
falta = KEEP - found
if falta:
    print("   ⛔ No encuentro estos planes actuales:", ", ".join(sorted(falta)), "→ no archivo nada."); raise SystemExit
keep_products = {p["product"]["id"] for p in prices if p.get("lookup_key") in KEEP}
subs = all_("/subscriptions?status=all")
vivas = {}
for s in subs:
    if s["status"] in ("active", "trialing", "past_due"):
        for it in s["items"]["data"]:
            vivas[it["price"]["id"]] = vivas.get(it["price"]["id"], 0) + 1
n = 0
for p in prices:
    if p.get("lookup_key") in KEEP: continue
    amt = (p.get("unit_amount") or 0) / 100
    per = {"month": "/mes", "year": "/año"}.get((p.get("recurring") or {}).get("interval"), "")
    nom = f"{p['product'].get('name','?')} · {amt:.2f} €{per}".replace(".", ",")
    r = api("POST", f"/prices/{p['id']}", {"active": "false"})
    extra = f" (sigue cobrando a {vivas[p['id']]} suscripción/es que ya existían)" if p["id"] in vivas else ""
    print(("   📦 archivado: " if r.get("id") else "   ERROR: ") + nom + extra)
    n += 1
for prod in all_("/products?active=true"):
    if prod["id"] in keep_products: continue
    r = api("POST", f"/products/{prod['id']}", {"active": "false"})
    print(("   📦 producto archivado: " if r.get("id") else "   ERROR producto: ") + prod.get("name", "?"))
print(f"\n   Precios antiguos archivados: {n}")
print("   Siguen activos (los 6 actuales):")
for p in prices:
    if p.get("lookup_key") in KEEP:
        amt = p["unit_amount"] / 100; per = "/mes" if p["recurring"]["interval"] == "month" else "/año"
        print(f"   ✅ {p['product']['name']} · {amt:.2f} €{per}".replace(".", ","))
PY
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
