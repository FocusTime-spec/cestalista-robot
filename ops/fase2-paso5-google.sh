#!/bin/bash
# Cloud Shell · FASE 2 · PASO 5: activa "Entrar con Google" en la base propia
# del servidor con TU llave de Google (Client ID y Client secret). Pide los dos
# códigos sin mostrarlos y los guarda solo en el servidor (/srv/supabase/.env).
# Además: cuentas sin confirmar el correo por ahora (aún no hay correos propios)
# y direcciones de vuelta permitidas (web y app). No toca la web actual.
read -p "Pega el Client ID (termina en .apps.googleusercontent.com) y pulsa Enter: " GID </dev/tty
read -s -p "Pega el Client secret (no se verá) y pulsa Enter: " GSEC </dev/tty; echo
[ -n "$GID" ] && [ -n "$GSEC" ] || { echo "Faltan los códigos."; exit 1; }
IP=$(cat ~/.cestalista-ip)
# (los códigos viajan por la entrada estándar, nunca en la línea de comandos)
printf '%s\n%s\n' "$GID" "$GSEC" | ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'read GID; read GSEC; S=/srv/supabase
setv() { if grep -qE "^$1=" $S/.env; then sed -i "s|^$1=.*|$1=$2|" $S/.env; else echo "$1=$2" >> $S/.env; fi; }
setv GOOGLE_ENABLED true
setv GOOGLE_CLIENT_ID "$GID"
setv GOOGLE_SECRET "$GSEC"
setv ENABLE_EMAIL_AUTOCONFIRM true
setv ADDITIONAL_REDIRECT_URLS "https://cestalista.com/**,https://www.cestalista.com/**,com.cestalista.app://**,capacitor://localhost/**,http://localhost/**"
C=$S/docker-compose.yml
if ! grep -q GOTRUE_EXTERNAL_GOOGLE_ENABLED $C; then
  python3 - "$C" <<PY
import re,sys
p=sys.argv[1]; s=open(p).read()
m=re.search(r"^(\s+)GOTRUE_EXTERNAL_PHONE_ENABLED:.*$", s, re.M) or re.search(r"^(\s+)GOTRUE_MAILER_AUTOCONFIRM:.*$", s, re.M)
ind=m.group(1)
add="".join(f"\n{ind}{k}: {v}" for k,v in [("GOTRUE_EXTERNAL_GOOGLE_ENABLED","\${GOOGLE_ENABLED}"),("GOTRUE_EXTERNAL_GOOGLE_CLIENT_ID","\${GOOGLE_CLIENT_ID}"),("GOTRUE_EXTERNAL_GOOGLE_SECRET","\${GOOGLE_SECRET}"),("GOTRUE_EXTERNAL_GOOGLE_REDIRECT_URI","\${API_EXTERNAL_URL}/callback")])
s=s[:m.end()]+add+s[m.end():]
open(p,"w").write(s)
PY
fi
chmod 600 $S/.env
cd $S && sudo docker compose up -d auth >/dev/null 2>&1
sleep 8
A=$(grep -E "^ANON_KEY=" $S/.env | cut -d= -f2-)
echo "== Comprobación"
curl -s https://cestalista.com/db/auth/v1/settings -H "apikey: $A" | python3 -c "import json,sys; j=json.load(sys.stdin); e=j.get(\"external\",{}); print(\"   Entrar con Google:\", \"ACTIVADO ✅\" if e.get(\"google\") else \"NO activado ❌\"); print(\"   Cuentas sin confirmar correo:\", \"sí\" if j.get(\"mailer_autoconfirm\") else \"no\")"
'
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
