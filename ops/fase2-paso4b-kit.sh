#!/bin/bash
# Cloud Shell · FASE 2 · PASO 4b: trae de Kit (donde se apunta la lista de
# espera) todas las personas activas y las guarda también en la base propia.
# Solo lee de Kit. No muestra correos en pantalla, solo cuántos hay.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
getk() { grep -E "^$1=" "$2" | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
export KIT_SECRET=$(getk KIT_API_SECRET /srv/cestalista/.env)
export KIT_FORM=$(getk KIT_FORM_ID /srv/cestalista/.env); KIT_FORM=${KIT_FORM:-10035661}; export KIT_FORM
export DST_KEY=$(getk SERVICE_ROLE_KEY /srv/supabase/.env)
[ -n "$KIT_SECRET" ] || { echo "ERROR: el servidor no tiene la clave secreta de Kit (KIT_API_SECRET)."; exit 1; }
D=$(mktemp -d)
cat > "$D/k.mjs" <<'JS'
const K = process.env.DST_KEY;
const dh = { ...(K.startsWith("sb_") ? { apikey: K } : { apikey: K, Authorization: `Bearer ${K}` }), "Content-Type": "application/json", Prefer: "resolution=merge-duplicates,return=minimal" };
let page = 1, all = [];
for (;;) {
  const r = await fetch(`https://api.convertkit.com/v3/forms/${process.env.KIT_FORM}/subscriptions?api_secret=${encodeURIComponent(process.env.KIT_SECRET)}&subscriber_state=active&page=${page}`);
  if (!r.ok) { console.log(`   ERROR leyendo Kit: HTTP ${r.status}`); process.exit(0); }
  const j = await r.json();
  for (const s of j.subscriptions ?? []) {
    const email = String(s.subscriber?.email_address ?? "").trim().toLowerCase();
    if (email) all.push({ email, created_at: s.created_at ?? s.subscriber?.created_at ?? new Date().toISOString(), unsubscribed_at: null });
  }
  if (!j.total_pages || page >= j.total_pages) break;
  page++;
}
console.log(`   En Kit: ${all.length} personas activas`);
if (all.length) {
  const w = await fetch("http://127.0.0.1:8000/rest/v1/waitlist_subscribers?on_conflict=email", { method: "POST", headers: dh, body: JSON.stringify(all) });
  if (!w.ok) {
    // si la tabla no tiene created_at, se guarda solo el correo
    const w2 = await fetch("http://127.0.0.1:8000/rest/v1/waitlist_subscribers?on_conflict=email", { method: "POST", headers: dh, body: JSON.stringify(all.map(({ email }) => ({ email, unsubscribed_at: null }))) });
    console.log(w2.ok ? "   Guardadas en la base propia ✅" : `   ERROR guardando: HTTP ${w2.status} ${(await w2.text()).slice(0, 140)}`);
  } else console.log("   Guardadas en la base propia ✅");
}
JS
node "$D/k.mjs" 2>&1; rm -rf "$D"
printf "   Lista de espera en la base propia: %s personas\n" "$(sudo docker exec supabase-db psql -U postgres -d postgres -X -At -c "select count(*) from public.waitlist_subscribers where unsubscribed_at is null" </dev/null)"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
