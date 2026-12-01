#!/bin/bash
# Cloud Shell · FASE 2 · PASO 1: instala la base de datos propia (Supabase,
# la misma tecnología que usa Lovable por dentro) en el servidor de Oracle.
# - No toca la app que está funcionando ahora (va aparte, en otro puerto).
# - Las claves se crean y se guardan SOLO en el servidor (/srv/supabase/.env);
#   no se muestran en pantalla.
# - Queda accesible en https://cestalista.com/db (solo las partes públicas;
#   el panel de administración NO se publica).
# Se puede repetir sin miedo: si ya está instalado, solo lo comprueba.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
set -e
S=/srv/supabase
echo "[1/6] Comprobando espacio y memoria..."
FREE_GB=$(df -BG / | awk 'NR==2{gsub("G","",$4); print $4}')
MEM_GB=$(free -g | awk '/Mem:/{print $2}')
echo "   Disco libre: ${FREE_GB} GB · Memoria: ${MEM_GB} GB"
if [ "$FREE_GB" -lt 12 ]; then echo "   ERROR: hace falta al menos 12 GB libres. Para aquí y avisa a Claude."; exit 1; fi

echo "[2/6] Instalando Docker y Supabase (versión estable oficial)..."
if [ ! -f $S/docker-compose.yml ]; then
  sudo mkdir -p /srv && cd /srv
  curl -fsSL https://raw.githubusercontent.com/supabase/supabase/master/docker/setup.sh -o /tmp/sb-setup.sh
  # La salida se guarda aparte y se borra: el instalador imprime las claves.
  sudo sh /tmp/sb-setup.sh -y -p supabase >/tmp/sb-setup.log 2>&1 || { grep -iv "key\|secret\|password\|token" /tmp/sb-setup.log | tail -15; sudo rm -f /tmp/sb-setup.log; echo "   ERROR instalando."; exit 1; }
  sudo rm -f /tmp/sb-setup.log
  sudo chown -R ubuntu:ubuntu $S
  chmod 600 $S/.env
  # Puertos solo dentro del servidor (a internet solo sale por Caddy).
  sed -i -E 's/^(\s+- )(\$\{[^ ]*\}:[0-9]+(\/tcp)?)$/\1127.0.0.1:\2/' $S/docker-compose.yml
  echo "   Instalado."
else
  echo "   Ya estaba instalado."
fi
echo "   Docker $(sudo docker --version | cut -d' ' -f3 | tr -d ,)"

echo "[3/6] Ajustando direcciones..."
setv() { if grep -q "^$1=" $S/.env; then sed -i "s|^$1=.*|$1=$2|" $S/.env; else echo "$1=$2" >> $S/.env; fi; }
setv SUPABASE_PUBLIC_URL https://cestalista.com/db
setv API_EXTERNAL_URL https://cestalista.com/db/auth/v1
setv SITE_URL https://cestalista.com
setv ADDITIONAL_REDIRECT_URLS "https://cestalista.com/**,capacitor://localhost,https://localhost"
setv ENABLE_EMAIL_AUTOCONFIRM false
setv DISABLE_SIGNUP false
echo "   Hecho."

echo "[4/6] Claves: creadas por el instalador y guardadas solo en $S/.env"

echo "[5/6] Arrancando la base de datos (la primera vez tarda unos minutos)..."
cd $S
sudo docker compose pull -q >/tmp/sb-pull.log 2>&1 || { tail -10 /tmp/sb-pull.log; echo "   ERROR descargando."; exit 1; }
sudo docker compose up -d >/tmp/sb-up.log 2>&1 || { tail -15 /tmp/sb-up.log; echo "   ERROR arrancando."; exit 1; }
for i in $(seq 1 40); do
  C=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/auth/v1/health -H "apikey: $(grep '^ANON_KEY=' $S/.env | cut -d= -f2-)" || true)
  [ "$C" = "200" ] && break
  sleep 6
done
echo "   Servicios: $(sudo docker compose ps --format '{{.State}}' | sort | uniq -c | tr '\n' ' ')"

echo "[6/6] Publicando en https://cestalista.com/db (solo lo necesario)..."
if ! grep -q '@supabase' /etc/caddy/Caddyfile; then
  sudo cp /etc/caddy/Caddyfile /etc/caddy/Caddyfile.antes-fase2
  sudo python3 - <<'PY'
p="/etc/caddy/Caddyfile"
s=open(p).read()
block="""	@supabase path /db/rest/* /db/auth/* /db/storage/* /db/realtime/*
	handle @supabase {
		uri strip_prefix /db
		reverse_proxy 127.0.0.1:8000
	}
"""
i=s.index("\treverse_proxy 127.0.0.1:3000")
s=s[:i]+block+s[i:]
open(p,"w").write(s)
PY
  if sudo caddy validate --config /etc/caddy/Caddyfile >/tmp/caddy-val.log 2>&1; then
    sudo systemctl reload caddy
  else
    sudo cp /etc/caddy/Caddyfile.antes-fase2 /etc/caddy/Caddyfile
    tail -5 /tmp/caddy-val.log; echo "   ERROR en Caddy: dejado como estaba (la web sigue igual)."; exit 1
  fi
fi
sleep 2
A=$(grep '^ANON_KEY=' $S/.env | cut -d= -f2-)
C1=$(curl -s -o /dev/null -w '%{http_code}' https://cestalista.com/db/auth/v1/health -H "apikey: $A")
C2=$(curl -s -o /dev/null -w '%{http_code}' https://cestalista.com/)
echo ""
echo "   Base de datos propia: $([ "$C1" = "200" ] && echo 'FUNCIONANDO ✅' || echo "no responde ($C1) ❌")"
echo "   Web cestalista.com:   $([ "$C2" = "200" ] || [ "$C2" = "302" ] && echo 'igual que antes ✅' || echo "ojo ($C2) ❌")"
echo "--- fin ---"
IN
