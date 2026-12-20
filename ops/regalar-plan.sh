#!/bin/bash
# Cloud Shell · Da un plan de pago GRATIS a una cuenta de la base propia
# (para Cristina y su madre). Uso:
#   curl -s .../regalar-plan.sh | bash -s -- correo@gmail.com max
# Planes: minimo | ahorrador | max. La persona tiene que haber entrado antes
# al menos una vez en cestalista.com (para que exista su cuenta).
EMAIL="$1"; PLAN="${2:-max}"
case "$PLAN" in minimo|ahorrador|max) ;; *) echo "Plan no válido (minimo, ahorrador o max)"; exit 1;; esac
[[ "$EMAIL" == *@*.* ]] || { echo "Escribe el correo detrás:  bash -s -- correo@gmail.com max"; exit 1; }
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" "EMAIL='$EMAIL' PLAN='$PLAN' bash -s" <<'IN'
Q() { sudo docker exec -i supabase-db psql -U postgres -d postgres -X -At -v ON_ERROR_STOP=1 "$@"; }
EM=$(printf "%s" "$EMAIL" | tr 'A-Z' 'a-z' | sed "s/'//g")
UID_=$(Q -c "select id from auth.users where lower(email)='$EM' limit 1")
[ -z "$UID_" ] && { echo "No hay ninguna cuenta con $EM en la base propia. Que entre primero en cestalista.com con ese correo."; exit 1; }
Q <<SQL >/dev/null
insert into public.subscriptions (user_id, stripe_subscription_id, stripe_customer_id, product_id, price_id, status, current_period_start, current_period_end, cancel_at_period_end, environment)
values ('$UID_', 'regalo-$UID_', 'regalo', 'regalo', 'cestalista_${PLAN}_yearly', 'active', now(), now() + interval '10 years', false, 'live')
on conflict (stripe_subscription_id) do update set price_id = excluded.price_id, status = 'active', current_period_end = excluded.current_period_end, updated_at = now();
SQL
echo "✅ $EM tiene ahora el plan '$PLAN' gratis (10 años). Que cierre y abra la app para verlo."
IN
