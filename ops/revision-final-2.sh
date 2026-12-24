#!/bin/bash
# Cloud Shell · 24/12/2026 · Repite las 3 comprobaciones que la revisión final
# hizo mal (sin cabeceras de navegador y sin la clave pública). Solo mira.
IP=$(cat ~/.cestalista-ip)
B="Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile Safari/604.1"
ok() { echo "   ✅ $1"; }; bad() { echo "   ❌ $1"; }
for p in / /comparador /pro /lista; do
  f=$(curl -s -L -o /dev/null -m 30 -A "$B" -H "Accept: text/html,application/xhtml+xml" -w '%{url_effective}' "https://cestalista.com$p")
  [[ "$f" == *proximamente* ]] && ok "Un visitante que entra en $p acaba en la lista de espera" || bad "$p acaba en $f"
done
A=$(ssh -n -i ~/.ssh/cestalista ubuntu@"$IP" "sudo grep -E '^VITE_SUPABASE_PUBLISHABLE_KEY=' /srv/cestalista/.env | head -1 | cut -d= -f2- | tr -d '\"\r'")
s=$(curl -s -m 20 https://cestalista.com/db/auth/v1/settings -H "apikey: $A")
echo "$s" | grep -q '"google":true' && ok "Entrar con Google activado" || bad "Google: $(echo $s | cut -c1-120)"
echo "$s" | grep -q '"apple":true' && ok "Entrar con Apple activado" || bad "Apple: $(echo $s | cut -c1-120)"
echo ""; echo "✅ Listo. Captura y pásasela a Claude."
