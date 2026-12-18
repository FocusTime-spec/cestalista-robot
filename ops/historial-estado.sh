#!/bin/bash
# Cloud Shell · Solo MIRA (no cambia nada): ¿se está guardando el historial de
# precios nuevo en el servidor (archivo /srv/cestalista/datos/precios.db)?
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
F=/srv/cestalista/datos/precios.db
echo "[1/3] Versión de Node del servidor: $(node -v 2>/dev/null || echo 'no encontrada')"
UNIT_NODE=$(systemctl cat cestalista 2>/dev/null | grep -m1 ExecStart | sed 's/ExecStart=//')
echo "      Arranque de la app: $UNIT_NODE"
echo "[2/3] Archivo del historial:"
if [ -f "$F" ]; then ls -la /srv/cestalista/datos/ | sed 's/^/      /'; else echo "      NO EXISTE ($F)"; fi
echo "[3/3] Precios guardados por día (últimos 15 días):"
if [ -f "$F" ]; then
  cat > /tmp/h.mjs <<'JS'
const { DatabaseSync } = await import("node:sqlite");
const db = new DatabaseSync(process.argv[2], { readOnly: true });
const t = db.prepare("select count(*) n, count(distinct product_key) p, min(day) a, max(day) b from price_history").get();
console.log(`      Total: ${t.n} precios · ${t.p} productos · desde ${t.a} hasta ${t.b}`);
for (const r of db.prepare("select day, count(*) n, count(distinct supermarket) s from price_history group by day order by day desc limit 15").all())
  console.log(`      ${r.day}  ${String(r.n).padStart(6)} precios  (${r.s} súpers)`);
JS
  node /tmp/h.mjs "$F" 2>/dev/null || node --experimental-sqlite /tmp/h.mjs "$F" 2>&1 | grep -v Warning | sed 's/^/      /'
  rm -f /tmp/h.mjs
fi
echo ""
echo "Errores de la app en las últimas 24 h que mencionen sqlite/historial:"
sudo journalctl -u cestalista --since "24 hours ago" --no-pager 2>/dev/null | grep -iE "sqlite|precios.db|history" | tail -5 | cut -c1-200 | sed 's/^/      /'
echo ""; echo "✅ Listo (no se ha cambiado nada). Captura y pásasela a Claude."
IN
