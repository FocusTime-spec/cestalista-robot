#!/bin/bash
# Cloud Shell: prueba el comparador de verdad en el servidor. Busca 15 productos
# de compra habitual en los 12 supermercados y resume qué funciona y qué no.
# Usa la caché normal (como un usuario); no fuerza búsquedas nuevas.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
D=$(mktemp -d)
cat > "$D/p.mjs" <<'JS'
const STORES = ["mercadona","dia","alcampo","consum","ahorramas","bm","masymas","hiperdino","carrefour","gadis","caprabo","froiz"];
const Q = [["leche entera","leche"],["huevos","huevo"],["aceite de oliva","aceite"],["pan de molde","pan"],["platano","platano"],["pechuga de pollo","pollo"],["arroz","arroz"],["yogur natural","yogur"],["cafe molido","cafe"],["agua mineral","agua"],["tomate frito","tomate"],["atun","atun"],["espaguetis","espagueti"],["detergente","detergente"],["papel higienico","higienico"]];
const H = { "x-cl-internal": process.env.CRON_SECRET || "", accept: "application/json" };
const norm = (s) => (s || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "");
const rows = [];
for (const st of STORES) {
  for (const [q, kw] of Q) {
    const t0 = Date.now(); let r = { st, q, ok: false, n: 0, ms: 0 };
    try {
      const ctl = AbortSignal.timeout(45000);
      const res = await fetch(`http://127.0.0.1:3000/api/public/${st}?q=${encodeURIComponent(q)}&limit=30`, { headers: H, signal: ctl });
      r.ms = Date.now() - t0; r.status = res.status;
      const j = await res.json().catch(() => ({}));
      const list = j.results || [];
      r.ok = res.ok; r.n = list.length; r.stale = !!j.stale; r.err = j.error || null;
      const top = list.slice(0, 3);
      r.rel = top.length ? top.filter((p) => norm(p.name).includes(kw)).length / top.length : null;
      r.badPrice = list.filter((p) => !(p.price > 0) || p.price > 300).length;
      r.noUnit = list.filter((p) => !(p.unitPrice > 0)).length;
      r.cheap = list.length ? Math.min(...list.filter((p) => p.price > 0 && norm(p.name).includes(kw)).map((p) => p.price)) : null;
    } catch (e) { r.ms = Date.now() - t0; r.err = String(e.name || e).slice(0, 30); }
    rows.push(r);
    await new Promise((z) => setTimeout(z, 150));
  }
}
const pad = (s, n) => String(s).padEnd(n).slice(0, n);
console.log("SÚPER        OK   CON RESULT.  RELEVANTE  PRECIO MAL  SIN €/kg  ANTIGUO  TIEMPO");
for (const st of STORES) {
  const r = rows.filter((x) => x.st === st);
  const ok = r.filter((x) => x.ok).length, withRes = r.filter((x) => x.n > 0).length;
  const rels = r.filter((x) => x.rel !== null).map((x) => x.rel);
  const rel = rels.length ? Math.round(100 * rels.reduce((a, b) => a + b, 0) / rels.length) : 0;
  const tot = r.reduce((a, x) => a + x.n, 0);
  const bad = r.reduce((a, x) => a + (x.badPrice || 0), 0), nou = r.reduce((a, x) => a + (x.noUnit || 0), 0);
  const stale = r.filter((x) => x.stale).length;
  const ms = Math.round(r.reduce((a, x) => a + x.ms, 0) / r.length / 100) / 10;
  console.log(`${pad(st,12)} ${pad(ok+"/15",4)} ${pad(withRes+"/15",12)} ${pad(rel+"%",10)} ${pad(bad,11)} ${pad(tot? Math.round(100*nou/tot)+"%":"-",9)} ${pad(stale,8)} ${ms}s`);
}
console.log("\nSIN RESULTADOS O CON ERROR:");
for (const x of rows.filter((x) => !x.ok || x.n === 0)) console.log(` - ${x.st}: "${x.q}" ${x.status ?? ""} ${x.err ?? "0 resultados"}`);
console.log("\nRESULTADOS POCO RELEVANTES (top 3 no contiene la palabra):");
for (const x of rows.filter((x) => x.rel !== null && x.rel < 0.67)) console.log(` - ${x.st}: "${x.q}" (${Math.round(x.rel*100)}%)`);
console.log("\nPRECIO MÁS BAJO DE CADA PRODUCTO (comprobación de cordura):");
for (const [q] of Q) { const r = rows.filter((x) => x.q === q && typeof x.cheap === "number" && isFinite(x.cheap)); console.log(` - ${pad(q,18)} ${r.map((x) => x.st.slice(0,4)+" "+x.cheap.toFixed(2)).join(" · ")}`); }
JS
node --env-file=/srv/cestalista/.env "$D/p.mjs" 2>&1
rm -rf "$D"
echo ""
echo "✅ Listo. Haz capturas de todo y pásaselas a Claude."
IN
