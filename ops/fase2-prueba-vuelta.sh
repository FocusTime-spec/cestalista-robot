#!/bin/bash
# Cloud Shell · FASE 2 · Que al entrar con Google en la copia de prueba vuelva a
# prueba.cestalista.com (y no a cestalista.com). Solo toca la base propia.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
S=/srv/supabase
R=$(sudo grep -E '^ADDITIONAL_REDIRECT_URLS=' $S/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
for u in "https://prueba.cestalista.com" "https://prueba.cestalista.com/" "https://prueba.cestalista.com/**"; do
  echo ",$R," | grep -qF ",$u," || R="$R,$u"
done
R=$(echo "$R" | sed 's/^,//')
sudo sed -i "s|^ADDITIONAL_REDIRECT_URLS=.*|ADDITIONAL_REDIRECT_URLS=$R|" $S/.env
(cd $S && sudo docker compose up -d auth >/dev/null 2>&1); sleep 8
echo "Direcciones de vuelta permitidas:"; echo "$R" | tr ',' '\n' | sed 's/^/   /'
echo "Servicio de cuentas: $(sudo docker ps --format '{{.Names}} {{.Status}}' | grep -m1 auth)"
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
