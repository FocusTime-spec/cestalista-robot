#!/bin/bash
# Cloud Shell · 24/12/2026 · ¿Existe en el servidor propio la cuenta de pruebas de
# los revisores de Apple (contacto@cestalista.com) y puede entrar con contraseña?
# Solo mira; no enseña ninguna clave.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -s' <<'IN'
q() { docker exec supabase-db psql -U postgres -d postgres -X -At -c "$1" </dev/null 2>&1; }
r=$(q "select coalesce(to_char(created_at,'DD/MM/YYYY'),'') ||'|'|| (encrypted_password is not null and encrypted_password<>'')::text ||'|'|| (email_confirmed_at is not null)::text from auth.users where lower(email)='contacto@cestalista.com'")
if [ -z "$r" ]; then echo "   ❌ La cuenta contacto@cestalista.com NO existe en el servidor propio"; exit 0; fi
IFS='|' read -r c p e <<<"$r"
echo "   ✅ La cuenta existe (creada el $c)"
[ "$p" = t ] && echo "   ✅ Tiene contraseña" || echo "   ❌ No tiene contraseña"
[ "$e" = t ] && echo "   ✅ Correo confirmado" || echo "   ❌ Correo sin confirmar"
uid=$(q "select id from auth.users where lower(email)='contacto@cestalista.com'")
s=$(q "select count(*) from public.subscriptions where user_id='$uid' and status in ('active','trialing')")
echo "   Plan de pago activo: $([ "${s:-0}" -gt 0 ] && echo sí || echo no)"
IN
