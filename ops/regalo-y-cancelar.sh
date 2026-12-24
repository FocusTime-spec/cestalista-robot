#!/bin/bash
# Cloud Shell · 24/12/2026 · Pasa una cuenta a un plan GRATIS (regalo, 10 años) y
# CANCELA en Stripe su suscripción de pago, para que no se le cobre nunca más
# (sin devolución de lo ya pagado). Uso:
#   curl -s .../regalo-y-cancelar.sh | bash -s -- correo@gmail.com max
EMAIL="$1"; PLAN="${2:-max}"
case "$PLAN" in minimo|ahorrador|max) ;; *) echo "Plan no válido"; exit 1;; esac
[[ "$EMAIL" == *@*.* ]] || { echo "Escribe el correo detrás:  bash -s -- correo@gmail.com max"; exit 1; }
IP=$(cat ~/.cestalista-ip)
{ printf '%s\n%s\n' "$EMAIL" "$PLAN"; cat <<'IN'
E=/srv/cestalista/.env
g() { grep -E "^$1=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
export SK=$(g STRIPE_SECRET_KEY_LIVE) SRK=$(g SUPABASE_SERVICE_ROLE_KEY)
python3 - <<'PY'
import os, json, base64, urllib.request, urllib.parse, datetime
EM = os.environ["EM"].strip().lower(); PLAN = os.environ["PL"].strip()
A = "Basic " + base64.b64encode((os.environ["SK"] + ":").encode()).decode()
SH = {"apikey": os.environ["SRK"], "Authorization": "Bearer " + os.environ["SRK"], "Content-Type": "application/json"}
def db(m, p, body=None, extra=None):
    r = urllib.request.Request("http://127.0.0.1:8000" + p, method=m, headers={**SH, **(extra or {})}, data=json.dumps(body).encode() if body is not None else None)
    try:
        with urllib.request.urlopen(r, timeout=30) as x: t = x.read(); return x.status, (json.loads(t) if t.strip() else None)
    except urllib.error.HTTPError as e: return e.code, e.read().decode()[:200]
_, us = db("GET", "/auth/v1/admin/users?per_page=1000")
u = [x for x in (us or {}).get("users", []) if (x.get("email") or "").lower() == EM]
if not u: print("   ❌ No hay cuenta con ese correo"); raise SystemExit
uid = u[0]["id"]
now = datetime.datetime.now(datetime.timezone.utc)
gift = {"user_id": uid, "stripe_subscription_id": f"regalo-{uid}", "stripe_customer_id": "regalo", "product_id": "regalo",
        "price_id": f"cestalista_{PLAN}_yearly", "status": "active", "current_period_start": now.isoformat(),
        "current_period_end": (now + datetime.timedelta(days=3650)).isoformat(), "cancel_at_period_end": False, "environment": "live",
        "updated_at": now.isoformat()}
c, r = db("POST", "/rest/v1/subscriptions?on_conflict=stripe_subscription_id", gift, {"Prefer": "resolution=merge-duplicates,return=minimal"})
if c not in (200, 201, 204): print("   ❌ No pude poner el regalo:", r); raise SystemExit
print(f"   ✅ Plan {PLAN} gratis puesto (10 años)")
c, rows = db("GET", f"/rest/v1/subscriptions?user_id=eq.{uid}&stripe_subscription_id=like.sub_*&select=stripe_subscription_id")
for row in (rows or []):
    sid = row["stripe_subscription_id"]
    db("DELETE", f"/rest/v1/subscriptions?stripe_subscription_id=eq.{sid}")
    try:
        req = urllib.request.Request(f"https://api.stripe.com/v1/subscriptions/{sid}", method="DELETE", headers={"Authorization": A})
        s = json.load(urllib.request.urlopen(req, timeout=30))
        print("   ✅ Suscripción de pago cancelada en Stripe: no se le cobrará más" if s.get("status") == "canceled" else f"   ⚠️ Stripe dice: {s.get('status')}")
    except urllib.error.HTTPError as e:
        print("   ❌ Stripe no la canceló:", e.read().decode()[:160])
if not rows: print("   (No tenía suscripción de pago en Stripe que cancelar)")
PY
IN
} | ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -c "read -r EM; read -r PL; export EM PL; bash -s"'
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
