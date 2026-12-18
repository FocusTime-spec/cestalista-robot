#!/bin/bash
# Cloud Shell · FASE 2 · PASO 5c: el archivo del servicio de cuentas tenía las
# líneas de Google comentadas (#). Las deja activas y reinicia el servicio.
# No muestra secretos (en ese archivo solo hay nombres de variables).
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
S=/srv/supabase; C=$S/docker-compose.yml
cp $C $C.bak-google
echo "== Líneas de Google que había (antes)"
grep -nE "GOOGLE" $C | sed 's/^/   /'
# Quitar cualquier línea de Google (comentada o no) y ponerlas bien, justo
# debajo de GOTRUE_SITE_URL dentro del servicio de cuentas.
sed -i '/GOTRUE_EXTERNAL_GOOGLE_/d' $C
LINE=$(grep -nE "^\s+GOTRUE_SITE_URL:" $C | head -1 | cut -d: -f1)
[ -z "$LINE" ] && { echo "   ERROR: no encuentro GOTRUE_SITE_URL. Vuelvo atrás."; cp $C.bak-google $C; exit 1; }
IND=$(sed -n "${LINE}p" $C | sed -E 's/^(\s+).*/\1/')
sed -i "${LINE}a\\
${IND}GOTRUE_EXTERNAL_GOOGLE_ENABLED: \${GOOGLE_ENABLED}\\
${IND}GOTRUE_EXTERNAL_GOOGLE_CLIENT_ID: \${GOOGLE_CLIENT_ID}\\
${IND}GOTRUE_EXTERNAL_GOOGLE_SECRET: \${GOOGLE_SECRET}\\
${IND}GOTRUE_EXTERNAL_GOOGLE_REDIRECT_URI: \${API_EXTERNAL_URL}/callback" $C
echo "== Líneas de Google (ahora)"
grep -nE "GOOGLE" $C | sed 's/^/   /'
cd $S && sudo docker compose config -q 2>&1 | head -3 | sed 's/^/   /'
sudo docker compose up -d --force-recreate auth 2>&1 | tail -1 | sed 's/^/   /'
sleep 10
echo "   Dentro del servicio: GOOGLE_ENABLED=$(sudo docker exec supabase-auth printenv GOTRUE_EXTERNAL_GOOGLE_ENABLED 2>/dev/null || echo '(no está)')"
A=$(grep -E "^ANON_KEY=" $S/.env | cut -d= -f2-)
curl -s https://cestalista.com/db/auth/v1/settings -H "apikey: $A" | python3 -c 'import json,sys; j=json.load(sys.stdin); e=j.get("external",{}); print("== Entrar con Google:", "ACTIVADO ✅" if e.get("google") else "NO activado ❌")'
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
