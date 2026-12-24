#!/bin/bash
# Cloud Shell · 24/12/2026 · Conecta en el servidor propio las suscripciones de
# Stripe que siguen cobrándose pero cuya persona aún no tiene cuenta (o plan)
# allí desde la mudanza de Lovable. Para cada una:
#  - crea la cuenta con su correo, ya confirmada (sin contraseña: entrará con
#    Google o pidiendo una contraseña; Google se une sola a la cuenta por el correo),
#  - le pone su plan (la misma fila que crearía el aviso de Stripe),
#  - apunta en Stripe a qué cuenta pertenece (para renovaciones y cancelaciones).
# No cobra nada ni cambia el precio. Sin datos personales en este archivo.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -s' <<'IN'
E=/srv/cestalista/.env
g() { grep -E "^$1=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
export SK=$(g STRIPE_SECRET_KEY_LIVE) SRK=$(g SUPABASE_SERVICE_ROLE_KEY)
python3 - <<'PY'
import os, json, base64, urllib.request, urllib.parse, datetime
A = "Basic " + base64.b64encode((os.environ["SK"] + ":").encode()).decode()
SH = {"apikey": os.environ["SRK"], "Authorization": "Bearer " + os.environ["SRK"], "Content-Type": "application/json"}
def stripe(m, p, d=None):
    r = urllib.request.Request("https://api.stripe.com/v1" + p, method=m, headers={"Authorization": A},
        data=urllib.parse.urlencode(d).encode() if d else None)
    return json.load(urllib.request.urlopen(r, timeout=30))
def db(m, p, body=None, extra=None):
    r = urllib.request.Request("http://127.0.0.1:8000" + p, method=m, headers={**SH, **(extra or {})},
        data=json.dumps(body).encode() if body is not None else None)
    try:
        with urllib.request.urlopen(r, timeout=30) as x: t = x.read(); return x.status, (json.loads(t) if t.strip() else None)
    except urllib.error.HTTPError as e: return e.code, e.read().decode()[:200]
iso = lambda s: datetime.datetime.utcfromtimestamp(s).strftime("%Y-%m-%dT%H:%M:%SZ") if s else None
_, us = db("GET", "/auth/v1/admin/users?per_page=1000")
users = {(u.get("email") or "").lower(): u["id"] for u in (us or {}).get("users", [])}
n = 0
for st in ("active", "trialing", "past_due"):
    for s in stripe("GET", f"/subscriptions?status={st}&limit=100&expand[]=data.customer")["data"]:
        c = s["customer"]; email = (c.get("email") or "").lower()
        if not email: print("   ⚠️ Una suscripción sin correo: la dejo"); continue
        uid = users.get(email)
        if uid:
            code, rows = db("GET", f"/rest/v1/subscriptions?user_id=eq.{uid}&status=in.(active,trialing,past_due)&select=id")
            if code == 200 and rows: print("   ✅ Ya tenía cuenta y plan: no toco nada"); continue
        else:
            code, u = db("POST", "/auth/v1/admin/users", {"email": email, "email_confirm": True})
            if code not in (200, 201): print("   ❌ No pude crear la cuenta:", u); continue
            uid = u["id"]; users[email] = uid
            print("   ✅ Cuenta creada y confirmada")
        it = s["items"]["data"][0]; pr = it["price"]
        row = {"user_id": uid, "stripe_subscription_id": s["id"], "stripe_customer_id": c["id"],
               "product_id": pr["product"] if isinstance(pr["product"], str) else pr["product"]["id"],
               "price_id": pr.get("lookup_key") or pr["id"], "status": s["status"],
               "current_period_start": iso(it.get("current_period_start") or s.get("current_period_start")),
               "current_period_end": iso(it.get("current_period_end") or s.get("current_period_end")),
               "cancel_at_period_end": bool(s.get("cancel_at_period_end")), "environment": "live",
               "updated_at": datetime.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ")}
        code, r = db("POST", "/rest/v1/subscriptions?on_conflict=stripe_subscription_id", row, {"Prefer": "resolution=merge-duplicates,return=minimal"})
        if code not in (200, 201, 204): print("   ❌ No pude poner el plan:", r); continue
        stripe("POST", f"/subscriptions/{s['id']}", {"metadata[userId]": uid})
        stripe("POST", f"/customers/{c['id']}", {"metadata[userId]": uid})
        amt = (pr.get("unit_amount") or 0) / 100
        print(f"   ✅ Plan conectado ({amt:.2f} €), activo hasta el {row['current_period_end'][:10]} y se sigue renovando igual".replace(".", ",", 1))
        n += 1
print(f"\n   Suscripciones conectadas: {n}")
PY
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
