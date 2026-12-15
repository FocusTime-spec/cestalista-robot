#!/bin/bash
# Cloud Shell: prueba rápida de Alcampo (3 búsquedas, separadas) y de los huecos
# del catálogo (Carrefour pechuga; Gadis tomate frito y espaguetis). Solo lee.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
echo "== VERSIÓN PUBLICADA (tiene que salir 'Catálogo: buscar también en singular/plural')"
cd /srv/cestalista/app 2>/dev/null && git log --oneline -1 2>/dev/null
D=$(mktemp -d)
cat > "$D/h.mjs" <<'JS'
const H = { "x-cl-internal": process.env.CRON_SECRET || "", "x-cl-warm": process.env.CRON_SECRET || "", accept: "application/json" };
const ask = async (st, q, fresh) => {
  const t0 = Date.now();
  try {
    const r = await fetch(`http://127.0.0.1:3000/api/public/${st}?q=${encodeURIComponent(q)}&limit=30${fresh ? "&fresh=1" : ""}`, { headers: H, signal: AbortSignal.timeout(45000) });
    const j = await r.json().catch(() => ({}));
    const res = j.results || [];
    console.log(`- ${st.padEnd(9)} "${q}": ${r.status} · ${res.length} resultados · ${Date.now() - t0} ms${j.stale ? " · (guardado)" : ""}${j.error ? " · " + String(j.error).slice(0, 80) : ""}`);
    for (const p of res.slice(0, 3)) console.log(`      ${p.name} — ${p.price} €`);
  } catch (e) { console.log(`- ${st} "${q}": FALLO ${e.name || e}`); }
};
console.log("\n== ALCAMPO (3 búsquedas nuevas, 5 s entre cada una)");
for (const q of ["leche entera", "pechuga de pollo", "tomate frito"]) { await ask("alcampo", q, true); await new Promise((z) => setTimeout(z, 5000)); }
console.log("\n== CARREFOUR (catálogo propio, no toca su web)");
for (const q of ["pechuga de pollo", "pechugas de pollo", "pechuga", "pollo"]) await ask("carrefour", q);
console.log("\n== GADIS (catálogo propio, no toca su web)");
for (const q of ["tomate frito", "tomate", "espaguetis", "spaghetti", "pasta"]) await ask("gadis", q);
JS
node --env-file=/srv/cestalista/.env "$D/h.mjs" 2>&1
rm -rf "$D"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
