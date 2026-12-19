#!/bin/bash
# Cloud Shell · FASE 2 · PAUSA SEGURA (avisos del vigilante del 18-19/12).
# Hasta que probemos juntas: apaga la copia prueba.cestalista.com (usa claves
# reales) y cierra el registro en la base propia (cuentas sin confirmar correo).
# Quita también la vuelta a http://localhost. cestalista.com NO se toca.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
S=/srv/supabase
setv() { if grep -qE "^$1=" $S/.env; then sudo sed -i "s|^$1=.*|$1=$2|" $S/.env; else echo "$1=$2" | sudo tee -a $S/.env >/dev/null; fi; }
getk() { sudo grep -E "^$1=" $S/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
echo "[1/3] Apagando la copia de prueba..."
sudo systemctl disable -q --now cestalista-prueba 2>/dev/null || true
echo "   cestalista-prueba: $(systemctl is-active cestalista-prueba)"
echo "[2/3] Cerrando el registro en la base propia..."
setv DISABLE_SIGNUP true
setv ENABLE_EMAIL_AUTOCONFIRM false
R=$(getk ADDITIONAL_REDIRECT_URLS | tr ',' '\n' | grep -v '^http://localhost' | paste -sd, -)
setv ADDITIONAL_REDIRECT_URLS "$R"
cd $S && sudo docker compose up -d auth >/dev/null 2>&1; sleep 8
echo "[3/3] Comprobando..."
A=$(getk ANON_KEY)
curl -s https://cestalista.com/db/auth/v1/settings -H "apikey: $A" | python3 -c "import json,sys; j=json.load(sys.stdin); print('   Registro de cuentas nuevas:', 'CERRADO ✅' if j.get('disable_signup') else 'abierto ❌'); print('   Cuentas sin confirmar correo:', 'sí ❌' if j.get('mailer_autoconfirm') else 'no ✅')"
echo "   Vuelta a http://localhost: $(getk ADDITIONAL_REDIRECT_URLS | grep -q 'http://localhost' && echo 'sigue ❌' || echo 'quitada ✅')"
echo "   cestalista.com sigue igual: $(curl -s -o /dev/null -w '%{http_code}' https://cestalista.com/)"
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
