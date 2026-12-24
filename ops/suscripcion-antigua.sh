#!/bin/bash
# Cloud Shell · 24/12/2026 · ¿De quién es la suscripción antigua de 7,99 €/mes que
# sigue activa en Stripe, y tiene su plan en el servidor propio? Solo mira.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -s' <<'IN'
export SK=$(grep -E '^STRIPE_SECRET_KEY_LIVE=' /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
python3 - <<'PY' > /tmp/subs.txt
import os, json, base64, urllib.request
A = "Basic " + base64.b64encode((os.environ["SK"] + ":").encode()).decode()
def g(p): return json.load(urllib.request.urlopen(urllib.request.Request("https://api.stripe.com/v1" + p, headers={"Authorization": A}), timeout=30))
for st in ("active", "trialing", "past_due"):
    for s in g(f"/subscriptions?status={st}&limit=100&expand[]=data.customer")["data"]:
        it = s["items"]["data"][0]["price"]
        c = s["customer"] if isinstance(s["customer"], dict) else {}
        amt = (it.get("unit_amount") or 0) / 100
        per = {"month": "mes", "year": "año"}.get((it.get("recurring") or {}).get("interval"), "")
        import datetime
        print("|".join([c.get("email") or "-", f"{amt:.2f} €/{per}".replace(".", ","), st, it.get("lookup_key") or it["id"],
              datetime.datetime.fromtimestamp(s["start_date"]).strftime("%d/%m/%Y"), (s.get("metadata") or {}).get("userId", "")]))
PY
while IFS='|' read -r em imp st lk desde uid; do
  echo "   • $em · $imp · $st · desde $desde"
  ok=$(docker exec supabase-db psql -U postgres -d postgres -X -At -c "select count(*) from auth.users where lower(email)=lower('$em')" </dev/null)
  sub=$(docker exec supabase-db psql -U postgres -d postgres -X -At -c "select count(*) from public.subscriptions s join auth.users u on u.id=s.user_id where lower(u.email)=lower('$em') and s.status in ('active','trialing')" </dev/null)
  echo "     cuenta en el servidor propio: $([ "${ok:-0}" -gt 0 ] && echo sí || echo NO) · plan activo allí: $([ "${sub:-0}" -gt 0 ] && echo sí || echo NO)"
done < /tmp/subs.txt
rm -f /tmp/subs.txt
IN
