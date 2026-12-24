#!/bin/bash
# Cloud Shell · 24/12/2026 · Pone una contraseña a una cuenta de la oficina, para
# entrar con correo y contraseña en la oficina instalada en el iPhone (allí
# "Continuar con Google" se abre en Safari y la sesión no vuelve a la oficina).
# La contraseña se escribe aquí y no se enseña ni se guarda en ningún sitio más.
IP=$(cat ~/.cestalista-ip)
echo "¿Qué cuenta? 1) cestalista5@gmail.com   2) focustime491@gmail.com"
read -r -p "Escribe 1 o 2 y pulsa Enter: " c </dev/tty
[ "$c" = 2 ] && EM=focustime491@gmail.com || EM=cestalista5@gmail.com
read -r -s -p "Escribe la contraseña nueva (no se verá al escribir) y pulsa Enter: " P1 </dev/tty; echo
read -r -s -p "Repítela y pulsa Enter: " P2 </dev/tty; echo
[ "$P1" != "$P2" ] && { echo "❌ No coinciden. Vuelve a ejecutarlo."; exit 1; }
[ ${#P1} -lt 8 ] && { echo "❌ Tiene que tener al menos 8 caracteres."; exit 1; }
{ printf '%s\n%s\n' "$EM" "$P1"; cat <<'IN'
SRK=$(grep -E '^SUPABASE_SERVICE_ROLE_KEY=' /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '"'"'"'\r')
export SRK
python3 - <<'PY'
import os, json, urllib.request
H = {"apikey": os.environ["SRK"], "Authorization": "Bearer " + os.environ["SRK"], "Content-Type": "application/json"}
us = json.load(urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:8000/auth/v1/admin/users?per_page=1000", headers=H)))
u = [x for x in us.get("users", []) if (x.get("email") or "").lower() == os.environ["EM"]]
if not u:
    print("   ❌ No encuentro esa cuenta"); raise SystemExit
r = urllib.request.Request("http://127.0.0.1:8000/auth/v1/admin/users/" + u[0]["id"], data=json.dumps({"password": os.environ["PW"]}).encode(), method="PUT", headers=H)
urllib.request.urlopen(r)
print("   ✅ Contraseña puesta para", os.environ["EM"])
PY
IN
} | ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -c "read -r EM; read -r PW; export EM PW; bash -s"'
unset P1 P2
echo ""; echo "Ya puedes entrar en la oficina con ese correo y esa contraseña."
