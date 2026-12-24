#!/bin/bash
# Cloud Shell · 24/12/2026 · Revisión final antes de darse de baja de Lovable.
# Prueba desde fuera (como un visitante) y desde dentro del servidor que todo
# responde sin Lovable. Solo mira, no cambia nada, no enseña claves.
IP=$(cat ~/.cestalista-ip)
B="Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile Safari/604.1"
ok() { echo "   ✅ $1"; }; bad() { echo "   ❌ $1"; }
code() { curl -s -o /dev/null -m 30 -A "$B" -w '%{http_code}' "$@"; }
echo " DESDE FUERA (como un visitante)"
[ "$(code https://cestalista.com/proximamente)" = 200 ] && ok "Lista de espera carga" || bad "Lista de espera no carga"
[ "$(code https://cestalista.com/guias)" = 200 ] && ok "Guías cargan" || bad "Guías no cargan"
[ "$(code https://cestalista.com/politica-de-privacidad)" = 200 ] && ok "Páginas legales cargan" || bad "Legales no cargan"
r=$(curl -s -o /dev/null -m 30 -A "$B" -w '%{http_code} %{redirect_url}' https://cestalista.com/comparador); [[ "$r" == 30*proximamente* ]] && ok "Prelanzamiento activo (la app redirige a la lista de espera)" || bad "Prelanzamiento: $r"
[ "$(code https://cestalista.com/oficina)" = 200 ] && ok "Oficina carga" || bad "Oficina no carga"
[ "$(code https://www.cestalista.com/proximamente)" = 200 ] && ok "www.cestalista.com (la que abren las apps) responde" || bad "www no responde"
s=$(curl -s -m 20 https://cestalista.com/db/auth/v1/settings -H "apikey: x" 2>/dev/null); echo "$s" | grep -q '"google":true' && ok "Entrar con Google activado" || bad "Google no aparece activado"
echo "$s" | grep -q '"apple":true' && ok "Entrar con Apple activado" || bad "Apple no aparece activado"
[ "$(code -X POST https://cestalista.com/api/public/payments/webhook?env=live -d '{}')" = 400 ] && ok "Pagos web: rechaza avisos sin firma" || bad "Pagos web: respuesta rara"
[ "$(code -X POST https://cestalista.com/api/public/payments/revenuecat-webhook -d '{}')" = 401 ] && ok "Pagos iPhone: rechaza avisos sin clave" || bad "Pagos iPhone: respuesta rara"
[ "$(code -X POST https://cestalista.com/api/public/hooks/convert-trials)" = 401 ] && ok "Tareas protegidas (nadie de fuera las puede lanzar)" || bad "Tareas sin proteger"
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
ok() { echo "   ✅ $1"; }; bad() { echo "   ❌ $1"; }
echo " DENTRO DEL SERVIDOR"
systemctl is-active --quiet cestalista && ok "La web está encendida" || bad "La web está apagada"
systemctl is-active --quiet caddy && ok "Caddy (https) encendido" || bad "Caddy apagado"
n=$(sudo docker ps --format '{{.Names}}' 2>/dev/null | grep -c supabase); [ "$n" -ge 5 ] && ok "Base de datos propia encendida ($n piezas)" || bad "Base de datos: solo $n piezas"
for t in cestalista-tareas cestalista-historial; do systemctl is-active --quiet $t.timer && ok "Temporizador $t activo" || bad "Temporizador $t parado"; done
systemctl list-timers --all --no-pager | grep -q cestalista-robot && ok "Robot de supermercados programado" || bad "Robot de supermercados sin programar"
c=0; for q in leche pan huevos; do n=$(curl -s -m 60 "http://127.0.0.1:3000/api/public/mercadona?q=$q" | python3 -c 'import sys,json;d=json.load(sys.stdin);print(len(d.get("results",d if isinstance(d,list) else [])))' 2>/dev/null || echo 0); [ "${n:-0}" -gt 0 ] && c=$((c+1)); done
[ $c -ge 2 ] && ok "El buscador de precios devuelve productos ($c/3 búsquedas)" || bad "El buscador no devuelve productos ($c/3)"
n=$(curl -s -m 60 http://127.0.0.1:3000/api/public/recipes | python3 -c 'import sys,json;d=json.load(sys.stdin);print(len(d.get("recipes",d if isinstance(d,list) else [])))' 2>/dev/null || echo 0); [ "${n:-0}" -gt 0 ] && ok "Recetas: $n" || bad "Recetas no cargan"
h=$(sudo python3 -c 'import sqlite3;print(sqlite3.connect("/srv/cestalista/datos/precios.db").execute("select count(*),max(day) from price_history").fetchone())' 2>/dev/null); ok "Historial de precios: $h"
sudo tail -n 1 /var/log/cestalista-tareas.log 2>/dev/null | grep -q "→ 200" && ok "Última tarea automática: $(sudo tail -n1 /var/log/cestalista-tareas.log | cut -c1-60)" || bad "Última tarea automática no respondió bien"
grep -q '^SMTP_HOST=smtp.email.eu-madrid-1' /srv/supabase/docker/.env 2>/dev/null || sudo grep -rq 'smtp.email.eu-madrid-1' /srv/supabase 2>/dev/null && ok "Correos propios (Oracle) configurados" || bad "No encuentro la configuración de correos"
d=$(df -h / | awk 'NR==2{print $4}'); ok "Espacio libre en el disco: $d"
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
