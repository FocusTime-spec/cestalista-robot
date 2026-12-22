#!/bin/bash
# Cloud Shell · Apaga la copia de prueba (prueba.cestalista.com), que ya no hace
# falta: cestalista.com usa la base propia. NO toca el registro de cuentas
# (cestalista.com lo necesita para entrar con Google y con correo).
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
sudo systemctl disable -q --now cestalista-prueba 2>/dev/null || true
echo "   Copia de prueba: $(systemctl is-active cestalista-prueba) (inactive = apagada ✅)"
echo "   Memoria libre del servidor: $(free -h | awk '/Mem:/{print $7}')"
echo "   cestalista.com: $(curl -s -o /dev/null -w '%{http_code}' https://cestalista.com/proximamente)"
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
