#!/bin/bash
# Cloud Shell · FASE 2 · VOLVER ATRÁS: cestalista.com vuelve a usar Lovable
# con las claves guardadas antes del cambio.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
B=/srv/cestalista/.env.antes-fase2
[ -f $B ] || { echo "No hay copia de antes del cambio. No hago nada."; exit 1; }
cp $B /srv/cestalista/.env
echo "Reconstruyendo con las claves de antes (unos minutos)..."
bash /srv/cestalista/servidor-app.sh >/tmp/volver.log 2>&1 || { tail -5 /tmp/volver.log; exit 1; }
sudo systemctl restart cestalista; sleep 10
echo "cestalista.com/proximamente: $(curl -s -o /dev/null -w '%{http_code}' https://cestalista.com/proximamente)"
IN
echo ""; echo "✅ Vuelto atrás. Captura y pásasela a Claude."
