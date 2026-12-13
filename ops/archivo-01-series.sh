#!/bin/bash
# Cloud Shell: precio día a día de los productos candidatos al Archivo 01. Solo lee.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
cd /srv/cestalista/app
D=$(mktemp -d)
cat > "$D/s.mjs" <<'JS'
const u = process.env.SUPABASE_URL;
const keys = [...new Set([process.env.SUPABASE_SERVICE_ROLE_KEY, process.env.VITE_SUPABASE_PUBLISHABLE_KEY, process.env.SUPABASE_PUBLISHABLE_KEY, process.env.SUPABASE_ANON_KEY, ...(process.argv[2] || "").split(/\s+/)].filter(Boolean))];
let H = null;
for (const k of keys) for (const h of [{ apikey: k, Authorization: `Bearer ${k}` }, { apikey: k }]) {
  if (H) break;
  const t = await fetch(`${u}/rest/v1/product_price_history?select=day&limit=1`, { headers: h }).catch(() => null);
  if (t && t.ok && (await t.json()).length) H = h;
}
if (!H) { console.log("❌ sin acceso"); process.exit(1); }
const want = [["Mercadona", "manzana golden"], ["Mercadona", "platano de canarias"], ["HiperDino", "pascual leche semidesnatada sin lactosa"], ["HiperDino", "bezoya agua"], ["BM", "agua mineral natural botella 1,5"], ["Consum", "leche sin lactosa semidesnatada"]];
for (const [st, name] of want) {
  const pat = "*" + name.split(" ").join("*") + "*";
  const r = await fetch(`${u}/rest/v1/product_price_history?select=day,price,product_name,size_value,size_unit&supermarket=eq.${st}&product_name=ilike.${encodeURIComponent(pat)}&order=day&limit=200`, { headers: H });
  const rows = await r.json();
  console.log(`\n== ${st} · ${rows[0]?.product_name ?? name} (${rows.length} días)`);
  let last = null;
  for (const x of rows) { if (x.price !== last) console.log(`   ${x.day}  ${Number(x.price).toFixed(2)} €  ${x.size_value ?? ""}${x.size_unit ?? ""}`); last = x.price; }
}
JS
KEYS="$(grep -ohE 'sb_publishable_[A-Za-z0-9_-]{20,}' /srv/cestalista/current/public/assets/*.js 2>/dev/null | sort -u | tr '\n' ' ')"
node --env-file=/srv/cestalista/.env "$D/s.mjs" "$KEYS" 2>&1
rm -rf "$D"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
