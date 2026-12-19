#!/bin/bash
# Cloud Shell · FASE 2 · PASO 6 (prueba): monta una SEGUNDA copia de CestaLista
# en https://prueba.cestalista.com que usa la base de datos PROPIA del servidor.
# cestalista.com NO se toca: sigue igual, con Lovable. Se puede repetir.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
set -e
S=/srv/supabase; P=/srv/cestalista-prueba; MAIN=/srv/cestalista
getk() { grep -E "^$1=" "$2" | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
psql_db() { sudo docker exec supabase-db psql -U postgres -d postgres -X -q "$@" </dev/null; }
psql_in() { sudo docker exec -i supabase-db psql -U postgres -d postgres -X -q "$@"; }

echo "[1/6] Cambios nuevos en las tablas (solo los posteriores a la copia)..."
psql_db -c "create table if not exists public._fase2_migs(name text primary key, at timestamptz default now()); revoke all on public._fase2_migs from anon, authenticated;" >/dev/null
git -C $MAIN/app fetch -q origin main && git -C $MAIN/app reset -q --hard origin/main
for f in $(ls $MAIN/app/supabase/migrations/*.sql | sort); do
  n=$(basename $f); [[ "$n" > "20261201" ]] || continue
  [ "$(psql_db -At -c "select 1 from public._fase2_migs where name='$n'")" = "1" ] && continue
  if psql_in -v ON_ERROR_STOP=1 --single-transaction < $f >/dev/null 2>/tmp/mig.err; then
    psql_db -c "insert into public._fase2_migs(name) values ('$n')" >/dev/null; echo "   $n ✅"
  else echo "   $n ERROR: $(grep -m1 ERROR /tmp/mig.err | cut -c1-120)"; fi
done
psql_db -c "notify pgrst, 'reload schema';" >/dev/null

echo "[2/6] Claves de la copia de prueba (apuntando a la base propia)..."
sudo mkdir -p $P && sudo chown ubuntu:ubuntu $P
cp $MAIN/.env $P/.env
ANON=$(getk ANON_KEY $S/.env); SRV=$(getk SERVICE_ROLE_KEY $S/.env)
setv() { if grep -qE "^$1=" $P/.env; then sed -i "s|^$1=.*|$1=$2|" $P/.env; else echo "$1=$2" >> $P/.env; fi; }
setv VITE_SUPABASE_URL https://cestalista.com/db
setv VITE_SUPABASE_PUBLISHABLE_KEY "$ANON"
setv VITE_OWN_BACKEND 1
setv SUPABASE_URL http://127.0.0.1:8000
setv SUPABASE_PUBLISHABLE_KEY "$ANON"
setv PRELAUNCH 0   # la copia va con contraseña; sin lista de espera
setv SUPABASE_SERVICE_ROLE_KEY "$SRV"
setv ADMIN_BRIDGE_LOCAL 1
chmod 600 $P/.env

echo "[3/6] Construyendo la copia (tarda unos minutos)..."
export PATH="$HOME/.bun/bin:$PATH"
rm -rf $P/app && cp -a $MAIN/app $P/app
cd $P/app && rm -rf .output
cp $P/.env .env.production
NITRO_PRESET=node-server npx vite build >/tmp/clp-build.log 2>&1 || { rm -f .env.production; tail -15 /tmp/clp-build.log; echo "   ERROR al construir."; exit 1; }
rm -f .env.production
rm -rf $P/current && cp -a .output $P/current

echo "[4/6] Servicio (puerto 3100)..."
sudo tee /etc/systemd/system/cestalista-prueba.service >/dev/null <<UNIT
[Unit]
Description=CestaLista (prueba, base propia)
After=network-online.target
[Service]
User=ubuntu
WorkingDirectory=$P/current
Environment=NODE_ENV=production PORT=3100 HOST=127.0.0.1
ExecStart=/usr/bin/node --env-file=$P/.env $P/current/server/index.mjs
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload && sudo systemctl enable -q cestalista-prueba && sudo systemctl restart cestalista-prueba

echo "[5/6] Dirección prueba.cestalista.com y vuelta del inicio de sesión..."
if ! grep -q 'prueba.cestalista.com' /etc/caddy/Caddyfile; then
  sudo cp /etc/caddy/Caddyfile /etc/caddy/Caddyfile.antes-prueba
  printf '\nprueba.cestalista.com {\n\treverse_proxy 127.0.0.1:3100\n}\n' | sudo tee -a /etc/caddy/Caddyfile >/dev/null
  if sudo caddy validate --config /etc/caddy/Caddyfile >/tmp/caddy-val.log 2>&1; then sudo systemctl reload caddy
  else sudo cp /etc/caddy/Caddyfile.antes-prueba /etc/caddy/Caddyfile; tail -3 /tmp/caddy-val.log; echo "   ERROR en Caddy (dejado como estaba)."; fi
fi
R=$(getk ADDITIONAL_REDIRECT_URLS $S/.env)
if ! echo "$R" | grep -q prueba.cestalista.com; then
  sed -i "s|^ADDITIONAL_REDIRECT_URLS=.*|ADDITIONAL_REDIRECT_URLS=$R,https://prueba.cestalista.com/**|" $S/.env
  (cd $S && sudo docker compose up -d auth >/dev/null 2>&1)
fi

echo "[6/6] Comprobando..."
sleep 6
for p in / /comparador /pro /api/public/recipes; do printf "   %-22s %s\n" "$p" "$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 http://127.0.0.1:3100$p)"; done
# 19/12: la IP de entrada es la de cestalista.com (la de salida, ipify, es otra),
# y el comodín *.cestalista.com de Porkbun responde aunque no exista "prueba".
MYIP=$(getent hosts cestalista.com | awk '{print $1}' | head -1)
DNS=$(getent hosts prueba.cestalista.com | awk '{print $1}' | head -1)
echo ""
if [ -n "$DNS" ] && [ "$DNS" = "$MYIP" ]; then
  echo "   prueba.cestalista.com ya apunta a $DNS ✅ (abre https://prueba.cestalista.com en el navegador)"
else
  echo "   FALTA un paso tuyo en Porkbun: añade un registro"
  echo "      Tipo: A    Host: prueba    Answer: $MYIP    TTL: 600"
fi
echo "   cestalista.com sigue igual: $(curl -s -o /dev/null -w '%{http_code}' https://cestalista.com/)"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
