#!/bin/bash
# Cloud Shell · 24/12/2026 · ¿Puede cestalista.com funcionar SIN Lovable?
# Mira (sin enseñar ningún valor) qué claves tiene el servidor y si algo sigue
# apuntando a Lovable. Solo mira, no cambia nada.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
E=/srv/cestalista/.env
has() { v=$(sudo grep -E "^$1=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'); [ -n "$v" ] && echo si || echo no; }
val_starts() { sudo grep -E "^$1=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r' | cut -c1-${2}; }
ok() { echo "   ✅ $1"; }; bad() { echo "   ❌ $1"; }; info() { echo "   ℹ️  $1"; }
echo " CLAVES NECESARIAS"
for k in ANTHROPIC_API_KEY STRIPE_SECRET_KEY_LIVE STRIPE_WEBHOOK_SECRET_LIVE REVENUECAT_WEBHOOK_SECRET ADMIN_BRIDGE_SECRET CRON_SECRET SUPABASE_SERVICE_ROLE_KEY SCRAPERAPI_KEY; do
  [ "$(has $k)" = si ] && ok "$k puesta" || bad "$k FALTA"
done
echo " MODO SERVIDOR PROPIO"
for k in OWN_DB ADMIN_BRIDGE_LOCAL VITE_OWN_BACKEND; do [ "$(val_starts $k 1)" = 1 ] && ok "$k=1" || bad "$k no está a 1"; done
[ "$(val_starts SUPABASE_URL 22)" = "http://127.0.0.1:8000" ] && ok "Base de datos: la propia" || bad "SUPABASE_URL no es la propia"
info "LOVABLE_API_KEY: $(has LOVABLE_API_KEY) (solo reserva de la IA si falla Anthropic; al darte de baja deja de servir)"
info "SELF_BASE_URL: $(has SELF_BASE_URL) (ya no hace falta: el código usa el propio servidor)"
echo " ¿ALGO MÁS APUNTA A LOVABLE?"
n=$(sudo grep -ciE "lovable" $E); info "líneas del .env que mencionan Lovable: $n (nombres: $(sudo grep -iE '^[A-Z_]*=.*lovable|^[A-Z_]*LOVABLE' $E | cut -d= -f1 | tr '\n' ' '))"
c=$(sudo grep -rIl "lovable.app" /etc/systemd/system/cestalista* /srv/cestalista/*.sh /etc/caddy 2>/dev/null | tr '\n' ' '); [ -z "$c" ] && ok "Ninguna tarea ni Caddy llama a Lovable" || bad "Llaman a Lovable: $c"
echo " IA DE CALORÍAS / RECETAS (prueba real con Anthropic, sin gastar casi nada)"
K=$(sudo grep -E "^ANTHROPIC_API_KEY=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
r=$(curl -s -m 30 -o /dev/null -w '%{http_code}' https://api.anthropic.com/v1/messages -H "x-api-key: $K" -H "anthropic-version: 2023-06-01" -H "content-type: application/json" -d '{"model":"claude-haiku-4-5","max_tokens":5,"messages":[{"role":"user","content":"hola"}]}')
[ "$r" = 200 ] && ok "La clave de Anthropic funciona" || info "Anthropic respondió $r (si es 404 es solo el nombre del modelo de la prueba)"
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
