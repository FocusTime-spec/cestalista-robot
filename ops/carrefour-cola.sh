#!/bin/bash
# Cloud Shell · Solo MIRA: cómo va el robot de Carrefour (cola y pechuga de pollo).
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
E=/srv/cestalista/.env
g() { grep -E "^$1=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
BS=$(g ADMIN_BRIDGE_SECRET); U=$(g LOVABLE_BACKEND_URL)
[ -z "$U" ] && U=https://project--6bb7450b-5865-4df2-bbb5-6f4045dd928f.lovable.app
q() { curl -s -m 40 -X POST -H "Authorization: Bearer $BS" -H 'Content-Type: application/json' -d "{\"op\":\"crawl-db\",\"payload\":{\"table\":\"$1\",\"chain\":$2}}" "$U/api/public/admin/rpc"; }
echo "== Fichas de Carrefour en la cola, por estado"
for st in pending done error; do
  printf "   %-8s " "$st:"; q retailer_crawl_queue "[[\"select\",[\"id\",{\"count\":\"exact\",\"head\":true}]],[\"eq\",[\"supermarket\",\"Carrefour\"]],[\"eq\",[\"kind\",\"product\"]],[\"eq\",[\"status\",\"$st\"]]]" | grep -o '"count":[0-9null]*'
done
printf "   en catálogo: "; q retailer_catalog "[[\"select\",[\"id\",{\"count\":\"exact\",\"head\":true}]],[\"eq\",[\"supermarket\",\"Carrefour\"]]]" | grep -o '"count":[0-9null]*'
echo "== Mapas del sitio de Carrefour"
q retailer_crawl_queue '[["select",["url,status,processed_at,last_error"]],["eq",["supermarket","Carrefour"]],["eq",["kind","sitemap"]],["order",["processed_at",{"ascending":false}]],["limit",[12]]]' | tr '{' '\n' | grep -o '"url":"[^"]*"\|"status":"[^"]*"\|"processed_at":"[^"]\{16\}' | paste - - - | cut -c1-170 | sed 's/^/   /'
echo "== Últimas 6 fichas de Carrefour con error"
q retailer_crawl_queue '[["select",["url,last_error"]],["eq",["supermarket","Carrefour"]],["eq",["kind","product"]],["eq",["status","error"]],["order",["processed_at",{"ascending":false}]],["limit",[6]]]' | tr '{' '\n' | grep -o '"url":"[^"]*"\|"last_error":"[^"]\{0,90\}' | paste - - | cut -c1-220 | sed 's/^/   /'
echo ""; echo "✅ Listo (no se ha cambiado nada). Captura y pásasela a Claude."
IN
