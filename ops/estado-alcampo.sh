#!/bin/bash
# Cloud Shell: qué versión está publicada y qué contesta Alcampo ahora mismo. Solo lee.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
echo "== VERSIÓN PUBLICADA"
cd /srv/cestalista/app 2>/dev/null && git log --oneline -3 2>/dev/null
echo "== ÚLTIMAS LÍNEAS DE ACTUALIZAR.LOG"
tail -n 8 /srv/cestalista/actualizar.log 2>/dev/null
D=$(mktemp -d)
cat > "$D/a.mjs" <<'JS'
const H = { "x-cl-warm": process.env.CRON_SECRET || "", accept: "application/json" };
for (const q of ["arroz", "atun"]) {
  const t0 = Date.now();
  const r = await fetch(`http://127.0.0.1:3000/api/public/alcampo?q=${q}&limit=30&fresh=1`, { headers: H, signal: AbortSignal.timeout(40000) });
  const j = await r.json().catch(() => ({}));
  console.log(`\n== ALCAMPO "${q}" (búsqueda nueva): estado ${r.status} · ${Date.now() - t0} ms · ${(j.results || []).length} resultados`);
  console.log("   respuesta:", JSON.stringify({ ...j, results: (j.results || []).slice(0, 2).map((p) => `${p.name} ${p.price}€`) }).slice(0, 400));
}
JS
node --env-file=/srv/cestalista/.env "$D/a.mjs" 2>&1
rm -rf "$D"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
