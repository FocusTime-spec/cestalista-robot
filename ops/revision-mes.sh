#!/bin/bash
# Cloud Shell: revisión de principio de mes. Créditos de ScraperAPI (¿se han
# renovado?), cómo va el robot de Dia y los demás robots. No muestra claves.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
D=/srv/cestalista
K=$(grep '^SCRAPERAPI_KEY=' $D/.env | cut -d= -f2- | tr -d '"'"'"' \r')
echo "=== 1) ScraperAPI ==="
if [ -z "$K" ]; then echo "No hay clave de ScraperAPI"; else
  J=$(curl -s -m 20 "https://api.scraperapi.com/account?api_key=$K")
  python3 - "$J" <<'PY'
import json,sys
try: d=json.loads(sys.argv[1])
except Exception: print("Respuesta rara:", sys.argv[1][:200]); sys.exit()
u=d.get("requestCount"); l=d.get("requestLimit")
print(f"Gastados: {u} de {l}" + (f"  ({u*100//l} %)" if u is not None and l else ""))
print("Renovación:", d.get("subscriptionDate"))
PY
fi
F=$(grep '^SCRAPERAPI_COUNTER_FILE=' $D/.env | cut -d= -f2-)
[ -n "$F" ] && [ -f "$F" ] && echo "Contador de hoy del servidor: $(cat "$F")"
echo ""
echo "=== 2) Versión de la app ==="
git -C $D/app log -1 --format='%h %s %cr' | cut -c1-90
echo ""
echo "=== 3) Robots: qué supermercados lanza ==="
grep -E '^for s in' $D/robot.sh
echo ""
echo "=== 4) Robot de Dia: últimas 8 pasadas ==="
grep ' dia ' $D/robot.log | tail -8 | cut -c1-200
echo ""
echo "=== 5) Otros robots: última pasada de cada uno ==="
for s in gadis caprabo carrefour; do grep " $s " $D/robot.log | tail -1 | cut -c1-200; done
echo ""
echo "=== 6) Errores en las últimas 24 h ==="
sudo journalctl -u cestalista --since "24 hours ago" --no-pager 2>/dev/null | grep -iE "scraperapi|credits|429|error" | tail -6 | cut -c1-200
echo "--- fin ---"
IN
