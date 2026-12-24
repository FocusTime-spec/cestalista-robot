#!/bin/bash
# Cloud Shell · 24/12/2026 · Prueba REAL de los dos tipos de correo:
#  1) Correos de cuentas (servidor propio + Oracle): manda a cestalista5@gmail.com
#     un correo de "restablecer contraseña" (no hace falta usarlo: ignóralo).
#  2) Lista de espera (Kit): apunta la dirección de prueba cestalista5+prueba@gmail.com
#     (llega a tu mismo Gmail) para ver que Kit manda su correo.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -s' <<'IN'
E=/srv/cestalista/.env
g() { grep -E "^$1=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
ANON=$(g VITE_SUPABASE_PUBLISHABLE_KEY)
echo " [1] Correo de cuentas (Oracle)"
c=$(curl -s -o /tmp/r.txt -w '%{http_code}' -X POST http://127.0.0.1:8000/auth/v1/recover -H "apikey: $ANON" -H "Content-Type: application/json" -d '{"email":"cestalista5@gmail.com"}')
[ "$c" = 200 ] && echo "   ✅ Enviado: mira en Gmail un correo de CestaLista para restablecer la contraseña" || echo "   ❌ Respuesta $c: $(head -c 200 /tmp/r.txt)"
sleep 3
err=$(docker logs --since 1m supabase-auth 2>&1 | grep -iE "smtp|mail" | grep -iE "error|fail" | tail -2)
[ -n "$err" ] && echo "   ⚠️ El servidor de correo dice: $(echo "$err" | cut -c1-200)" || echo "   ✅ Sin errores al enviar"
echo " [2] Lista de espera (Kit)"
K=$(g KIT_API_KEY); K=${K:-ZuL-Uj88dLiZUkY-aqN1Nw}; F=$(g KIT_FORM_ID); F=${F:-10035661}
r=$(curl -s -m 30 -X POST "https://api.convertkit.com/v3/forms/$F/subscribe" -H "Content-Type: application/json" -d "{\"api_key\":\"$K\",\"email\":\"cestalista5+prueba@gmail.com\",\"first_name\":\"Prueba\"}")
echo "$r" | grep -q '"subscription"' && echo "   ✅ Kit ha aceptado el alta de prueba (estado: $(echo "$r" | grep -o '"state":"[a-z]*"' | head -1 | cut -d'"' -f4))" || echo "   ❌ Kit respondió: $(echo "$r" | head -c 200)"
S=$(g KIT_API_SECRET)
if [ -n "$S" ]; then
  n=$(curl -s -m 30 "https://api.convertkit.com/v3/forms/$F/subscriptions?api_secret=$S&subscriber_state=active" | grep -o '"total_subscriptions":[0-9]*' | cut -d: -f2)
  echo "   Apuntados activos en Kit: ${n:-?}"
fi
IN
echo ""; echo "✅ Listo. Mira tu Gmail en 1-2 minutos (también en Promociones y Spam)."
