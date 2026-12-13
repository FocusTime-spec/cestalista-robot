#!/bin/bash
# Cloud Shell: mira por qué la búsqueda de Alcampo devuelve vacío. Solo lee.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
D=$(mktemp -d)
cat > "$D/d.mjs" <<'JS'
const UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36";
const show = async (label, url, accept = "text/html") => {
  try {
    const r = await fetch(url, { headers: { "User-Agent": UA, Accept: accept, "Accept-Language": "es-ES,es;q=0.9" }, signal: AbortSignal.timeout(15000), redirect: "manual" });
    const t = await r.text();
    console.log(`\n== ${label}\n   estado ${r.status} · ${t.length} bytes · redirige: ${r.headers.get("location") || "no"}`);
    console.log("   fop-wrapper:", (t.match(/fop-wrapper:/g) || []).length, "· fop-title:", (t.match(/fop-title/g) || []).length, "· captcha/bloqueo:", /captcha|cf-chl|access denied|blocked|akamai/i.test(t));
    console.log("   empieza:", t.replace(/\s+/g, " ").slice(0, 160));
    return t;
  } catch (e) { console.log(`\n== ${label}\n   ERROR ${e.message}`); return ""; }
};
const rb = await show("robots.txt", "https://www.compraonline.alcampo.es/robots.txt", "text/plain");
console.log("   reglas que afectan a /search:", rb.split("\n").filter((l) => /search|^user-agent|disallow: \/$/i.test(l)).slice(0, 12).join(" | "));
await show("búsqueda 'leche'", "https://www.compraonline.alcampo.es/search?q=leche");
await show("búsqueda 'arroz'", "https://www.compraonline.alcampo.es/search?q=arroz");
await show("API v5 'arroz'", "https://www.compraonline.alcampo.es/api/v5/products/search?term=arroz", "application/json");
await show("API webproductpagews 'arroz'", "https://www.compraonline.alcampo.es/api/webproductpagews/v5/products/bop?q=arroz", "application/json");
JS
node "$D/d.mjs" 2>&1
rm -rf "$D"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
