#!/bin/bash
# Cloud Shell · FASE 2 · La copia de prueba (ya protegida con contraseña) no
# manda a la lista de espera: enseña la app. Además, vuelta de Google a la copia.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
P=/srv/cestalista-prueba/.env; S=/srv/supabase
echo "Antes: $(grep -E '^PRELAUNCH=' $P || echo 'PRELAUNCH sin poner')"
if grep -qE '^PRELAUNCH=' $P; then sed -i 's|^PRELAUNCH=.*|PRELAUNCH=0|' $P; else echo "PRELAUNCH=0" >> $P; fi
sudo systemctl restart cestalista-prueba
R=$(sudo grep -E '^ADDITIONAL_REDIRECT_URLS=' $S/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
for u in "https://prueba.cestalista.com" "https://prueba.cestalista.com/" "https://prueba.cestalista.com/**"; do
  echo ",$R," | grep -qF ",$u," || R="$R,$u"
done
R=$(echo "$R" | sed 's/^,//')
sudo sed -i "s|^ADDITIONAL_REDIRECT_URLS=.*|ADDITIONAL_REDIRECT_URLS=$R|" $S/.env
(cd $S && sudo docker compose up -d auth >/dev/null 2>&1); sleep 8
PW=$(cat /srv/cestalista-prueba/.clave-web)
echo "Ahora: la portada de la copia responde $(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' -u "cristina:$PW" -H 'Accept: text/html' https://prueba.cestalista.com/)  (tiene que salir 200, sin dirección detrás)"
echo "cestalista.com sigue con la lista de espera: $(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' -H 'Accept: text/html' https://cestalista.com/)"
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
