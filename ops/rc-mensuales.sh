#!/bin/bash
# Cloud Shell: da de alta en RevenueCat los 3 planes MENSUALES de App Store,
# les pone los mismos permisos (entitlements) que su plan anual y los añade a la
# oferta "default" como max_mensual, ahorrador_mensual y minimo_mensual.
# Pide la clave secreta (sk_...) sin mostrarla y no la guarda. Se puede repetir.
read -s -p "Pega la clave secreta de RevenueCat (sk_...) y pulsa Enter: " RCKEY </dev/tty; echo
[ -z "$RCKEY" ] && { echo "No has pegado ninguna clave."; exit 1; }
D=$(mktemp -d)
cat > "$D/rc.mjs" <<'JS'
const K = process.env.RCKEY, B = "https://api.revenuecat.com/v2";
const call = async (m, p, body) => {
  const r = await fetch(B + p, { method: m, headers: { Authorization: `Bearer ${K}`, "Content-Type": "application/json" }, body: body ? JSON.stringify(body) : undefined });
  const t = await r.text(); let j; try { j = JSON.parse(t); } catch { j = t; }
  if (!r.ok) throw new Error(`${m} ${p} -> ${r.status} ${t.slice(0, 250)}`);
  return j;
};
const all = async (p) => { let out = [], next = p; while (next) { const j = await call("GET", next); out = out.concat(j.items || []); next = j.next_page ? j.next_page.replace(/^\/v2/, "") : null; } return out; };
const ok = (e) => /already|409|exists|duplicate/i.test(String(e));
try {
  const projects = await all("/projects");
  const proj = projects.find((x) => /cesta/i.test(x.name)) || projects[0];
  const P = `/projects/${proj.id}`;
  console.log(`Proyecto: ${proj.name}`);
  let prods = await all(`${P}/products?limit=100`);
  const ents = await all(`${P}/entitlements?limit=50`);
  const entProds = {};
  for (const e of ents) entProds[e.id] = (await all(`${P}/entitlements/${e.id}/products?limit=100`)).map((x) => x.id);
  const off = (await all(`${P}/offerings?limit=50`)).find((o) => o.lookup_key === "default");
  if (!off) throw new Error("No encuentro la oferta 'default'");
  const pkgs = await all(`${P}/offerings/${off.id}/packages?limit=50`);
  const WANT = [
    ["max", "Ahorrador Max mes 2026", 4],
    ["ahorrador", "Ahorrador mes 2026", 5],
    ["minimo", "Ahorrador Mínimo mes 2026", 6],
  ];
  for (const [tier, name, pos] of WANT) {
    const ysid = `com.cestalista.app.${tier}.yearly`, msid = `com.cestalista.app.${tier}.monthly`;
    const y = prods.find((x) => x.store_identifier === ysid);
    if (!y) { console.log(`❌ ${tier}: no encuentro ${ysid} en RevenueCat`); continue; }
    let m = prods.find((x) => x.store_identifier === msid);
    if (m) console.log(`• ${msid}: ya estaba en RevenueCat`);
    else {
      m = await call("POST", `${P}/products`, { store_identifier: msid, app_id: y.app_id, type: "subscription", display_name: name });
      prods.push(m); console.log(`• ${msid}: dado de alta`);
    }
    for (const e of ents) {
      if (!entProds[e.id].includes(y.id) || entProds[e.id].includes(m.id)) continue;
      try { await call("POST", `${P}/entitlements/${e.id}/actions/attach_products`, { product_ids: [m.id] }); console.log(`  ✅ permiso "${e.lookup_key}"`); }
      catch (err) { if (ok(err)) console.log(`  ✅ permiso "${e.lookup_key}" (ya estaba)`); else throw err; }
    }
    const key = `${tier}_mensual`;
    let pkg = pkgs.find((x) => x.lookup_key === key);
    if (!pkg) { pkg = await call("POST", `${P}/offerings/${off.id}/packages`, { lookup_key: key, display_name: name, position: pos + 10 }); console.log(`  • paquete ${key} creado`); }
    try { await call("POST", `${P}/packages/${pkg.id}/actions/attach_products`, { products: [{ product_id: m.id, eligibility_criteria: "all" }] }); console.log(`  ✅ paquete ${key} conectado`); }
    catch (err) { if (ok(err)) console.log(`  ✅ paquete ${key} (ya estaba conectado)`); else throw err; }
  }
  const fin = await all(`${P}/offerings/${off.id}/packages?limit=50`);
  console.log(`\nAHORA la oferta default tiene: ${fin.map((x) => x.lookup_key).join(", ")}`);
} catch (e) { console.log("❌ ERROR:", String(e.message || e)); }
JS
RCKEY="$RCKEY" node "$D/rc.mjs"
rm -rf "$D"; unset RCKEY
echo ""; echo "✅ Listo. Captura y pásasela a Claude. Después borra la clave en RevenueCat > API keys."
