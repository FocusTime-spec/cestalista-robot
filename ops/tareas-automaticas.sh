#!/bin/bash
# Cloud Shell · 24/12/2026 · Tareas automáticas de pagos y avisos EN EL SERVIDOR
# PROPIO (antes las lanzaba Lovable). Instala un temporizador que cada hora:
#   - convierte en pago las pruebas gratis de 7 días que han terminado (convert-trials)
#   - a las 10:xx (hora de Madrid): recordatorio de fin de prueba, recordatorio de
#     renovación, alertas de precio y salud de los supermercados.
# Antes de encenderlo comprueba si hay pruebas ya terminadas sin cobrar: si las
# hay, NO enciende nada y las enseña (para que Cristina decida). No enseña claves.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
set -e
E=/srv/cestalista/.env
g() { sudo grep -E "^$1=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
SRK=$(g SUPABASE_SERVICE_ROLE_KEY)
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)
P=$(curl -s -H "apikey: $SRK" -H "Authorization: Bearer $SRK" "http://127.0.0.1:8000/rest/v1/pro_trials?select=user_id,ends_at,plan&ends_at=lte.$NOW&converted_at=is.null&canceled_at=is.null&environment=eq.live")
N=$(echo "$P" | python3 -c 'import sys,json; print(len(json.load(sys.stdin)))' 2>/dev/null || echo "?")
echo " [1/3] Pruebas gratis ya terminadas y sin cobrar: $N"
if [ "$N" != "0" ]; then
  echo "$P" | python3 -c '
import sys,json,os,urllib.request
for t in json.load(sys.stdin):
    print("   -", t["user_id"][:8], "terminó", t["ends_at"][:10], "plan", t["plan"])'
  echo "   ⛔ No enciendo nada: si lo encendiera, se cobraría a estas cuentas. Pásale la captura a Claude."
  exit 0
fi
echo " [2/3] Instalando el temporizador…"
sudo tee /srv/cestalista/tareas.sh >/dev/null <<'SH'
#!/bin/bash
# Lanzado cada hora por cestalista-tareas.timer (24/12/2026).
CS=$(grep -E '^CRON_SECRET=' /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
L=/var/log/cestalista-tareas.log
run() { r=$(curl -s -m 280 -o /tmp/tarea.out -w '%{http_code}' -X POST -H "Authorization: Bearer $CS" "http://127.0.0.1:3000/api/public/hooks/$1"); echo "$(TZ=Europe/Madrid date '+%d/%m %H:%M') $1 → $r $(head -c 200 /tmp/tarea.out)" >> $L; }
run convert-trials
if [ "$(TZ=Europe/Madrid date +%H)" = "10" ]; then
  run trial-reminders; run renewal-reminders; run check-price-alerts; run check-scraper-health
fi
tail -n 500 $L > $L.tmp && mv $L.tmp $L
SH
sudo chmod 700 /srv/cestalista/tareas.sh
sudo tee /etc/systemd/system/cestalista-tareas.service >/dev/null <<'U'
[Unit]
Description=CestaLista - tareas automaticas (pruebas, recordatorios, alertas)
[Service]
Type=oneshot
ExecStart=/srv/cestalista/tareas.sh
U
sudo tee /etc/systemd/system/cestalista-tareas.timer >/dev/null <<'U'
[Unit]
Description=CestaLista - tareas automaticas cada hora
[Timer]
OnCalendar=*-*-* *:07:00
Persistent=true
[Install]
WantedBy=timers.target
U
sudo systemctl daemon-reload
sudo systemctl enable --now cestalista-tareas.timer >/dev/null 2>&1
echo " [3/3] Primera vuelta ahora (solo convertir pruebas; no hay ninguna pendiente):"
sudo /srv/cestalista/tareas.sh
sudo tail -n 1 /var/log/cestalista-tareas.log | sed 's/^/   /'
echo "   Próxima: $(systemctl list-timers cestalista-tareas.timer --no-pager | sed -n 2p | awk '{print $2, $3}')"
echo "   ✅ Temporizador encendido."
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
