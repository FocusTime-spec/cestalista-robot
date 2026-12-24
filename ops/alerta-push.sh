#!/bin/bash
# Cloud Shell · 24/12/2026 · Prepara el secreto ALERTA_PUSH para el vigilante
# de GitHub: la clave de notificaciones de Apple y el aparato de Cristina, para
# que GitHub le mande un push si el servidor se cae. NO lo enseña en pantalla:
# lo guarda en el archivo ALERTA_PUSH.txt de tu Cloud Shell, para descargarlo
# y pegarlo en GitHub (Settings → Secrets). Después se borra.
IP=$(cat ~/.cestalista-ip)
OUT=~/ALERTA_PUSH.txt
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -s' > "$OUT" <<'IN'
E=/srv/cestalista/.env
g() { grep -E "^$1=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
T=$(docker exec supabase-db psql -U postgres -d postgres -X -At -c "select f.token from public.fcm_tokens f join auth.users u on u.id=f.user_id where lower(u.email) in ('cestalista5@gmail.com','focustime491@gmail.com') and f.token like 'apns:%'" </dev/null | sed 's/^apns://')
KID=$(g APNS_KEY_ID) TEAM=$(g APNS_TEAM_ID) KEY=$(g APNS_KEY_B64) TOK="$T" python3 -c '
import os, json, base64
t=[x for x in os.environ["TOK"].split() if x]
print(base64.b64encode(json.dumps({"kid":os.environ["KID"],"team":os.environ["TEAM"],"key_b64":os.environ["KEY"],"tokens":t,"topic":"com.cestalista.app"}).encode()).decode())'
IN
chmod 600 "$OUT"
n=$(base64 -d "$OUT" 2>/dev/null | python3 -c 'import sys,json;d=json.load(sys.stdin);print(len(d["tokens"]), "ok" if d["kid"] and d["team"] and d["key_b64"] else "FALTA")' 2>/dev/null)
echo ""
echo "   Aparatos (iPhone) que recibirán el aviso: ${n%% *}"
[ "${n##* }" = ok ] && echo "   ✅ Secreto preparado y guardado en el archivo ALERTA_PUSH.txt (no se enseña aquí)." || echo "   ❌ Falta la clave de Apple en el servidor. Pásale la captura a Claude."
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
