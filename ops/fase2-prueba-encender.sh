#!/bin/bash
# Cloud Shell · FASE 2 · Enciende prueba.cestalista.com PROTEGIDA CON CONTRASEÑA
# (el navegador la pide antes de enseñar nada). Abre el registro de la base
# propia SOLO para entrar con Google (el registro con correo sigue pidiendo
# confirmar el correo). Al terminar las pruebas: fase2-pausa.sh lo vuelve a cerrar.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
S=/srv/supabase; P=/srv/cestalista-prueba
setv() { if sudo grep -qE "^$1=" $S/.env; then sudo sed -i "s|^$1=.*|$1=$2|" $S/.env; else echo "$1=$2" | sudo tee -a $S/.env >/dev/null; fi; }
echo "[1/4] Contraseña de la copia de prueba..."
if [ ! -f $P/.clave-web ]; then openssl rand -hex 5 > $P/.clave-web; chmod 600 $P/.clave-web; fi
PW=$(cat $P/.clave-web); H=$(caddy hash-password --plaintext "$PW")
echo "[2/4] Protegiendo prueba.cestalista.com..."
sudo cp /etc/caddy/Caddyfile /etc/caddy/Caddyfile.antes-clave
# Caddy antiguo usa "basicauth"; desde la 2.8 se llama "basic_auth".
D=basicauth; caddy version 2>/dev/null | grep -qE "^v2\.(8|9|[1-9][0-9])" && D=basic_auth
sudo python3 - "$H" "$D" <<'PY'
import re,sys
p='/etc/caddy/Caddyfile'; s=open(p).read(); h=sys.argv[1]; d=sys.argv[2]
blk="prueba.cestalista.com {\n\t"+d+" {\n\t\tcristina "+h+"\n\t}\n\treverse_proxy 127.0.0.1:3100\n}"
s=re.sub(r"prueba\.cestalista\.com \{.*?\n\}", lambda m: blk, s, count=1, flags=re.S)
open(p,'w').write(s)
PY
if sudo caddy validate --config /etc/caddy/Caddyfile >/tmp/cv.log 2>&1; then sudo systemctl reload caddy; echo "   protegida ✅"
else sudo cp /etc/caddy/Caddyfile.antes-clave /etc/caddy/Caddyfile; tail -2 /tmp/cv.log; echo "   ERROR: no se ha encendido nada."; exit 1; fi
echo "[3/4] Encendiendo la copia y abriendo la entrada con Google..."
sudo systemctl enable -q --now cestalista-prueba
setv DISABLE_SIGNUP false
setv ENABLE_EMAIL_AUTOCONFIRM false
(cd $S && sudo docker compose up -d auth >/dev/null 2>&1); sleep 10
echo "[4/4] Comprobando..."
echo "   Sin contraseña:  $(curl -s -o /dev/null -w '%{http_code}' https://prueba.cestalista.com/)  (tiene que salir 401)"
echo "   Con contraseña:  $(curl -s -o /dev/null -w '%{http_code}' -u "cristina:$PW" https://prueba.cestalista.com/)  (tiene que salir 200)"
echo "   cestalista.com sigue igual: $(curl -s -o /dev/null -w '%{http_code}' https://cestalista.com/proximamente)"
echo ""
echo "======================================================"
echo " Para entrar en https://prueba.cestalista.com :"
echo "   Usuario:     cristina"
echo "   Contraseña:  $PW"
echo " (no la pegues en chats)"
echo "======================================================"
IN
echo ""; echo "✅ Listo. Captura SOLO de [4/4] (sin la contraseña) y pásasela a Claude."
