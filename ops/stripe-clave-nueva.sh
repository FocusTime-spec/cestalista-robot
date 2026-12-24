#!/bin/bash
# Cloud Shell · 24/12/2026 · Pone en el servidor la NUEVA clave secreta de Stripe
# (después de "Rotar clave" en Stripe). Comprueba que funciona ANTES de cambiarla,
# guarda copia del .env, reinicia la web y comprueba que los pagos siguen bien.
# La clave se escribe aquí y no se enseña.
IP=$(cat ~/.cestalista-ip)
read -r -s -p "Pega la clave secreta NUEVA de Stripe (empieza por sk_live_; no se verá) y pulsa Enter: " K </dev/tty; echo
# Solo letras, números y guion bajo (quita espacios o caracteres invisibles que mete Gmail al copiar).
K=$(printf '%s' "$K" | LC_ALL=C tr -cd 'A-Za-z0-9_')
[[ "$K" == sk_live_* ]] || { echo "❌ No empieza por sk_live_. Vuelve a ejecutarlo."; exit 1; }
echo "   Clave leída: ${#K} caracteres, termina en …${K: -4} (compáralo con Stripe)"
{ printf '%s\n' "$K"; cat <<'IN'
set -e
E=/srv/cestalista/.env
ok=$(curl -s -o /dev/null -w '%{http_code}' -u "$NK:" "https://api.stripe.com/v1/prices?lookup_keys[]=cestalista_max_yearly")
[ "$ok" = 200 ] || { echo "   ❌ Stripe no acepta esa clave (respuesta $ok). No cambio nada."; exit 1; }
echo "   ✅ La clave nueva funciona en Stripe"
cp $E $E.antes-clave-stripe-$(date +%Y%m%d%H%M)
python3 - <<'PY'
import os, re
p = "/srv/cestalista/.env"; s = open(p).read(); k = os.environ["NK"]
s2, n = re.subn(r"(?m)^STRIPE_SECRET_KEY_LIVE=.*$", "STRIPE_SECRET_KEY_LIVE=" + k, s)
if not n: s2 = s.rstrip("\n") + "\nSTRIPE_SECRET_KEY_LIVE=" + k + "\n"
open(p, "w").write(s2)
PY
systemctl restart cestalista
for i in $(seq 1 30); do sleep 2; c=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3000/proximamente || true); [ "$c" = 200 ] && break; done
[ "$c" = 200 ] && echo "   ✅ Web reiniciada y funcionando" || echo "   ❌ La web no ha vuelto (código $c). Avisa a Claude: hay copia del .env."
w=$(curl -s -o /dev/null -w '%{http_code}' -X POST "http://127.0.0.1:3000/api/public/payments/webhook?env=live" -d '{}')
echo "   Aviso de pagos responde: $w (400 = bien, rechaza avisos sin firma)"
IN
} | ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -c "read -r NK; export NK; bash -s"'
unset K
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
