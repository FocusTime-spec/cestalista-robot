#!/bin/bash
# Cloud Shell: pone la "API Secret" de Kit (ConvertKit) en el servidor para que
# la oficina muestre cuántas personas hay DE VERDAD en la lista de espera.
# La clave se escribe aquí, oculta; nunca se pega en el chat.
IP=$(cat ~/.cestalista-ip)
echo ""
echo "Pega la API Secret de Kit (Settings → Developer → API Secret)."
echo "No se verá mientras la pegas. Luego pulsa Enter:"
read -rs K </dev/tty
echo ""
K=$(printf '%s' "$K" | tr -d ' \r\n')
if [ ${#K} -lt 20 ]; then echo "❌ Eso es demasiado corto para ser la API Secret. Vuelve a pegar la orden."; exit 1; fi
B64=$(printf '%s' "$K" | base64 -w0)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" "B64=$B64 bash -s" <<'IN'
K=$(printf '%s' "$B64" | base64 -d)
R=$(curl -s -m 30 "https://api.convertkit.com/v3/forms/10035661/subscriptions?api_secret=$K&subscriber_state=active")
N=$(printf '%s' "$R" | grep -o '"total_subscriptions":[0-9]*' | cut -d: -f2)
if [ -z "$N" ]; then echo "❌ Kit no acepta la clave. Asegúrate de copiar la API SECRET (no la API Key) y vuelve a pegar la orden."; exit 1; fi
ENVF=/srv/cestalista/.env
sudo sed -i '/^KIT_API_SECRET=/d' "$ENVF"
printf 'KIT_API_SECRET=%s\n' "$K" | sudo tee -a "$ENVF" >/dev/null
sudo systemctl restart cestalista
sleep 6
if systemctl is-active -q cestalista; then
  echo ""
  echo "✅ Clave guardada. Ahora mismo hay $N personas en la lista de espera."
  echo "   La oficina ya enseña este número real."
else
  echo "❌ La app no ha arrancado bien. Manda captura a Claude."
fi
IN
