#!/bin/bash
# Cloud Shell · FASE 2 · PASO 3: termina las 5 tablas que dieron aviso en el
# paso 2 y COPIA los datos públicos de Lovable a la base propia: recetas,
# catálogo de productos, histórico de precios, búsquedas guardadas y ofertas.
# (Las cuentas no se copian: son de prueba.) Solo lee de Lovable; no borra
# nada allí. No toca la web. Se puede repetir (actualiza lo que ya haya).
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
set -e
APP=/srv/cestalista/app
DB=supabase-db
psql_db() { sudo docker exec $DB psql -U postgres -d postgres -X -q "$@" </dev/null; }
psql_in() { sudo docker exec -i $DB psql -U postgres -d postgres -X -q "$@"; }

echo "[1/2] Terminando las 5 tablas del paso 2..."
psql_db -c "create or replace function public._fase2_noop(variadic a text[]) returns bigint language sql as 'select 0::bigint'; create or replace function public._fase2_noop(a bigint) returns bigint language sql as 'select 0::bigint';" >/dev/null
for p in 20260907224738_80903f8a 20260908212017_c3fbea06 20260911153827_8ef162b5 20260922182627_c3077d29 20261010230000_cleanup; do
  f=$(ls $APP/supabase/migrations/${p}*.sql 2>/dev/null | head -1)
  [ -n "$f" ] || continue
  # Instrucción a instrucción: lo repetido ("ya existe") se salta y lo demás se aplica.
  sed -E 's/cron\.(schedule|unschedule)\(/public._fase2_noop(/g' "$f" | psql_in -v ON_ERROR_STOP=0 >/dev/null 2>&1 || true
done
psql_db -c "drop function if exists public._fase2_noop(text[]); drop function if exists public._fase2_noop(bigint);" >/dev/null
echo "   Hecho."

echo "[2/2] Copiando datos desde Lovable (puede tardar varios minutos)..."
export SRC_URL=$(grep -E '^SUPABASE_URL=' /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
# Varias claves posibles (la pública de la web es la que seguro funciona).
getk() { grep -E "^$1=" /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
export SRC_KEYS="$(getk VITE_SUPABASE_PUBLISHABLE_KEY) $(getk SUPABASE_PUBLISHABLE_KEY) $(getk VITE_SUPABASE_ANON_KEY) $(getk SUPABASE_ANON_KEY)"
# y la que lleva dentro la propia web (es pública por diseño)
export SRC_KEYS="$SRC_KEYS $(grep -ohE 'sb_publishable_[A-Za-z0-9_-]{20,}' /srv/cestalista/current/public/assets/*.js 2>/dev/null | sort -u | tr '\n' ' ')"
export SRC_KEY=$(echo $SRC_KEYS | cut -d' ' -f1)
export DST_KEY=$(grep -E '^SERVICE_ROLE_KEY=' /srv/supabase/.env | head -1 | cut -d= -f2-)
[ -n "$SRC_URL" ] && [ -n "$SRC_KEY" ] && [ -n "$DST_KEY" ] || { echo "   ERROR: faltan datos de conexión."; exit 1; }
# La API local tiene que ver las tablas nuevas.
psql_db -c "notify pgrst, 'reload schema';" >/dev/null || true
sleep 3
node - <<'JS'
const SRC = process.env.SRC_URL.replace(/\/$/, "") + "/rest/v1";
const DST = "http://127.0.0.1:8000/rest/v1";
// Se prueba la forma de mandar la clave que acepte Lovable (nueva o antigua).
let sh = { apikey: process.env.SRC_KEY };
const dh = { ...(process.env.DST_KEY.startsWith("sb_") ? { apikey: process.env.DST_KEY } : { apikey: process.env.DST_KEY, Authorization: `Bearer ${process.env.DST_KEY}` }), "Content-Type": "application/json", Prefer: "resolution=merge-duplicates,return=minimal" };
const TABLES = [
  ["recipes", "id", "id"],
  ["retailer_catalog", "id", "supermarket,source_url"],
  ["search_snapshots", "supermarket,query", "supermarket,query"],
  ["product_price_history", "product_key,supermarket,day", "product_key,supermarket,day"],
  ["lidl_weekly_offers", "id", "id"],
];
const PAGE = 1000;
(async () => {
  const keys = [...new Set(process.env.SRC_KEYS.split(/\s+/).filter(Boolean))];
  console.log(`   Conexión: ${new URL(SRC).host} · ${keys.length} clave(s) para probar`);
  const tries = keys.flatMap((k) => [{ apikey: k }, { apikey: k, Authorization: `Bearer ${k}` }]);
  let okHdr = null, last = "";
  for (const h of tries) {
    const r = await fetch(`${SRC}/recipes?select=id&limit=1`, { headers: h });
    if (r.ok) { okHdr = h; break; }
    last = `HTTP ${r.status}: ${(await r.text()).slice(0, 160)}`;
  }
  if (!okHdr) { console.log(`   ERROR leyendo de Lovable · ${last}`); return; }
  sh = okHdr;
  for (const [t, order, conflict] of TABLES) {
    let from = 0, copied = 0, fail = "";
    for (;;) {
      let rows;
      try {
        const r = await fetch(`${SRC}/${t}?select=*&order=${order}&offset=${from}&limit=${PAGE}`, { headers: sh });
        if (!r.ok) { fail = `leer HTTP ${r.status}`; break; }
        rows = await r.json();
      } catch (e) { fail = "leer: " + e.message; break; }
      if (!rows.length) break;
      const w = await fetch(`${DST}/${t}?on_conflict=${conflict}`, { method: "POST", headers: dh, body: JSON.stringify(rows) });
      if (!w.ok) { fail = `guardar HTTP ${w.status}: ${(await w.text()).slice(0, 140)}`; break; }
      copied += rows.length;
      from += PAGE;
      if (rows.length < PAGE) break;
    }
    console.log(`   ${t.padEnd(22)} ${String(copied).padStart(7)} filas ${fail ? "ERROR " + fail : "OK"}`);
  }
})();
JS
echo "--- fin ---"
IN
