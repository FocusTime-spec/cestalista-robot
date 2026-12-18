#!/bin/bash
# Cloud Shell: pone en el servidor una tarea diaria (7:40, hora de España) que
# consulta los 40 productos básicos en los súpers que se leen gratis (sin
# ScraperAPI) y así apunta sus precios en el historial cada día, aunque nadie
# busque. No cambia la web. Se puede repetir.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
set -e
D=/srv/cestalista
echo "[1/3] Creando la tarea diaria..."
cat > $D/historial-diario.sh <<'SH'
#!/bin/bash
CS=$(grep '^CRON_SECRET=' /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
r=$(curl -s -m 600 -X POST -H "Authorization: Bearer $CS" "http://127.0.0.1:3000/api/public/hooks/warm-cache")
echo "$(date '+%F %T') $(echo "$r" | tr -d '\n' | cut -c1-200)"
SH
chmod +x $D/historial-diario.sh
sudo tee /etc/systemd/system/cestalista-historial.service >/dev/null <<UNIT
[Unit]
Description=CestaLista: precios diarios para el historial
[Service]
Type=oneshot
User=ubuntu
ExecStart=/bin/bash -c '$D/historial-diario.sh >> $D/historial.log 2>&1; tail -n 500 $D/historial.log > $D/historial.tmp && mv $D/historial.tmp $D/historial.log'
UNIT
sudo tee /etc/systemd/system/cestalista-historial.timer >/dev/null <<UNIT
[Unit]
Description=CestaLista: historial de precios cada día a las 7:40
[Timer]
OnCalendar=*-*-* 07:40:00 Europe/Madrid
Persistent=true
[Install]
WantedBy=timers.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable -q --now cestalista-historial.timer
echo "   Próxima vez: $(systemctl list-timers cestalista-historial.timer --no-pager | sed -n 2p | awk '{print $1, $2, $3}')"
cnt() { cat > /tmp/c.mjs <<'JS'
const { DatabaseSync } = await import("node:sqlite");
const db = new DatabaseSync("/srv/cestalista/datos/precios.db", { readOnly: true });
const d = new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Madrid" }).format(new Date());
console.log(db.prepare("select count(*) n from price_history where day=?").get(d).n);
JS
node /tmp/c.mjs 2>/dev/null; rm -f /tmp/c.mjs; }
A=$(cnt)
echo "[2/3] Primera pasada ahora (tarda 1-2 minutos)..."
bash $D/historial-diario.sh
B=$(cnt)
echo "[3/3] Precios de hoy en el historial: antes $A → ahora $B"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
