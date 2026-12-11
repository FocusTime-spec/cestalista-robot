#!/bin/bash
# Cloud Shell: busca en el historial de precios de CestaLista productos REALES
# cuyo precio ha cambiado en el MISMO súper (para el Archivo 01). Solo lee.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
cd /srv/cestalista/app
D=$(mktemp -d)
cat > "$D/a.mjs" <<'JS'
const u = process.env.SUPABASE_URL;
const keys = [...new Set([process.env.SUPABASE_SERVICE_ROLE_KEY, process.env.VITE_SUPABASE_PUBLISHABLE_KEY, process.env.SUPABASE_PUBLISHABLE_KEY, process.env.SUPABASE_ANON_KEY, ...(process.argv[2] || "").split(/\s+/)].filter(Boolean))];
let H = null;
for (const k of keys) for (const h of [{ apikey: k, Authorization: `Bearer ${k}` }, { apikey: k }]) {
  if (H) break;
  const t = await fetch(`${u}/rest/v1/product_price_history?select=day&limit=1`, { headers: h }).catch(() => null);
  if (t && t.ok && (await t.json()).length) H = h;
}
if (!H) { console.log("❌ Ninguna clave puede leer el historial de precios. Manda captura a Claude."); process.exit(1); }
const since = new Date(Date.now() - 90 * 864e5).toISOString().slice(0, 10);
const rows = [];
for (let off = 0; off < 300000; off += 1000) {
  const r = await fetch(`${u}/rest/v1/product_price_history?select=product_key,supermarket,day,price,product_name&day=gte.${since}&order=day&offset=${off}&limit=1000`, { headers: H });
  if (!r.ok) { console.log("❌ Error leyendo:", r.status, (await r.text()).slice(0, 120)); process.exit(1); }
  const j = await r.json(); rows.push(...j); if (j.length < 1000) break;
}
const g = {};
for (const r of rows) { const k = r.supermarket + "|" + r.product_key; (g[k] ||= []).push(r); }
const out = [];
for (const [k, arr] of Object.entries(g)) {
  arr.sort((a, b) => a.day.localeCompare(b.day));
  const first = arr[0], last = arr.at(-1);
  const p0 = +first.price, p1 = +last.price;
  if (!(p0 > 0) || p0 === p1) continue;
  const lo = Math.min(...arr.map((x) => +x.price)), hi = Math.max(...arr.map((x) => +x.price));
  out.push({ s: first.supermarket, n: (last.product_name || first.product_name || first.product_key).slice(0, 52), d0: first.day, d1: last.day, p0, p1, ch: (p1 - p0) / p0, lo, hi, cambios: new Set(arr.map((x) => +x.price)).size });
}
console.log(`HISTORIAL (90 días): ${rows.length} registros · ${Object.keys(g).length} productos · ${out.length} cambiaron de precio`);
const show = (t, list) => { console.log("\n== " + t + " =="); for (const x of list) console.log(`${x.s} | ${x.n} | ${x.d0} ${x.p0.toFixed(2)} → ${x.d1} ${x.p1.toFixed(2)} (${x.ch > 0 ? "+" : ""}${Math.round(x.ch * 100)}%) | ${x.cambios} precios distintos`); };
show("MÁS SUBIDAS (mismo súper, mismo producto)", out.filter((x) => x.ch > 0.03 && x.ch < 1.5 && x.p0 >= 0.5).sort((a, b) => b.ch - a.ch).slice(0, 25));
show("BAJAN Y VUELVEN A SUBIR / MUY CAMBIANTES", out.filter((x) => x.cambios >= 3).sort((a, b) => b.cambios - a.cambios || (b.hi - b.lo) / b.lo - (a.hi - a.lo) / a.lo).slice(0, 15));
show("BAJADAS", out.filter((x) => x.ch < -0.03).sort((a, b) => a.ch - b.ch).slice(0, 10));
JS
KEYS="$(grep -ohE 'sb_publishable_[A-Za-z0-9_-]{20,}' /srv/cestalista/current/public/assets/*.js 2>/dev/null | sort -u | tr '\n' ' ')"
node --env-file=/srv/cestalista/.env "$D/a.mjs" "$KEYS" 2>&1
rm -rf "$D"
echo ""
echo "✅ Listo. Haz captura de todo (o copia el texto) y pásaselo a Claude."
IN
