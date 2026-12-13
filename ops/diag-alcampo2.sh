#!/bin/bash
# Cloud Shell: segunda mirada a Alcampo (robots.txt completo y formato de la página). Solo lee.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
D=$(mktemp -d)
cat > "$D/d.mjs" <<'JS'
const UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36";
const rb = await (await fetch("https://www.compraonline.alcampo.es/robots.txt")).text();
console.log("== ROBOTS.TXT (sin comentarios)");
console.log(rb.split("\n").filter((l) => l.trim() && !l.trim().startsWith("#")).join("\n"));
const html = await (await fetch("https://www.compraonline.alcampo.es/search?q=arroz", { headers: { "User-Agent": UA, Accept: "text/html", "Accept-Language": "es-ES" } })).text();
const parts = html.split(/data-test="fop-wrapper:([0-9a-f-]+)"/);
const chunk = (parts[2] || "").slice(0, 10000);
console.log("\n== PRIMER PRODUCTO");
console.log("título:", (chunk.match(/data-test="fop-title"[^>]*>([^<]+)</) || [])[1] || "NO ENCONTRADO");
console.log("precio (bloque):", ((chunk.match(/data-test="fop-price"[^>]*>([\s\S]*?)<\/span>/) || [])[1] || "NO ENCONTRADO").replace(/<[^>]+>/g, "").slice(0, 60));
const tags = [...new Set([...chunk.matchAll(/data-test="([^"]+)"/g)].map((m) => m[1]))];
console.log("etiquetas data-test:", tags.slice(0, 30).join(", "));
const i = chunk.search(/€/);
console.log("alrededor del primer €:", chunk.slice(Math.max(0, i - 300), i + 60).replace(/\s+/g, " "));
JS
node "$D/d.mjs" 2>&1
rm -rf "$D"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
