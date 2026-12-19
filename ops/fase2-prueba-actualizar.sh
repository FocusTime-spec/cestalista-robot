#!/bin/bash
# Cloud Shell · FASE 2 · Reconstruye la copia de prueba con la última versión
# y le pone una CONTRASEÑA NUEVA (la anterior deja de valer).
IP=$(cat ~/.cestalista-ip)
ssh -n -i ~/.ssh/cestalista ubuntu@"$IP" 'rm -f /srv/cestalista-prueba/.clave-web'
curl -s https://raw.githubusercontent.com/FocusTime-spec/cestalista-robot/41e6969e58f2041c9a3684a7d7eac916d221ddfb/ops/fase2-paso6-prueba.sh | bash | grep -E '^\[|ERROR|apunta'
echo ""
curl -s https://raw.githubusercontent.com/FocusTime-spec/cestalista-robot/65a500837c5bfc1f58b27c99d7134d417c709482/ops/fase2-prueba-encender.sh | bash
