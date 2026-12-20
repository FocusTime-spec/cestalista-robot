#!/bin/bash
# Cloud Shell · FASE 2 · PASO 7b: comprueba la firma de correos, manda un
# correo de prueba y vuelve a enseñar "registrarse con correo" en la app.
# Uso: curl -s .../fase2-correos-activar.sh | bash -s -- tucorreo@gmail.com
TO="${1:-cstalista5@gmail.com}"
R=eu-madrid-1; T="$OCI_TENANCY"
DID=$(oci --region $R email domain list --compartment-id "$T" --name cestalista.com --query 'data.items[0].id' --raw-output 2>/dev/null)
ST=$(oci --region $R email dkim list --email-domain-id "$DID" --name cestalista-202612 --query 'data.items[0]."lifecycle-state"' --raw-output 2>/dev/null)
echo "[1/3] Firma antispam (DKIM): $ST  (ACTIVE = lista; si pone NEEDS_ATTENTION, Porkbun aún no se ha refrescado: espera 15 min y repite)"
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" "TO='$TO' bash -s" <<'IN'
echo "[2/3] Mandando un correo de prueba a $TO..."
sudo python3 - "$TO" <<'PY'
import smtplib, sys, re
from email.message import EmailMessage
env = dict(re.findall(r"(?m)^([A-Z_]+)=(.*)$", open("/srv/supabase/.env").read()))
m = EmailMessage(); m["From"] = "CestaLista <hola@cestalista.com>"; m["To"] = sys.argv[1]
m["Subject"] = "Prueba de correo de CestaLista"
m.set_content("¡Funciona! Este correo sale desde tu propio servidor de CestaLista.")
try:
    with smtplib.SMTP(env["SMTP_HOST"], int(env.get("SMTP_PORT", "587")), timeout=30) as s:
        s.starttls(); s.login(env["SMTP_USER"].strip('"'), env["SMTP_PASS"].strip('"')); s.send_message(m)
    print("   enviado ✅ (mira tu bandeja de entrada y también Spam)")
except Exception as e:
    print("   ERROR al enviar:", type(e).__name__, str(e)[:160])
PY
echo "[3/3] Activando 'registrarse con correo' en la app (reconstruye, unos minutos)..."
E=/srv/cestalista/.env
if grep -qE '^VITE_EMAIL_AUTH=' $E; then sed -i 's|^VITE_EMAIL_AUTH=.*|VITE_EMAIL_AUTH=1|' $E; else echo "VITE_EMAIL_AUTH=1" >> $E; fi
bash /srv/cestalista/servidor-app.sh >/tmp/correo-app.log 2>&1 && sudo systemctl restart cestalista && echo "   listo ✅" || { tail -3 /tmp/correo-app.log; echo "   ERROR al reconstruir"; }
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
