#!/bin/bash
# Cloud Shell: crea en Stripe (modo real) los 3 planes anuales nuevos con su
# lookup_key, usando la conexión con Stripe que ya tiene el servidor.
# Si un precio con esa lookup_key ya existe, no lo duplica.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
D=$(mktemp -d)
cat > "$D/s.mjs" <<'JS'
const e = process.env;
const direct = [e.STRIPE_SECRET_KEY_LIVE, e.STRIPE_SECRET_KEY].find((k) => k && k.startsWith("sk_live_"));
let base, headers;
if (direct) { base = "https://api.stripe.com"; headers = { Authorization: `Bearer ${direct}` }; console.log("Conexión: clave directa de Stripe (modo real)"); }
else if (e.STRIPE_LIVE_API_KEY && e.LOVABLE_API_KEY) {
  base = "https://connector-gateway.lovable.dev/stripe";
  headers = { Authorization: `Bearer ${e.STRIPE_LIVE_API_KEY}`, "X-Connection-Api-Key": e.STRIPE_LIVE_API_KEY, "Lovable-API-Key": e.LOVABLE_API_KEY };
  console.log("Conexión: Stripe a través de Lovable (modo real)");
} else { console.log("❌ El servidor no tiene ninguna clave de Stripe en modo real. Pásale esta captura a Claude."); process.exit(0); }
const enc = (o, p = "") => Object.entries(o).flatMap(([k, v]) => {
  const key = p ? `${p}[${k}]` : k;
  return v && typeof v === "object" ? enc(v, key) : [`${encodeURIComponent(key)}=${encodeURIComponent(v)}`];
});
const call = async (m, path, body) => {
  const r = await fetch(base + path, { method: m, headers: { ...headers, "Content-Type": "application/x-www-form-urlencoded" }, body: body ? enc(body).join("&") : undefined });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(`${m} ${path} -> ${r.status} ${JSON.stringify(j.error || j).slice(0, 250)}`);
  return j;
};
const PLANES = [
  ["cestalista_max_yearly", "Ahorrador Max", "Todo CestaLista: ahorro, alertas y calorías con IA", 8999],
  ["cestalista_ahorrador_yearly", "Ahorrador", "Ahorro con alertas, historial, escáner y lista compartida", 7999],
  ["cestalista_minimo_yearly", "Ahorrador Mínimo", "Comparador sin límites y dónde sale más barata tu compra", 2999],
];
try {
  for (const [lk, name, desc, cents] of PLANES) {
    const ya = await call("GET", `/v1/prices?${enc({ "lookup_keys[]": lk, active: "true" }).join("&")}`);
    if (ya.data?.length) { const p = ya.data[0]; console.log(`• ${name}: ya existía (${(p.unit_amount / 100).toFixed(2)} € / ${p.recurring?.interval})`); continue; }
    const prod = await call("POST", "/v1/products", { name, description: desc, metadata: { plan: lk } });
    const price = await call("POST", "/v1/prices", { product: prod.id, currency: "eur", unit_amount: cents, lookup_key: lk, recurring: { interval: "year" }, nickname: `${name} anual` });
    console.log(`✅ ${name}: creado ${(price.unit_amount / 100).toFixed(2)} €/año · ${price.id} · livemode=${price.livemode}`);
  }
} catch (err) { console.log("❌ ERROR:", String(err.message || err)); }
JS
node --env-file=/srv/cestalista/.env "$D/s.mjs" 2>&1
rm -rf "$D"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
IN
