#!/bin/bash
# Cloud Shell · 24/12/2026 · PRUEBA COMPLETA DE PAGOS en el servidor propio,
# sin tarjeta y sin crear nada en Stripe. Crea una cuenta de prueba temporal,
# le manda avisos de pago FIRMADOS con las claves reales (como los manda
# Stripe/RevenueCat) y comprueba que la base de datos responde bien:
#   prueba gratis 7 días → cobro → cancelación (con acceso hasta fin de periodo)
#   compra en iPhone → caducidad · firma falsa rechazada
# Al final BORRA todo lo de la prueba. También mira qué tareas automáticas
# (convertir pruebas, recordatorios…) están llamando al servidor.
# No enseña ninguna clave.
IP=$(cat ~/.cestalista-ip)
ssh -i ~/.ssh/cestalista ubuntu@"$IP" 'bash -s' <<'IN'
E=/srv/cestalista/.env
g() { sudo grep -E "^$1=" $E | head -1 | cut -d= -f2- | tr -d '"'"'"'\r'; }
export SRK=$(g SUPABASE_SERVICE_ROLE_KEY) WHS=$(g STRIPE_WEBHOOK_SECRET_LIVE) RCS=$(g REVENUECAT_WEBHOOK_SECRET) ABS=$(g ADMIN_BRIDGE_SECRET) SK=$(g STRIPE_SECRET_KEY_LIVE)
python3 - <<'PY'
import os, json, time, hmac, hashlib, base64, urllib.request, urllib.parse, uuid
APP = "http://127.0.0.1:3000"; DB = "http://127.0.0.1:8000"; SRK = os.environ["SRK"]
OK = []; FALLOS = []
def check(nombre, cond, info=""):
    (OK if cond else FALLOS).append(nombre); print(("   ✅ " if cond else "   ❌ ") + nombre + (f"  ({info})" if info and not cond else ""))
def http(m, url, body=None, headers=None, raw=None):
    data = raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
    h = {"Content-Type": "application/json", **(headers or {})}
    r = urllib.request.Request(url, data=data, method=m, headers=h)
    try:
        with urllib.request.urlopen(r, timeout=60) as x: t = x.read(); return x.status, (json.loads(t) if t.strip() else None)
    except urllib.error.HTTPError as e:
        t = e.read()
        try: return e.code, json.loads(t)
        except Exception: return e.code, t.decode(errors="ignore")[:200]
SH = {"apikey": SRK, "Authorization": "Bearer " + SRK}
def rest(m, path, body=None):
    return http(m, DB + "/rest/v1/" + path, body, {**SH, "Prefer": "return=representation"})
def stripe_event(tipo, obj, secreto=None):
    body = json.dumps({"id": "evt_prueba_" + uuid.uuid4().hex[:12], "type": tipo, "data": {"object": obj}}).encode()
    t = str(int(time.time()))
    sig = hmac.new((secreto or os.environ["WHS"]).encode(), (t + "." + body.decode()).encode(), hashlib.sha256).hexdigest()
    return http("POST", APP + "/api/public/payments/webhook?env=live", raw=body, headers={"stripe-signature": f"t={t},v1={sig}"})
def sub_row(sid):
    s, j = rest("GET", f"subscriptions?stripe_subscription_id=eq.{sid}&select=status,price_id,current_period_end,cancel_at_period_end")
    return j[0] if s == 200 and j else None

email = f"prueba-pagos-{int(time.time())}@cestalista.com"
s, u = http("POST", DB + "/auth/v1/admin/users", {"email": email, "email_confirm": True}, SH)
if s not in (200, 201) or not isinstance(u, dict) or not u.get("id"):
    print("   ⛔ No pude crear la cuenta de prueba:", s, str(u)[:200]); raise SystemExit
uid = u["id"]; print("   Cuenta de prueba temporal creada.\n")
now = int(time.time()); fin = now + 7 * 86400; sid = "sub_prueba_" + uuid.uuid4().hex[:10]
try:
    print(" WEB (Stripe)")
    def sub(status, extra=None):
        o = {"id": sid, "object": "subscription", "customer": "cus_prueba", "status": status, "metadata": {"userId": uid},
             "cancel_at_period_end": False, "trial_end": fin if status == "trialing" else None,
             "items": {"data": [{"current_period_start": now, "current_period_end": fin,
                                  "price": {"id": "price_prueba", "lookup_key": "cestalista_max_monthly", "product": "prod_prueba",
                                            "unit_amount": 999, "recurring": {"interval": "month"}}}]}}
        o.update(extra or {}); return o
    s, _ = stripe_event("customer.subscription.created", sub("trialing"))
    r = sub_row(sid)
    check("Empieza la prueba gratis: el servidor la guarda", s == 200 and r and r["status"] == "trialing" and r["price_id"] == "cestalista_max_monthly", f"HTTP {s}, fila {r}")
    s, j = rest("GET", f"push_sent_log?user_id=eq.{uid}&select=kind")
    check("Aviso “Tu prueba gratis ha empezado” preparado", s == 200 and any(x["kind"] == "prueba" for x in (j or [])), str(j)[:100])
    s, _ = stripe_event("customer.subscription.updated", sub("active"))
    r = sub_row(sid)
    check("Se cobra al terminar la prueba: pasa a activa", s == 200 and r and r["status"] == "active", f"HTTP {s}, fila {r}")
    s, j = rest("GET", f"push_sent_log?user_id=eq.{uid}&select=kind")
    check("Aviso “Pago confirmado” preparado", s == 200 and any(x["kind"] == "pago" for x in (j or [])), str(j)[:100])
    s, _ = stripe_event("customer.subscription.deleted", sub("canceled", {"cancellation_details": {"reason": "cancellation_requested"}}))
    r = sub_row(sid)
    sigue = r and r["current_period_end"] and abs(int(time.mktime(time.strptime(r["current_period_end"][:19], "%Y-%m-%dT%H:%M:%S"))) - fin) < 90000
    check("Cancela: queda cancelada pero con acceso hasta la fecha pagada", s == 200 and r and r["status"] == "canceled" and sigue, f"HTTP {s}, fila {r}")
    s, _ = stripe_event("customer.subscription.updated", sub("active"), secreto="whsec_falso_" + uuid.uuid4().hex)
    r = sub_row(sid)
    check("Un aviso con firma falsa se rechaza", s == 400 and r and r["status"] == "canceled", f"HTTP {s}")

    print("\n PRUEBA GRATIS (tarjeta verificada)")
    s, j = http("POST", APP + "/api/public/admin/rpc", {"op": "activate-trial", "payload": {"userId": uid, "fingerprint": "fp_prueba_" + uuid.uuid4().hex[:10],
        "customerId": "cus_prueba", "paymentMethodId": "pm_prueba", "brand": "visa", "last4": "4242", "environment": "live", "plan": "max",
        "startedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now)), "endsAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(fin))}},
        {"Authorization": "Bearer " + os.environ["ABS"]})
    s2, t = rest("GET", f"pro_trials?user_id=eq.{uid}&select=plan,ends_at,canceled_at")
    check("Se activa la prueba de 7 días", s == 200 and (j or {}).get("ok") and t and t[0]["plan"] in ("max", "yearly"), f"{s} {str(j)[:120]}")
    s, j = http("POST", APP + "/api/public/admin/rpc", {"op": "cancel-trial", "payload": {"userId": uid}}, {"Authorization": "Bearer " + os.environ["ABS"]})
    s2, t = rest("GET", f"pro_trials?user_id=eq.{uid}&select=canceled_at")
    check("Se cancela la prueba (no se cobrará)", s == 200 and t and t[0]["canceled_at"], f"{s} {str(j)[:120]}")

    print("\n iPHONE (RevenueCat)")
    rc = lambda tipo, pid, exp: http("POST", APP + "/api/public/payments/revenuecat-webhook",
        {"event": {"type": tipo, "app_user_id": uid, "product_id": pid, "expiration_at_ms": exp, "environment": "SANDBOX", "period_type": "NORMAL"}},
        {"Authorization": "Bearer " + os.environ["RCS"]})
    rid = f"revenuecat_ios_{uid}"
    s, _ = rc("INITIAL_PURCHASE", "com.cestalista.app.ahorrador.monthly", (now + 30 * 86400) * 1000)
    r = sub_row(rid)
    check("Compra mensual en iPhone: se guarda el plan correcto", s == 200 and r and r["status"] == "active" and r["price_id"] == "cestalista_ahorrador_monthly_ios", f"HTTP {s}, fila {r}")
    s, _ = rc("PRODUCT_CHANGE", "com.cestalista.app.max.yearly", (now + 365 * 86400) * 1000)
    r = sub_row(rid)
    check("Cambio a Max anual en iPhone", s == 200 and r and r["price_id"] == "cestalista_max_yearly_ios", f"HTTP {s}, fila {r}")
    s, _ = rc("EXPIRATION", "com.cestalista.app.max.yearly", (now - 60) * 1000)
    r = sub_row(rid)
    check("Al caducar en iPhone se corta", s == 200 and r and r["status"] == "canceled", f"HTTP {s}, fila {r}")
    s, _ = http("POST", APP + "/api/public/payments/revenuecat-webhook", {"event": {"type": "RENEWAL", "app_user_id": uid}}, {"Authorization": "Bearer falso"})
    check("Un aviso de iPhone con clave falsa se rechaza", s == 401, f"HTTP {s}")
finally:
    for t in ("subscriptions", "pro_trials", "trial_cards", "push_sent_log"):
        rest("DELETE", f"{t}?user_id=eq.{uid}")
    s, _ = http("DELETE", DB + f"/auth/v1/admin/users/{uid}", None, SH)
    print("\n   🧹 Cuenta de prueba y sus datos borrados." if s in (200, 204) else f"\n   ⚠️ No se pudo borrar la cuenta de prueba ({s}): {email}")

print("\n STRIPE (solo mirar)")
AUTH = "Basic " + base64.b64encode((os.environ["SK"] + ":").encode()).decode()
try:
    j = json.load(urllib.request.urlopen(urllib.request.Request("https://api.stripe.com/v1/webhook_endpoints?limit=20", headers={"Authorization": AUTH}), timeout=30))
    own = [w for w in j["data"] if w["url"].startswith("https://cestalista.com/api/public/payments/webhook")]
    check("El aviso de Stripe apunta a tu servidor y está activo", own and own[0]["status"] == "enabled", str([w["url"][:50] for w in j["data"]]))
    need = {"customer.subscription.created", "customer.subscription.updated", "customer.subscription.deleted", "invoice.payment_failed"}
    check("Escucha los eventos necesarios", own and (need <= set(own[0]["enabled_events"]) or "*" in own[0]["enabled_events"]), str(own[0]["enabled_events"] if own else ""))
except Exception as e:
    check("Consultar Stripe", False, repr(e)[:120])
print(f"\n RESULTADO: {len(OK)} bien, {len(FALLOS)} mal")
PY
echo ""
echo " TAREAS AUTOMÁTICAS QUE LLAMAN AL SERVIDOR (últimos días):"
for h in convert-trials trial-reminders renewal-reminders push-dispatch check-price-alerts check-scraper-health notify-revenuecat-cancel-policy warm-cache; do
  n=$(sudo grep -h "\"/api/public/hooks/$h\"" /var/log/caddy/access.log* 2>/dev/null | wc -l)
  last=$(sudo grep -h "\"/api/public/hooks/$h\"" /var/log/caddy/access.log* 2>/dev/null | grep -o '"ts":[0-9.]*' | tail -1 | cut -d: -f2 | cut -d. -f1)
  st=$(sudo grep -h "\"/api/public/hooks/$h\"" /var/log/caddy/access.log* 2>/dev/null | grep -o '"status":[0-9]*' | sort | uniq -c | tr '\n' ' ')
  t=""; [ -n "$last" ] && t=$(TZ=Europe/Madrid date -d @$last '+%d/%m %H:%M')
  printf "   %-32s %5s llamadas  última: %-12s %s\n" "$h" "$n" "${t:--}" "$st"
done
echo "   Temporizadores propios del servidor:"; systemctl list-timers --all --no-pager 2>/dev/null | grep -i cestalista | awk '{print "   - " $NF}'
IN
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
