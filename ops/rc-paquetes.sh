#!/bin/bash
# Cloud Shell: añade a la oferta "default" de RevenueCat los 3 paquetes anuales
# nuevos (max_anual, ahorrador_anual, minimo_anual) y les conecta su producto de
# App Store. Pide la clave secreta (sk_...) sin mostrarla y no la guarda.
# Si un paquete ya existe, no lo duplica.
read -s -p "Pega la clave secreta de RevenueCat (sk_...) y pulsa Enter: " RCKEY </dev/tty; echo
[ -z "$RCKEY" ] && { echo "No has pegado ninguna clave."; exit 1; }
D=$(mktemp -d)
cat > "$D/rc.mjs" <<'JS'
const K = process.env.RCKEY, B = "https://api.revenuecat.com/v2";
const call = async (m, p, body) => {
  const r = await fetch(B + p, { method: m, headers: { Authorization: `Bearer ${K}`, "Content-Type": "application/json" }, body: body ? JSON.stringify(body) : undefined });
  const t = await r.text(); let j; try { j = JSON.parse(t); } catch { j = t; }
  if (!r.ok) throw new Error(`${m} ${p} -> ${r.status} ${t.slice(0, 300)}`);
  return j;
};
const all = async (p) => { let out = [], next = p; while (next) { const j = await call("GET", next); out = out.concat(j.items || []); next = j.next_page ? j.next_page.replace(/^\/v2/, "") : null; } return out; };
try {
  const projects = await all("/projects");
  const proj = projects.find((x) => /cesta/i.test(x.name)) || projects[0];
  if (!proj) throw new Error("La clave no ve ningún proyecto");
  console.log(`Proyecto: ${proj.name} (${proj.id})`);
  const P = `/projects/${proj.id}`;
  const offs = await all(`${P}/offerings?limit=50`);
  const off = offs.find((o) => o.lookup_key === "default");
  if (!off) throw new Error("No encuentro la oferta 'default'");
  const prods = await all(`${P}/products?limit=100`);
  const pkgs = await all(`${P}/offerings/${off.id}/packages?limit=50`);
  console.log(`Oferta default: ${pkgs.length} paquetes ahora (${pkgs.map((x) => x.lookup_key).join(", ")})`);
  const WANT = [
    ["max_anual", "Ahorrador Max Anual", "com.cestalista.app.max.yearly", 1],
    ["ahorrador_anual", "Ahorrador Anual", "com.cestalista.app.ahorrador.yearly", 2],
    ["minimo_anual", "Ahorrador Mínimo Anual", "com.cestalista.app.minimo.yearly", 3],
  ];
  for (const [key, name, sid, pos] of WANT) {
    const prod = prods.find((x) => x.store_identifier === sid);
    if (!prod) { console.log(`❌ ${key}: no existe el producto ${sid} en RevenueCat`); continue; }
    let pkg = pkgs.find((x) => x.lookup_key === key);
    if (pkg) console.log(`• ${key}: el paquete ya existía`);
    else { pkg = await call("POST", `${P}/offerings/${off.id}/packages`, { lookup_key: key, display_name: name, position: pos + 10 }); console.log(`• ${key}: paquete creado`); }
    try {
      await call("POST", `${P}/packages/${pkg.id}/actions/attach_products`, { products: [{ product_id: prod.id, eligibility_criteria: "all" }] });
      console.log(`  ✅ conectado a ${sid}`);
    } catch (e) { if (/already|409|exists/i.test(String(e))) console.log(`  ✅ ya estaba conectado a ${sid}`); else throw e; }
  }
  const fin = await all(`${P}/offerings/${off.id}/packages?limit=50&expand=items.product`);
  console.log(`\nAHORA la oferta default tiene: ${fin.map((x) => x.lookup_key).join(", ")}`);
} catch (e) { console.log("❌ ERROR:", String(e.message || e)); }
JS
RCKEY="$RCKEY" node "$D/rc.mjs"
rm -rf "$D"; unset RCKEY
echo ""; echo "✅ Listo. Captura y pásasela a Claude. Después borra la clave en RevenueCat > API keys."
