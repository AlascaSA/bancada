#!/bin/sh
# Reautoriza o Drive e espalha o token novo por tudo que usa: Bancada (site), vigia, robô (GitHub) e Dublagem.
# Precisa rodar quando o chip «Drive desconectado» aparece na Bancada: o app OAuth do Google está em «Testing»
# e o refresh token vence a cada 7 dias. (Publicar o app no console do Google acaba com isso.)
# Abre o navegador: entrar com gu.costa.mendes@gmail.com e aceitar.
#   sh ~/Documents/claude/bancada/robo/reautorizar.sh
#   sh ~/Documents/claude/bancada/robo/reautorizar.sh --so-espalhar   (login já feito: só distribui o token)
# Cada etapa roda sozinha: uma que falhe (ex.: dependência quebrada da Dublagem) não impede as outras.
BANCADA="$(cd "$(dirname "$0")/.." && pwd)"
DUBLAGEM="$HOME/Documents/claude/dublagem"
G="$HOME/.claude/.google"
ok() { echo "   ok"; }
falhou() { echo "   FALHOU: $1"; FALHAS="$FALHAS\n - $1"; }
FALHAS=""

if [ "$1" != "--so-espalhar" ]; then
  echo "1/5 · login no Google (abre o navegador)"
  python3 "$DUBLAGEM/scripts/autorizar-drive.py" 10KTxyyI1-2f8plqRTB8pSsqycyCBwa1i || { echo "o login não terminou; nada foi mudado"; exit 1; }
fi

CID=$(python3 -c "import json;print(json.load(open('$G/token_dublagem.json'))['client_id'])") || exit 1
CSEC=$(python3 -c "import json;print(json.load(open('$G/client_secret.json'))['installed']['client_secret'])") || exit 1
RTOK=$(python3 -c "import json;print(json.load(open('$G/token_dublagem.json'))['refresh_token'])") || exit 1

echo "2/5 · Bancada (site)"
cd "$BANCADA"
S=0
for par in "GOOGLE_OAUTH_CLIENT_ID:$CID" "GOOGLE_OAUTH_CLIENT_SECRET:$CSEC" "GOOGLE_OAUTH_REFRESH_TOKEN:$RTOK"; do
  printf '%s' "${par#*:}" | npx --yes wrangler pages secret put "${par%%:*}" --project-name bancada >/dev/null 2>&1 || S=1
done
if [ $S = 0 ] && ./deploy.sh >/dev/null 2>&1; then ok; else falhou "Bancada (segredo ou deploy)"; fi

echo "3/5 · vigia"
cd "$BANCADA/vigia"
if printf '%s' "$RTOK" | npx --yes wrangler secret put GOOGLE_OAUTH_REFRESH_TOKEN >/dev/null 2>&1; then ok; else falhou "vigia"; fi

echo "4/5 · robô (GitHub)"
if printf '%s' "$RTOK" | gh secret set GOOGLE_OAUTH_REFRESH_TOKEN --repo AlascaSA/bancada >/dev/null 2>&1; then ok; else falhou "segredo do robô no GitHub"; fi

echo "5/5 · Dublagem"
cd "$DUBLAGEM"
[ -x node_modules/.bin/wrangler ] && npx wrangler --version >/dev/null 2>&1 || npm install --no-audit --no-fund >/dev/null 2>&1
if printf '%s' "$RTOK" | npx wrangler pages secret put GOOGLE_OAUTH_REFRESH_TOKEN --project-name=dublagem >/dev/null 2>&1 && npm run deploy >/dev/null 2>&1; then ok; else falhou "Dublagem (segredo ou deploy)"; fi

sleep 5
echo "conferindo:"; curl -s "https://bancada-6x9.pages.dev/api/estado?cb=$$"; echo
curl -s -X POST https://bancada-vigia.gu-costa-mendes.workers.dev; echo
[ -n "$FALHAS" ] && printf "\natenção, faltou:$FALHAS\n" || echo "tudo atualizado"
