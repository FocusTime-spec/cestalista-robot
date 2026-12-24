#!/bin/bash
# Cloud Shell · 24/12/2026 · ¿Por qué no se apunta el iPhone para los avisos? Solo mira.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'sudo bash -s' <<'IN'
q() { docker exec supabase-db psql -U postgres -d postgres -X -At -c "$1" </dev/null 2>&1; }
echo " Cuentas de la oficina:"; q "select '   '||email||' · creada '||to_char(created_at,'DD/MM')||' · último acceso '||coalesce(to_char(last_sign_in_at,'DD/MM HH24:MI'),'-') from auth.users where lower(email) in ('cestalista5@gmail.com','focustime491@gmail.com')"
echo " Aparatos apuntados (todas las cuentas): $(q "select count(*) from public.fcm_tokens")"
echo " De las cuentas de la oficina: $(q "select count(*) from public.fcm_tokens f join auth.users u on u.id=f.user_id where lower(u.email) in ('cestalista5@gmail.com','focustime491@gmail.com')")"
echo " Permisos de la tabla de aparatos (RLS):"; q "select '   '||polname||' · '||polcmd from pg_policy where polrelid='public.fcm_tokens'::regclass"
echo " RLS activado: $(q "select relrowsecurity from pg_class where oid='public.fcm_tokens'::regclass")"
echo " Últimos errores al guardar aparatos (registro de la web):"
journalctl -u cestalista --since "-3 hours" --no-pager 2>/dev/null | grep -iE "fcm|saveFcm|push" | tail -5 | cut -c1-200 | sed 's/^/   /'
grep -E '^APNS_KEY_ID=' /srv/cestalista/.env >/dev/null && echo " Clave de Apple para avisos: puesta" || echo " Clave de Apple para avisos: FALTA"
IN
