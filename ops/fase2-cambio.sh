#!/bin/bash
# Cloud Shell · FASE 2 · EL CAMBIO: cestalista.com pasa a usar la base de
# datos propia del servidor (adiós Lovable para cuentas, listas, pagos y robots).
#  1) Copia otra vez desde Lovable lo que haya cambiado (lista de espera, catálogo).
#  2) Guarda una copia de las claves actuales (para volver atrás con fase2-volver.sh).
#  3) Cambia las claves a la base propia, reconstruye la web y comprueba.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
set -e
E=/srv/cestalista/.env; S=/srv/supabase
getk() { sudo grep -E "^$1=" "$2" | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
setv() { if grep -qE "^$1=" $E; then sed -i "s|^$1=.*|$1=$2|" $E; else echo "$1=$2" >> $E; fi; }
if grep -qE '^OWN_DB=1' $E; then echo "La web YA usa la base propia. No hago nada."; exit 0; fi
echo "[1/4] Copiando lo nuevo desde Lovable..."
export BRIDGE_SECRET=$(getk ADMIN_BRIDGE_SECRET $E) BRIDGE_URL=$(getk LOVABLE_BACKEND_URL $E) DST_KEY=$(getk SERVICE_ROLE_KEY $S/.env)
D=$(mktemp -d)
cat > "$D/c.mjs" <<'JS'
const BR = (process.env.BRIDGE_URL || "https://project--6bb7450b-5865-4df2-bbb5-6f4045dd928f.lovable.app").replace(/\/$/, "") + "/api/public/admin/rpc";
const DST = "http://127.0.0.1:8000/rest/v1", K = process.env.DST_KEY;
const dh = { apikey: K, Authorization: `Bearer ${K}`, "Content-Type": "application/json", Prefer: "resolution=merge-duplicates,return=minimal" };
const T = [["waitlist_subscribers","email"],["suppressed_emails","email"],["email_unsubscribe_tokens","email"],["retailer_catalog","supermarket,source_url"],["retailer_crawl_queue","supermarket,url"]];
for (const [t, c] of T) {
  let from = 0, n = 0, fail = "";
  for (;;) {
    const r = await fetch(BR, { method: "POST", headers: { "Content-Type": "application/json", Authorization: `Bearer ${process.env.BRIDGE_SECRET}` }, body: JSON.stringify({ op: "table-export", payload: { table: t, from, size: 1000 } }) });
    const j = await r.json().catch(() => ({}));
    if (!r.ok || j.ok === false) { fail = j.error || `HTTP ${r.status}`; break; }
    const rows = j.data.rows; if (!rows.length) break;
    const w = await fetch(`${DST}/${t}?on_conflict=${c}`, { method: "POST", headers: dh, body: JSON.stringify(rows) });
    if (!w.ok) { fail = `guardar HTTP ${w.status}`; break; }
    n += rows.length; from += 1000; if (rows.length < 1000) break;
  }
  console.log(`   ${t.padEnd(26)} ${String(n).padStart(7)} filas ${fail ? "ERROR " + fail : "OK"}`);
  if (fail && t === "waitlist_subscribers") process.exit(2);
}
JS
node "$D/c.mjs"; rm -rf "$D"
echo "[2/4] Copia de seguridad de las claves actuales..."
cp $E /srv/cestalista/.env.antes-fase2; chmod 600 /srv/cestalista/.env.antes-fase2
echo "[3/4] Pasando a la base propia y reconstruyendo (tarda unos minutos)..."
ANON=$(getk ANON_KEY $S/.env); SRV=$(getk SERVICE_ROLE_KEY $S/.env)
setv VITE_SUPABASE_URL https://cestalista.com/db
setv VITE_SUPABASE_PUBLISHABLE_KEY "$ANON"
setv VITE_OWN_BACKEND 1
setv SUPABASE_URL http://127.0.0.1:8000
setv SUPABASE_PUBLISHABLE_KEY "$ANON"
setv SUPABASE_SERVICE_ROLE_KEY "$SRV"
setv ADMIN_BRIDGE_LOCAL 1
setv OWN_DB 1
sudo sed -i "s|^SITE_URL=.*|SITE_URL=https://cestalista.com|" $S/.env
(cd $S && sudo docker compose up -d auth >/dev/null 2>&1)
if ! bash /srv/cestalista/servidor-app.sh >/tmp/cambio.log 2>&1; then
  tail -5 /tmp/cambio.log; echo "   ERROR al construir: vuelvo a las claves de antes."
  cp /srv/cestalista/.env.antes-fase2 $E; bash /srv/cestalista/servidor-app.sh >/dev/null 2>&1; exit 1
fi
sudo systemctl restart cestalista; sleep 10
echo "[4/4] Comprobando..."
for p in /proximamente /guias /api/public/recipes; do printf "   %-24s %s\n" "$p" "$(curl -s -o /dev/null -w '%{http_code}' https://cestalista.com$p)"; done
printf "   %-24s %s\n" "/ (visitante)" "$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' -H 'Accept: text/html' https://cestalista.com/)"
curl -s https://cestalista.com/ -H 'Accept: text/html' -b "cl_access=1" | grep -q "cestalista.com/db" && echo "   La web ya habla con la base propia ✅" || echo "   (no he podido confirmar la base en la página; lo miramos en el móvil)"
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude. Si algo va mal: fase2-volver.sh lo deja como antes."
