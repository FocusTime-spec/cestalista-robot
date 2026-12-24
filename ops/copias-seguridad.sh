#!/bin/bash
# Cloud Shell · 24/12/2026 · COPIAS DE SEGURIDAD automáticas de CestaLista.
# 1) Crea en Oracle (gratis) el cubo privado "cestalista-copias" y un enlace
#    SOLO DE ESCRITURA para que el servidor deje ahí sus copias (el enlace se
#    guarda solo en el servidor; no se enseña).
# 2) Instala en el servidor una copia diaria a las 4:20 (hora de Madrid):
#    base de datos (cuentas, suscripciones, listas…), historial de precios,
#    configuración y datos de la oficina. Guarda las 7 últimas en el servidor y
#    sube cada una al cubo (una por día de la semana + una por mes).
# 3) Hace la primera copia ahora y comprueba que se puede leer.
set -e
IP=$(cat ~/.cestalista-ip)
S="ssh -i $HOME/.ssh/cestalista ubuntu@$IP"
echo " [1/3] Almacenamiento en Oracle"
if $S -n "sudo test -s /srv/cestalista/.copias-par"; then
  echo "   ✅ El servidor ya tenía su enlace de copias (no creo otro)."
else
  COMP=$($S -n "curl -s -H 'Authorization: Bearer Oracle' http://169.254.169.254/opc/v2/instance/" | python3 -c 'import sys,json;print(json.load(sys.stdin)["compartmentId"])')
  REG=$($S -n "curl -s -H 'Authorization: Bearer Oracle' http://169.254.169.254/opc/v2/instance/" | python3 -c 'import sys,json;print(json.load(sys.stdin)["canonicalRegionName"])')
  if oci os bucket get --bucket-name cestalista-copias >/dev/null 2>&1; then echo "   ✅ El cubo cestalista-copias ya existía."
  else oci os bucket create --compartment-id "$COMP" --name cestalista-copias --public-access-type NoPublicAccess >/dev/null && echo "   ✅ Cubo privado cestalista-copias creado."; fi
  EXP=$(date -u -d '+3 years' +%Y-%m-%dT%H:%M:%SZ)
  URI=$(oci os preauth-request create --bucket-name cestalista-copias --name servidor-copias --access-type AnyObjectWrite --time-expires "$EXP" --query 'data."access-uri"' --raw-output)
  echo "https://objectstorage.$REG.oraclecloud.com$URI" | $S "sudo tee /srv/cestalista/.copias-par >/dev/null && sudo chmod 600 /srv/cestalista/.copias-par"
  echo "   ✅ Enlace de solo escritura guardado en el servidor (caduca en 3 años)."
fi
echo " [2/3] Copia diaria en el servidor"
$S 'bash -s' <<'IN'
set -e
sudo mkdir -p /srv/copias && sudo chmod 700 /srv/copias
sudo tee /srv/cestalista/copia.sh >/dev/null <<'SH'
#!/bin/bash
# Copia de seguridad diaria (24/12/2026). Lanzada por cestalista-copia.timer.
set -o pipefail
D=$(TZ=Europe/Madrid date +%Y%m%d-%H%M); T=/srv/copias/tmp-$D; mkdir -p $T
L=/var/log/cestalista-copia.log; log() { echo "$(TZ=Europe/Madrid date '+%d/%m %H:%M') $*" >> $L; }
ok=1
# Base de datos completa (cuentas, suscripciones, listas, pruebas…)
if ! docker exec supabase-db pg_dump -U supabase_admin -d postgres -Fc > $T/basedatos.dump 2>$T/err.txt; then
  docker exec supabase-db pg_dump -U postgres -d postgres -Fc > $T/basedatos.dump 2>>$T/err.txt || { ok=0; log "ERROR pg_dump: $(head -c 200 $T/err.txt)"; }
fi
docker exec supabase-db pg_dumpall -U supabase_admin --roles-only > $T/roles.sql 2>/dev/null || true
# Historial de precios (copia consistente aunque la web esté escribiendo)
python3 -c "import sqlite3;s=sqlite3.connect('/srv/cestalista/datos/precios.db');d=sqlite3.connect('$T/precios.db');s.backup(d);d.close()" || { ok=0; log "ERROR precios"; }
# Configuración y datos de la oficina
cp /srv/cestalista/.env $T/app.env 2>/dev/null; cp /srv/supabase/.env $T/supabase.env 2>/dev/null; cp /srv/supabase/docker/.env $T/supabase-docker.env 2>/dev/null
cp -r /srv/cestalista/oficina $T/oficina 2>/dev/null; cp /etc/caddy/Caddyfile $T/Caddyfile 2>/dev/null
rm -f $T/err.txt
F=/srv/copias/cestalista-$D.tar.gz
tar -czf $F -C $T . && rm -rf $T
SZ=$(du -h $F | cut -f1)
# Subir fuera del servidor: una por día de la semana (se pisa cada semana) y una por mes
PAR=$(cat /srv/cestalista/.copias-par 2>/dev/null)
up=""
if [ -n "$PAR" ]; then
  for name in "semana-$(TZ=Europe/Madrid date +%u)-$(TZ=Europe/Madrid date +%a).tar.gz" "mes-$(TZ=Europe/Madrid date +%Y-%m).tar.gz"; do
    c=$(curl -s -o /dev/null -w '%{http_code}' -X PUT --data-binary @$F "${PAR}${name}" -m 600); up="$up $name:$c"; [ "$c" = 200 ] || ok=0
  done
fi
ls -1t /srv/copias/cestalista-*.tar.gz | tail -n +8 | xargs -r rm -f
[ $ok = 1 ] && log "OK $SZ subida:$up" || log "CON ERRORES $SZ subida:$up"
SH
sudo chmod 700 /srv/cestalista/copia.sh
sudo tee /etc/systemd/system/cestalista-copia.service >/dev/null <<'U'
[Unit]
Description=CestaLista - copia de seguridad diaria
[Service]
Type=oneshot
ExecStart=/srv/cestalista/copia.sh
U
sudo tee /etc/systemd/system/cestalista-copia.timer >/dev/null <<'U'
[Unit]
Description=CestaLista - copia de seguridad diaria 04:20
[Timer]
OnCalendar=*-*-* 04:20:00 Europe/Madrid
Persistent=true
[Install]
WantedBy=timers.target
U
sudo systemctl daemon-reload && sudo systemctl enable --now cestalista-copia.timer >/dev/null 2>&1
echo "   ✅ Copia diaria programada a las 4:20."
echo " [3/3] Primera copia ahora (puede tardar un poco)…"
sudo /srv/cestalista/copia.sh
echo "   $(sudo tail -n 1 /var/log/cestalista-copia.log)"
F=$(sudo ls -1t /srv/copias/cestalista-*.tar.gz | head -1)
X=$(mktemp -d); sudo tar -xzf $F -C $X ./basedatos.dump ./precios.db 2>/dev/null
n=$(sudo docker exec -i supabase-db pg_restore -l < $X/basedatos.dump 2>/dev/null | grep -c "TABLE DATA" || true)
u=$(sudo docker exec -i supabase-db pg_restore -l < $X/basedatos.dump 2>/dev/null | grep -c "TABLE DATA auth users" || true)
p=$(sudo python3 -c "import sqlite3;print(sqlite3.connect('$X/precios.db').execute('select count(*) from price_history').fetchone()[0])" 2>/dev/null || echo 0)
sudo rm -rf $X
[ "$n" -gt 10 ] && echo "   ✅ La copia de la base de datos se puede leer: $n tablas con datos (cuentas incluidas: $([ "$u" -ge 1 ] && echo sí || echo NO))" || echo "   ❌ La copia de la base de datos no se lee bien ($n tablas)"
[ "$p" -gt 1000 ] && echo "   ✅ Historial de precios en la copia: $p" || echo "   ❌ Historial de precios en la copia: $p"
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
