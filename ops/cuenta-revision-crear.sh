#!/bin/bash
# Cloud Shell · 24/12/2026 · Crea en el servidor propio la cuenta de pruebas de los
# revisores de Apple (contacto@cestalista.com), confirmada, con la MISMA contraseña
# que hay en App Store Connect. La contraseña se escribe aquí y no se enseña.
IP=$(cat ~/.cestalista-ip)
read -r -s -p "Escribe la contraseña de contacto@cestalista.com (la de App Store Connect; no se verá) y pulsa Enter: " P1 </dev/tty; echo
read -r -s -p "Repítela y pulsa Enter: " P2 </dev/tty; echo
[ "$P1" != "$P2" ] && { echo "❌ No coinciden. Vuelve a ejecutarlo."; exit 1; }
[ ${#P1} -lt 8 ] && { echo "❌ Tiene que tener al menos 8 caracteres."; exit 1; }
{ printf '%s\n' "$P1"; cat <<'IN'
S=$(grep -E '^ADMIN_BRIDGE_SECRET=' /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
export S
python3 - <<'PY'
import os, json, urllib.request
r = urllib.request.Request("http://127.0.0.1:3000/api/public/admin/rpc", method="POST",
    data=json.dumps({"op": "review-account-password", "payload": {"password": os.environ["PW"]}}).encode(),
    headers={"Authorization": "Bearer " + os.environ["S"], "Content-Type": "application/json"})
try:
    j = json.load(urllib.request.urlopen(r, timeout=30))
except urllib.error.HTTPError as e:
    j = {"ok": False, "error": e.read().decode()[:200]}
a = (j.get("data") or {}).get("action")
print({"account_created": "   ✅ Cuenta contacto@cestalista.com creada y confirmada",
       "password_updated": "   ✅ La cuenta ya existía: contraseña actualizada"}.get(a, "   ❌ Error: " + str(j.get("error"))[:200]))
PY
IN
} | ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -c "read -r PW; export PW; bash -s"'
unset P1 P2
