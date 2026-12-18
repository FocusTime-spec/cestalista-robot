#!/bin/bash
# Cloud Shell · FASE 2 · PASO 4: copia a la base propia del servidor las tablas
# privadas de Lovable (lista de espera, bajas de correo) y pone al día el
# catálogo y el historial de precios. Lee de Lovable por el puente de
# administración (solo lectura; no borra nada allí). No toca la web.
# Se puede repetir: actualiza lo que ya haya, sin duplicar.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
getk() { grep -E "^$1=" "$2" | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
export BRIDGE_SECRET=$(getk ADMIN_BRIDGE_SECRET /srv/cestalista/.env)
export BRIDGE_URL=$(getk LOVABLE_BACKEND_URL /srv/cestalista/.env)
export DST_KEY=$(getk SERVICE_ROLE_KEY /srv/supabase/.env)
[ -n "$BRIDGE_SECRET" ] && [ -n "$DST_KEY" ] || { echo "ERROR: faltan datos de conexión (puente o base propia)."; exit 1; }
sudo docker exec supabase-db psql -U postgres -d postgres -X -q -c "notify pgrst, 'reload schema';" </dev/null >/dev/null 2>&1 || true
D=$(mktemp -d)
cat > "$D/c.mjs" <<'JS'
const BR = (process.env.BRIDGE_URL || "https://project--6bb7450b-5865-4df2-bbb5-6f4045dd928f.lovable.app").replace(/\/$/, "") + "/api/public/admin/rpc";
const DST = "http://127.0.0.1:8000/rest/v1";
const K = process.env.DST_KEY;
const dh = { ...(K.startsWith("sb_") ? { apikey: K } : { apikey: K, Authorization: `Bearer ${K}` }), "Content-Type": "application/json", Prefer: "resolution=merge-duplicates,return=minimal" };
const TABLES = [
  // [tabla, columnas únicas para no duplicar]
  ["waitlist_subscribers", "email"],
  ["suppressed_emails", "email"],
  ["email_unsubscribe_tokens", "email"],
  ["lidl_weekly_offers", "id"],
  ["retailer_catalog", "supermarket,source_url"],
  ["retailer_crawl_queue", "supermarket,url"],
  ["product_price_history", "product_key,supermarket,day"],
];
const PAGE = 1000;
async function bridge(table, from) {
  const r = await fetch(BR, { method: "POST", headers: { "Content-Type": "application/json", Authorization: `Bearer ${process.env.BRIDGE_SECRET}` }, body: JSON.stringify({ op: "table-export", payload: { table, from, size: PAGE } }) });
  const j = await r.json().catch(() => ({}));
  if (!r.ok || j.ok === false) throw new Error(j.error || `HTTP ${r.status}`);
  return j.data.rows;
}
for (const [t, conflict] of TABLES) {
  let from = 0, copied = 0, fail = "";
  for (;;) {
    let rows;
    try { rows = await bridge(t, from); } catch (e) { fail = "leer: " + e.message; break; }
    if (!rows.length) break;
    const w = await fetch(`${DST}/${t}?on_conflict=${conflict}`, { method: "POST", headers: dh, body: JSON.stringify(rows) });
    if (!w.ok) { fail = `guardar HTTP ${w.status}: ${(await w.text()).slice(0, 140)}`; break; }
    copied += rows.length; from += PAGE;
    if (t === "product_price_history" && copied % 20000 === 0) console.log(`      … ${copied} precios copiados`);
    if (rows.length < PAGE) break;
  }
  if (/op desconocid|unknown|no permitida|not found|404/i.test(fail) && t === TABLES[0][0]) {
    console.log("   El puente de Lovable todavía no tiene la función nueva. Espera unos minutos (o dale a Publish en Lovable) y repite.");
    process.exit(0);
  }
  console.log(`   ${t.padEnd(26)} ${String(copied).padStart(7)} filas ${fail ? "ERROR " + fail : "OK"}`);
}
JS
echo "Copiando desde Lovable (el historial de precios puede tardar varios minutos)..."
node "$D/c.mjs" 2>&1
rm -rf "$D"
echo ""
echo "== Comprobación en la base propia"
for t in waitlist_subscribers suppressed_emails retailer_catalog product_price_history; do
  printf "   %-26s %s filas\n" "$t" "$(sudo docker exec supabase-db psql -U postgres -d postgres -X -At -c "select count(*) from public.$t" </dev/null)"
done
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
