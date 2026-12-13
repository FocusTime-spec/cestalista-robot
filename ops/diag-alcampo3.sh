#!/bin/bash
# Cloud Shell: cómo es la página de Alcampo cuando la búsqueda no trae el formato normal. Solo lee.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
D=$(mktemp -d)
cat > "$D/d.mjs" <<'JS'
const UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36";
for (const q of ["aceite de oliva", "yogur natural"]) {
  const r = await fetch(`https://www.compraonline.alcampo.es/search?q=${encodeURIComponent(q)}`, { headers: { "User-Agent": UA, Accept: "text/html", "Accept-Language": "es-ES" } });
  const t = await r.text();
  const tags = {}; for (const m of t.matchAll(/data-test="([a-z-]+)/g)) tags[m[1]] = (tags[m[1]] || 0) + 1;
  console.log(`\n== "${q}": ${r.status} · ${t.length} bytes · redirige a: ${r.url}`);
  console.log("   data-test más frecuentes:", Object.entries(tags).sort((a, b) => b[1] - a[1]).slice(0, 15).map(([k, v]) => `${k}×${v}`).join(", "));
  console.log("   precios '€' en la página:", (t.match(/\d+,\d{2}\s*€/g) || []).length, "· product links:", (t.match(/href="\/products\//g) || []).length);
  await new Promise((z) => setTimeout(z, 3000));
}
JS
node "$D/d.mjs" 2>&1
rm -rf "$D"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
