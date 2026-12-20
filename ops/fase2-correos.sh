#!/bin/bash
# Cloud Shell · FASE 2 · PASO 7: correos propios con el servicio de correo de
# Oracle (la misma cuenta). Hace solo, con la consola de Oracle (oci):
#  1) da de alta cestalista.com y la firma DKIM,
#  2) da de alta el remitente hola@cestalista.com,
#  3) crea la contraseña de envío (SMTP) y la guarda DIRECTAMENTE en el
#     servidor (no se enseña en pantalla),
#  4) configura los correos de la cuenta en español y reinicia el servicio.
# Al final te dice las 2 líneas que hay que poner en Porkbun.
set -e
T="${OCI_TENANCY:?no encuentro la cuenta de Oracle (OCI_TENANCY)}"
U="${OCI_CS_USER_OCID:?no encuentro tu usuario de Oracle}"
R=eu-madrid-1; DOM=cestalista.com; FROM=hola@cestalista.com
SEL=cestalista-202612
O() { oci --region $R "$@"; }
echo "[1/5] Dominio $DOM en el servicio de correo..."
DID=$(O email domain list --compartment-id "$T" --name "$DOM" --query 'data.items[0].id' --raw-output 2>/dev/null || true)
if [ -z "$DID" ] || [ "$DID" = "null" ]; then
  DID=$(O email domain create --compartment-id "$T" --name "$DOM" --wait-for-state SUCCEEDED --query 'data.resources[0].identifier' --raw-output 2>/dev/null || true)
  [ -z "$DID" ] || [ "$DID" = "null" ] && { sleep 20; DID=$(O email domain list --compartment-id "$T" --name "$DOM" --query 'data.items[0].id' --raw-output); }
fi
echo "   listo"
echo "[2/5] Firma DKIM..."
KJ=$(O email dkim list --email-domain-id "$DID" --name "$SEL" --query 'data.items[0].id' --raw-output 2>/dev/null || true)
if [ -z "$KJ" ] || [ "$KJ" = "null" ]; then
  O email dkim create --email-domain-id "$DID" --name "$SEL" --wait-for-state SUCCEEDED >/dev/null 2>&1 || true
  sleep 10
  KJ=$(O email dkim list --email-domain-id "$DID" --name "$SEL" --query 'data.items[0].id' --raw-output)
fi
DK_NAME=$(O email dkim get --dkim-id "$KJ" --query 'data."dns-subdomain-name"' --raw-output)
DK_VAL=$(O email dkim get --dkim-id "$KJ" --query 'data."cname-record-value"' --raw-output)
echo "   listo"
echo "[3/5] Remitente $FROM..."
S=$(O email sender list --compartment-id "$T" --email-address "$FROM" --query 'data[0].id' --raw-output 2>/dev/null || true)
if [ -z "$S" ] || [ "$S" = "null" ]; then O email sender create --compartment-id "$T" --email-address "$FROM" >/dev/null; fi
echo "   listo"
echo "[4/5] Contraseña de envío (se guarda en el servidor, no se enseña)..."
IP=$(cat ~/.cestalista-ip)
# Solo cuenta como guardada si el usuario es de Oracle (la plantilla de
# Supabase trae unos de mentira: fake_mail_user / fake_mail_password).
HAS=$(ssh -n -i ~/.ssh/cestalista ubuntu@"$IP" "sudo grep -cE '^SMTP_USER=ocid1\\.' /srv/supabase/.env || true")
if [ "${HAS:-0}" -ge 1 ]; then
  echo "   ya había una guardada; no creo otra"
else
  J=$(O iam smtp-credential create --user-id "$U" --description "CestaLista base propia")
  SU=$(echo "$J" | jq -r '.data.username'); SP=$(echo "$J" | jq -r '.data.password')
  [ -n "$SP" ] && [ "$SP" != "null" ] || { echo "   ERROR: Oracle no ha dado la contraseña (¿ya tienes 2 creadas?)."; exit 1; }
  printf '%s\n%s\n' "$SU" "$SP" | ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo python3 -c "
import sys,re
u=sys.stdin.readline().strip(); p=sys.stdin.readline().strip()
f=\"/srv/supabase/.env\"; s=open(f).read()
for k,v in [(\"SMTP_USER\",u),(\"SMTP_PASS\",p)]:
    s=re.sub(r\"(?m)^\"+k+\"=.*$\",lambda m:k+\"=\"+v,s) if re.search(r\"(?m)^\"+k+\"=\",s) else s.rstrip(\"\n\")+\"\n\"+k+\"=\"+v+\"\n\"
open(f,\"w\").write(s)
"'
  unset SP J
  echo "   guardada ✅"
fi
echo "[5/5] Configurando los correos de la cuenta en español..."
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
S=/srv/supabase; C=$S/docker-compose.yml
setv() { if sudo grep -qE "^$1=" $S/.env; then sudo sed -i "s|^$1=.*|$1=$2|" $S/.env; else echo "$1=$2" | sudo tee -a $S/.env >/dev/null; fi; }
setv SMTP_HOST smtp.email.eu-madrid-1.oci.oraclecloud.com
setv SMTP_PORT 587
setv SMTP_ADMIN_EMAIL hola@cestalista.com
setv SMTP_SENDER_NAME CestaLista
setv ENABLE_EMAIL_AUTOCONFIRM false
sudo cp $C $C.bak-correos
sudo sed -i '/GOTRUE_MAILER_TEMPLATES_/d;/GOTRUE_MAILER_SUBJECTS_/d' $C
LINE=$(grep -nE "^\s+GOTRUE_SITE_URL:" $C | head -1 | cut -d: -f1)
IND=$(sed -n "${LINE}p" $C | sed -E 's/^(\s+).*/\1/')
B=https://cestalista.com/correos
sudo sed -i "${LINE}a\\
${IND}GOTRUE_MAILER_TEMPLATES_CONFIRMATION: $B/confirmacion.html\\
${IND}GOTRUE_MAILER_TEMPLATES_RECOVERY: $B/recuperar.html\\
${IND}GOTRUE_MAILER_TEMPLATES_MAGIC_LINK: $B/enlace.html\\
${IND}GOTRUE_MAILER_TEMPLATES_EMAIL_CHANGE: $B/cambio-correo.html\\
${IND}GOTRUE_MAILER_TEMPLATES_INVITE: $B/invitacion.html\\
${IND}GOTRUE_MAILER_SUBJECTS_CONFIRMATION: \"Confirma tu correo en CestaLista\"\\
${IND}GOTRUE_MAILER_SUBJECTS_RECOVERY: \"Cambia tu contraseña de CestaLista\"\\
${IND}GOTRUE_MAILER_SUBJECTS_MAGIC_LINK: \"Tu enlace para entrar en CestaLista\"\\
${IND}GOTRUE_MAILER_SUBJECTS_EMAIL_CHANGE: \"Confirma tu nuevo correo en CestaLista\"\\
${IND}GOTRUE_MAILER_SUBJECTS_INVITE: \"Te han invitado a CestaLista\"" $C
grep -qE "GOTRUE_SMTP_HOST" $C || sudo sed -i "${LINE}a\\
${IND}GOTRUE_SMTP_HOST: \${SMTP_HOST}\\
${IND}GOTRUE_SMTP_PORT: \${SMTP_PORT}\\
${IND}GOTRUE_SMTP_USER: \${SMTP_USER}\\
${IND}GOTRUE_SMTP_PASS: \${SMTP_PASS}\\
${IND}GOTRUE_SMTP_ADMIN_EMAIL: \${SMTP_ADMIN_EMAIL}\\
${IND}GOTRUE_SMTP_SENDER_NAME: \${SMTP_SENDER_NAME}" $C
cd $S
if ! sudo docker compose config -q 2>/tmp/cc.log; then head -3 /tmp/cc.log; sudo cp $C.bak-correos $C; echo "   ERROR: vuelto atrás."; exit 1; fi
sudo docker compose up -d --force-recreate auth 2>&1 | tail -1 | sed 's/^/   /'
sleep 8
echo "   Servidor de envío dentro del servicio: $(sudo docker exec supabase-auth printenv GOTRUE_SMTP_HOST 2>/dev/null || echo '(no está)')"
IN
echo ""
echo "======================================================"
echo " AHORA EN PORKBUN (Add Record) pon estas 2 cosas:"
echo ""
echo " 1) Tipo CNAME"
H=${DK_NAME%.}; H=${H%.cestalista.com}
echo "    Host:   $H"
echo "    Answer: $DK_VAL"
echo ""
echo " 2) En la línea TXT que ya tienes de cestalista.com con"
echo "    \"v=spf1 include:spf.improvmx.com ~all\", dale al lápiz y cámbiala por:"
echo "    v=spf1 include:spf.improvmx.com include:eu.rp.oracleemaildelivery.com ~all"
echo "======================================================"
echo "✅ Listo. Captura y pásasela a Claude."
