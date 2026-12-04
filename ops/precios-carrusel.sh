#!/bin/bash
# Cloud Shell: saca de la base de datos de CestaLista precios REALES para los
# carruseles (estilo Black Friday). Solo lee, no cambia nada.
# Imprime un resumen corto: haz captura (o copia el texto) y pásaselo a Claude.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
cd /srv/cestalista/app
cat > /tmp/precios.mjs <<'JS'
const u = process.env.SUPABASE_URL;
const keys = [...new Set([process.env.SUPABASE_SERVICE_ROLE_KEY, process.env.VITE_SUPABASE_PUBLISHABLE_KEY, process.env.SUPABASE_PUBLISHABLE_KEY, process.env.SUPABASE_ANON_KEY, ...(process.env.EXTRA_KEYS || "").split(/\s+/)].filter(Boolean))];
let H = null;
for (const k of keys) {
  for (const h of [{ apikey: k, Authorization: `Bearer ${k}` }, { apikey: k }]) {
    const t = await fetch(`${u}/rest/v1/retailer_catalog?select=id&limit=1`, { headers: h }).catch(() => null);
    if (t && t.ok) { H = h; break; }
  }
  if (H) break;
}
if (!H) { console.log("❌ Ninguna clave puede leer el catálogo. Manda captura a Claude."); process.exit(1); }
const rows = [];
for (let off = 0; ; off += 1000) {
  const r = await fetch(`${u}/rest/v1/retailer_catalog?select=name,price,supermarket,updated_at&order=id&offset=${off}&limit=1000`, { headers: H });
  if (!r.ok) { console.log("❌ No se pudo leer el catálogo:", r.status, (await r.text()).slice(0, 120)); process.exit(1); }
  const j = await r.json(); rows.push(...j); if (j.length < 1000) break;
}
const norm = (s) => s.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/(\d),(\d)/g, "$1.$2").replace(/\s+/g, " ");
const by = {}; for (const r of rows) by[r.supermarket] = (by[r.supermarket] || 0) + 1;
const fresh = rows.filter((r) => Date.now() - new Date(r.updated_at).getTime() < 21 * 864e5 && r.price > 0);
console.log("CATALOGO", rows.length, "productos |", Object.entries(by).map(([s, n]) => `${s}:${n}`).join(" "), "| frescos(<21d):", fresh.length);
const items = [
  ["Aceite oliva virgen extra 1L", /aceite de oliva virgen extra/, /(^|[^0-9.])1 ?(l|litro)\b/, /spray|garrafa|pack|x ?[2-9]\b|[2-9] ?x|0\.75|750/],
  ["Aceite de girasol 1L", /aceite (refinado )?de girasol/, /(^|[^0-9.])1 ?(l|litro)\b/, /pack|x ?[2-9]\b|[2-9] ?x|5 ?l/],
  ["Leche entera 1L", /leche entera/, /(^|[^0-9.])1 ?(l|litro)\b/, /pack|x ?[2-9]\b|[2-9] ?x|lactosa|polvo|cabra|evaporada|condensada|chocolate|cacao/],
  ["Huevos docena", /huevo/, /\b12\b|docena/, /chocolate|kinder|codorniz|pasta|liquid/],
  ["Arroz redondo 1kg", /arroz redondo/, /1 ?kg/, /pack|x ?[2-9]|vasito|cocido/],
  ["Espaguetis 500g", /espagueti|spaghetti/, /500 ?g/, /pack|x ?[2-9]|integral|sin gluten/],
  ["Macarrones 500g", /macarron/, /500 ?g/, /pack|x ?[2-9]|integral|sin gluten|queso|plato/],
  ["Atun claro pack 3", /atun claro/, /3 ?x|x ?3|pack 3|3 latas/, /tomate|escabeche|aceituna/],
  ["Cafe molido 250g", /cafe molido/, /250 ?g/, /capsula|pack|x ?[2-9]/],
  ["Coca-Cola 2L", /coca[- ]?cola/, /(^|[^0-9.])2 ?(l|litros)\b/, /pack|x ?[2-9]\b|zero|light|sin cafeina/],
  ["Papel higienico 12 rollos", /papel higienico/, /\b12 ?(rollos|uds|u)\b|12 rollos/, /humedo/],
  ["Yogur natural pack 4", /yogur natural/, /4 ?x|x ?4|pack 4|4 (uds|unidades)/, /griego|azucarado|desnatado|bifidus|sabor/],
  ["Platano de Canarias", /platano de canarias/, /./, /chips|zumo|batido/],
  ["Nutella 400g", /nutella/, /400 ?g/, /pack|x ?[2-9]|biscuits|b-ready/],
  ["Cola Cao 760g", /cola ?cao/, /760 ?g/, /pack|x ?[2-9]|turbo|0%|cero|capsula|barritas/],
  ["Tomate frito 400g", /tomate frito/, /400 ?g/, /pack|x ?[2-9]/],
];
console.log("");
console.log("== EL MAS BARATO DE CADA SUPER (mismo producto basico) ==");
for (const [label, inc, size, exc] of items) {
  const best = {};
  for (const r of fresh) {
    const n = norm(r.name);
    if (!inc.test(n) || !size.test(n) || exc.test(n)) continue;
    if (!best[r.supermarket] || r.price < best[r.supermarket].price) best[r.supermarket] = r;
  }
  const e = Object.values(best).sort((a, b) => a.price - b.price);
  if (e.length < 2) continue;
  const lo = e[0].price, hi = e.at(-1).price;
  console.log(`# ${label} | dif ${Math.round((hi - lo) / lo * 100)}%`);
  for (const r of e) console.log(`  ${r.supermarket}: ${r.price.toFixed(2)} | ${r.name.slice(0, 48)}`);
}
// Mismo producto de marca (mismo nombre) en varios supers
const key = (s) => norm(s).replace(/\b(mercadona|hacendado|carrefour|dia|lidl|alcampo|auchan|eroski|bm)\b/g, "").replace(/[^a-z0-9.]+/g, " ").trim();
const g = {};
for (const r of fresh) { const kk = key(r.name); if (kk.length < 12) continue; (g[kk] ||= {}); if (!g[kk][r.supermarket] || r.price < g[kk][r.supermarket].price) g[kk][r.supermarket] = r; }
const same = Object.entries(g).map(([kk, m]) => { const e = Object.values(m).sort((a, b) => a.price - b.price); return { kk, e, d: e.length > 1 ? (e.at(-1).price - e[0].price) / e[0].price : 0 }; })
  .filter((x) => x.e.length > 1 && x.d > 0.08 && x.d < 1.5).sort((a, b) => b.d - a.d).slice(0, 15);
console.log("");
console.log("== MISMO PRODUCTO EXACTO, DISTINTO PRECIO ==");
for (const x of same) console.log(`# ${x.e[0].name.slice(0, 50)} | dif ${Math.round(x.d * 100)}% | ` + x.e.map((r) => `${r.supermarket} ${r.price.toFixed(2)}`).join(" · "));
JS
export EXTRA_KEYS="$(grep -ohE 'sb_publishable_[A-Za-z0-9_-]{20,}' /srv/cestalista/current/public/assets/*.js 2>/dev/null | sort -u | tr '\n' ' ')"
node --env-file=/srv/cestalista/.env /tmp/precios.mjs 2>&1 | tee /tmp/precios.txt
echo ""
echo "✅ Listo. Haz captura de todo (o copia el texto) y pásaselo a Claude."
IN
