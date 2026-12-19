#!/bin/bash
# Cloud Shell · FASE 2 · ESTADO: cómo está la base de datos propia del servidor
# comparada con la de Lovable. Solo lee; no cambia nada.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
DB=supabase-db
echo "== Contenedores de la base propia"
sudo docker ps --format '{{.Names}}: {{.Status}}' | grep -E '^supabase' | sort | sed 's/^/   /' || echo "   (ninguno en marcha)"
echo ""
echo "== Disco y memoria"
df -h / | awk 'NR==2{print "   Disco: "$3" usados de "$2" ("$5")"}'; free -h | awk '/Mem:/{print "   Memoria: "$3" usados de "$2}'
echo ""
echo "== Filas por tabla: BASE PROPIA vs LOVABLE"
export SRC_URL=$(grep -E '^SUPABASE_URL=' /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
export SRC_KEY=$(grep -ohE 'sb_publishable_[A-Za-z0-9_-]{20,}' /srv/cestalista/current/public/assets/*.js 2>/dev/null | head -1)
TABLES=$(sudo docker exec $DB psql -U postgres -d postgres -X -At -c "select table_name from information_schema.tables where table_schema='public' and table_type='BASE TABLE' order by 1" </dev/null)
N=0
for t in $TABLES; do
  N=$((N+1))
  own=$(sudo docker exec $DB psql -U postgres -d postgres -X -At -c "select count(*) from public.\"$t\"" </dev/null 2>/dev/null)
  lov=$(curl -s -o /dev/null -D - -H "apikey: $SRC_KEY" -H "Prefer: count=exact" -H "Range: 0-0" "$SRC_URL/rest/v1/$t?select=*" 2>/dev/null | grep -i '^content-range' | sed 's/.*\///' | tr -d '\r')
  printf "   %-34s propia %8s   lovable %8s\n" "$t" "${own:-?}" "${lov:-privada}"
done
echo "   ($N tablas en la base propia)"
echo ""
echo "== La app ¿a qué base apunta ahora?"
grep -E '^(SUPABASE_URL|VITE_SUPABASE_URL)=' /srv/cestalista/.env | sed -E 's/=(https?:\/\/[^.]{4})[^ ]*/=\1…/' | sed 's/^/   /'
echo ""
echo "✅ Listo. Captura (o varias) y pásaselas a Claude."
IN
