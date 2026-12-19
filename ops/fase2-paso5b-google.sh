#!/bin/bash
# Cloud Shell · FASE 2 · PASO 5b: revisa y termina de activar "Entrar con Google"
# (los códigos ya están guardados en el servidor por el paso 5). No muestra secretos.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
S=/srv/supabase; C=$S/docker-compose.yml
echo "== Lo guardado en el servidor"
for k in GOOGLE_ENABLED GOOGLE_CLIENT_ID GOOGLE_SECRET; do
  v=$(grep -E "^$k=" $S/.env | cut -d= -f2-)
  case $k in GOOGLE_SECRET) echo "   $k: $([ -n "$v" ] && echo "guardado (${#v} caracteres)" || echo FALTA)";;
  GOOGLE_CLIENT_ID) echo "   $k: $(echo "$v" | sed -E 's/^(.{6}).*(\.apps\.googleusercontent\.com)$/\1…\2/')";;
  *) echo "   $k: $v";; esac
done
echo "== Configuración del servicio de cuentas"
if ! grep -q "GOTRUE_EXTERNAL_GOOGLE_ENABLED" $C; then
  echo "   Faltaba: la añado"
  LINE=$(grep -nE "^\s+GOTRUE_SITE_URL:" $C | head -1 | cut -d: -f1)
  IND=$(sed -n "${LINE}p" $C | sed -E 's/^(\s+).*/\1/')
  sed -i "${LINE}a\\
${IND}GOTRUE_EXTERNAL_GOOGLE_ENABLED: \${GOOGLE_ENABLED}\\
${IND}GOTRUE_EXTERNAL_GOOGLE_CLIENT_ID: \${GOOGLE_CLIENT_ID}\\
${IND}GOTRUE_EXTERNAL_GOOGLE_SECRET: \${GOOGLE_SECRET}\\
${IND}GOTRUE_EXTERNAL_GOOGLE_REDIRECT_URI: \${API_EXTERNAL_URL}/callback" $C
else
  echo "   Ya estaba en el archivo"
fi
cd $S && sudo docker compose up -d --force-recreate auth 2>&1 | tail -2 | sed 's/^/   /'
sleep 10
echo "   Dentro del servicio: GOOGLE_ENABLED=$(sudo docker exec supabase-auth printenv GOTRUE_EXTERNAL_GOOGLE_ENABLED 2>/dev/null || echo '(no está)')"
A=$(grep -E "^ANON_KEY=" $S/.env | cut -d= -f2-)
echo "== Comprobación"
curl -s https://cestalista.com/db/auth/v1/settings -H "apikey: $A" | python3 -c 'import json,sys; j=json.load(sys.stdin); e=j.get("external",{}); print("   Entrar con Google:", "ACTIVADO ✅" if e.get("google") else "NO activado ❌")'
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
