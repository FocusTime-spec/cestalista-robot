#!/bin/bash
# Cloud Shell · FASE 2 · Activa "Iniciar sesión con Apple" en la base propia,
# solo para la app de iPhone (la ventanita nativa de Apple). No hace falta
# ninguna clave secreta: la base comprueba lo que manda Apple con sus claves
# públicas. El "secret" es un relleno porque la web no usa Apple.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
S=/srv/supabase; C=$S/docker-compose.yml
sudo cp $C $C.bak-apple
sudo sed -i '/GOTRUE_EXTERNAL_APPLE_/d' $C
LINE=$(grep -nE "^\s+GOTRUE_SITE_URL:" $C | head -1 | cut -d: -f1)
[ -z "$LINE" ] && { echo "   ERROR: no encuentro GOTRUE_SITE_URL. Vuelvo atrás."; sudo cp $C.bak-apple $C; exit 1; }
IND=$(sed -n "${LINE}p" $C | sed -E 's/^(\s+).*/\1/')
sudo sed -i "${LINE}a\\
${IND}GOTRUE_EXTERNAL_APPLE_ENABLED: \"true\"\\
${IND}GOTRUE_EXTERNAL_APPLE_CLIENT_ID: com.cestalista.app\\
${IND}GOTRUE_EXTERNAL_APPLE_SECRET: solo-app-iphone\\
${IND}GOTRUE_EXTERNAL_APPLE_REDIRECT_URI: \${API_EXTERNAL_URL}/callback" $C
cd $S
if ! sudo docker compose config -q 2>/tmp/cc.log; then head -3 /tmp/cc.log; sudo cp $C.bak-apple $C; echo "   ERROR: vuelto atrás, no se ha cambiado nada."; exit 1; fi
sudo docker compose up -d --force-recreate auth 2>&1 | tail -1 | sed 's/^/   /'
sleep 10
A=$(sudo grep -E "^ANON_KEY=" $S/.env | cut -d= -f2-)
curl -s https://cestalista.com/db/auth/v1/settings -H "apikey: $A" | python3 -c 'import json,sys; j=json.load(sys.stdin); e=j.get("external",{}); print("== Entrar con Apple:", "ACTIVADO ✅" if e.get("apple") else "NO activado ❌"); print("== Entrar con Google:", "ACTIVADO ✅" if e.get("google") else "NO activado ❌")'
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
