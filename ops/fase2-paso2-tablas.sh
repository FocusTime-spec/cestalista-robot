#!/bin/bash
# Cloud Shell · FASE 2 · PASO 2: crea en la base de datos propia todas las
# tablas de CestaLista (las mismas que en Lovable), a partir de las
# migraciones del código. Las tareas programadas que llamaban a Lovable NO se
# crean (se montarán en el servidor más adelante). No toca la web.
# Se puede repetir: lo que ya exista simplemente se salta.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
set -e
APP=/srv/cestalista/app
DB=$(sudo docker ps --format '{{.Names}}' | grep -E '^supabase-db$' || true)
[ -z "$DB" ] && { echo "ERROR: la base de datos propia no está en marcha. Repite el paso 1."; exit 1; }
git -C $APP fetch -q origin main && git -C $APP reset -q --hard origin/main
# OJO: sin -i (si no, docker se "come" el resto de este guion) salvo al pasar archivos.
psql_db() { sudo docker exec $DB psql -U postgres -d postgres -X -q "$@" </dev/null; }
psql_in() { sudo docker exec -i $DB psql -U postgres -d postgres -X -q "$@"; }

echo "[1/3] Preparando..."
psql_db -c "create or replace function public._fase2_noop(variadic a text[]) returns bigint language sql as 'select 0::bigint';" >/dev/null || { echo "ERROR preparando la base de datos."; exit 1; }

echo "[2/3] Creando tablas ($(ls $APP/supabase/migrations/*.sql | wc -l) archivos)..."
OK=0; BAD=0; : > /tmp/fase2-errores.txt
for f in $(ls $APP/supabase/migrations/*.sql | sort); do
  # Las tareas programadas de Lovable no se crean aquí.
  sed -E 's/cron\.(schedule|unschedule)\(/public._fase2_noop(/g' "$f" > /tmp/mig.sql
  if OUT=$(psql_in -v ON_ERROR_STOP=1 --single-transaction < /tmp/mig.sql 2>&1); then
    OK=$((OK+1))
  else
    BAD=$((BAD+1))
    echo "$(basename $f): $(echo "$OUT" | grep -m1 ERROR | cut -c1-160)" >> /tmp/fase2-errores.txt
  fi
done
rm -f /tmp/mig.sql
psql_db -c "drop function if exists public._fase2_noop(text[]);" >/dev/null

echo "[3/3] Resultado:"
T=$(psql_db -t -A -c "select count(*) from information_schema.tables where table_schema='public' and table_type='BASE TABLE';")
F=$(psql_db -t -A -c "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public';")
R=$(psql_db -t -A -c "select count(*) from pg_tables where schemaname='public' and rowsecurity;")
J=$(psql_db -t -A -c "select count(*) from cron.job;" 2>/dev/null || echo 0)
echo "   Archivos aplicados bien: $OK · con error: $BAD"
echo "   Tablas creadas: $T (protegidas: $R) · funciones: $F · tareas programadas: $J"
if [ "$BAD" -gt 0 ]; then echo "   Errores (para Claude):"; sed 's/^/     /' /tmp/fase2-errores.txt | head -40; fi
echo "--- fin ---"
IN
