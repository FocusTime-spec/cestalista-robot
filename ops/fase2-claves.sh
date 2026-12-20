#!/bin/bash
# Cloud Shell · FASE 2 · Solo MIRA qué claves tiene la web en el servidor
# (dice "sí/no" y el tipo; NUNCA enseña ningún valor). Sirve para saber qué
# falta antes de dejar Lovable del todo.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
E=/srv/cestalista/.env
v() { grep -E "^$1=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
show() { local val; val=$(v "$1"); if [ -z "$val" ]; then printf "   %-28s ❌ no está\n" "$1"; else printf "   %-28s ✅ %s\n" "$1" "$2$( [ -n "$3" ] && case "$val" in $3*) echo "";; *) echo " (¡tipo raro!)";; esac )"; fi; }
echo "== Pagos (Stripe)"
show STRIPE_SECRET_KEY_LIVE "clave directa" "sk_live_"
show STRIPE_SECRET_KEY "clave directa (general)" "sk_"
show STRIPE_WEBHOOK_SECRET_LIVE "firma de avisos" "whsec_"
show STRIPE_WEBHOOK_SECRET "firma de avisos (general)" "whsec_"
show STRIPE_LIVE_API_KEY "conexión por Lovable"
echo "== Pagos del iPhone (RevenueCat)"
show REVENUECAT_WEBHOOK_SECRET "firma de avisos"
echo "== Inteligencia artificial"
show ANTHROPIC_API_KEY "clave propia de Claude" "sk-ant-"
show LOVABLE_API_KEY "pasarela de Lovable (reserva)"
echo "== Avisos al móvil"
show APNS_KEY_B64 "iPhone"; show APNS_KEY_ID "iPhone"; show APNS_TEAM_ID "iPhone"
show FIREBASE_SERVICE_ACCOUNT "Android"
show VAPID_PRIVATE_KEY "navegador"
echo "== Correos"
show LOVABLE_SEND_URL "envío por Lovable"
show KIT_API_SECRET "lista de espera (Kit)"
echo "== Otros"
show CRON_SECRET "tareas automáticas"; show ADMIN_BRIDGE_SECRET "puente de Lovable"; show SCRAPERAPI_KEY "ScraperAPI"
echo "   Puentes a Lovable: CRAWL_DB_BRIDGE=$(v CRAWL_DB_BRIDGE) ADMIN_DB_BRIDGE=$(v ADMIN_DB_BRIDGE)"
IN
echo ""; echo "✅ Listo (no se ha cambiado nada ni se ha enseñado ninguna clave). Captura y pásasela a Claude."
