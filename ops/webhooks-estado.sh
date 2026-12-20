#!/bin/bash
# Cloud Shell · Solo MIRA a qué direcciones manda Stripe los avisos de pago
# (usa la clave de Stripe del servidor sin enseñarla) y cuántos avisos han
# llegado a cestalista.com recientemente.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
K=$(grep -E "^STRIPE_SECRET_KEY_LIVE=" /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
echo "== Avisos de Stripe (webhooks) configurados"
curl -s -u "$K:" "https://api.stripe.com/v1/webhook_endpoints?limit=20" | python3 -c '
import json,sys
j=json.load(sys.stdin)
if "error" in j: print("   ERROR:", j["error"].get("message","")[:120]); sys.exit()
for e in j.get("data",[]):
    ok = "cestalista.com" in e["url"]
    print("   %s %s  (%s, %d tipos de aviso)" % ("✅" if ok else "⚠️", e["url"], "activo" if e["status"]=="enabled" else e["status"], len(e.get("enabled_events",[]))))
if not j.get("data"): print("   (ninguno)")
'
echo "== Avisos de pago recibidos por cestalista.com (últimos 7 días)"
sudo journalctl -u cestalista --since "7 days ago" --no-pager 2>/dev/null | grep -ciE "payments/webhook|revenuecat-webhook" | sed 's/^/   /'
IN
echo ""; echo "✅ Listo (no se ha cambiado nada). Captura y pásasela a Claude."
