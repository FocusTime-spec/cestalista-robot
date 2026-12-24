#!/bin/bash
# Cloud Shell · Comprueba que la última copia de seguridad se puede leer. Solo mira.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -s' <<'IN'
F=$(ls -1t /srv/copias/cestalista-*.tar.gz | head -1); echo "   Última copia: $(basename $F) ($(du -h $F | cut -f1))"
X=$(mktemp -d); tar -xzf $F -C $X ./basedatos.dump ./precios.db 2>/dev/null
L=$(docker exec -i supabase-db pg_restore -l < $X/basedatos.dump 2>/dev/null)
n=$(echo "$L" | grep -c "TABLE DATA"); u=$(echo "$L" | grep -c "TABLE DATA auth users")
s=$(echo "$L" | grep -c "TABLE DATA public subscriptions")
p=$(python3 -c "import sqlite3;print(sqlite3.connect('$X/precios.db').execute('select count(*) from price_history').fetchone()[0])" 2>/dev/null || echo 0)
rm -rf $X
[ "$n" -gt 10 ] && echo "   ✅ La base de datos de la copia se lee bien: $n tablas con datos" || echo "   ❌ La base de datos de la copia no se lee ($n)"
[ "$u" -ge 1 ] && echo "   ✅ Cuentas incluidas" || echo "   ❌ Faltan las cuentas"
[ "$s" -ge 1 ] && echo "   ✅ Suscripciones incluidas" || echo "   ❌ Faltan las suscripciones"
[ "$p" -gt 1000 ] && echo "   ✅ Historial de precios en la copia: $p" || echo "   ❌ Historial de precios: $p"
systemctl is-active --quiet cestalista-copia.timer && echo "   ✅ Copia diaria programada: $(systemctl list-timers cestalista-copia.timer --no-pager | sed -n 2p | awk '{print $2, $3}') (hora del servidor)"
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
