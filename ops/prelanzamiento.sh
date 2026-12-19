#!/bin/bash
# Cloud Shell: MODO PRELANZAMIENTO en cestalista.com. Quien entra desde un
# navegador ve solo la lista de espera, las guías y las páginas legales.
# Las apps (iPhone/Android) siguen viendo la app. Tú entras con tu enlace
# secreto (se te enseña al final, solo en esta pantalla). Se puede repetir.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
D=/srv/cestalista; E=$D/.env
setv() { if grep -qE "^$1=" $E; then sed -i "s|^$1=.*|$1=$2|" $E; else echo "$1=$2" >> $E; fi; }
echo "[1/3] Poniendo la web al día..."
bash $D/actualizar.sh | tail -1
echo "   Versión: $(git -C $D/app log -1 --format='%h %s' | cut -c1-70)"
echo "[2/3] Activando el modo prelanzamiento..."
setv PRELAUNCH 1
grep -qE '^PRELAUNCH_CODE=.+' $E || setv PRELAUNCH_CODE "$(openssl rand -hex 6)"
sudo systemctl restart cestalista; sleep 8
echo "[3/3] Comprobando (como un visitante cualquiera)..."
for p in / /lista /comparador /pro /guias /guias/como-hacer-una-lista-de-la-compra /proximamente /politica-de-privacidad; do
  r=$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' -H 'Accept: text/html' "https://cestalista.com$p")
  printf "   %-45s %s\n" "$p" "$r"
done
C=$(grep -E '^PRELAUNCH_CODE=' $E | cut -d= -f2- | tr -d '"'"'"'\r')
echo ""
echo "======================================================"
echo " TU ENLACE DE ACCESO (no lo compartas ni lo pegues en chats):"
echo "   https://cestalista.com/?acceso=$C"
echo " Ábrelo una vez en cada navegador donde quieras ver la app."
echo "======================================================"
IN
echo ""; echo "✅ Listo. Haz captura SOLO de la parte de [3/3] (sin el enlace) y pásasela a Claude."
