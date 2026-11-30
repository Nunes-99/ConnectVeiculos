#!/bin/bash
# Gera um novo SEARCH_CONSOLE_REFRESH_TOKEN (escopos webmasters + siteverification)
# sem que a chave secreta ou o token passem pelo chat. Rodar no Git Bash do PC:
#
#   bash scripts/search-console-token.sh
#
# 1. Abra o endereco que o script mostra, escolha a conta dona do Search Console
#    e clique em Permitir. O Google leva a uma pagina do OAuth Playground.
# 2. Copie o endereco INTEIRO dessa pagina e cole aqui (o codigo vale ~10 min).
# 3. O servidor troca o codigo pelo token com a chave secreta que ja esta no .env,
#    faz backup do .env, grava o token e reinicia so o backend-cliente.
set -euo pipefail

VM=ubuntu@136.248.77.154
CHAVE_SSH="$HOME/.ssh/connectveiculos-oracle.key"
CLIENT_ID=817402413166-oi9rlto2652d5qesulpfbgoh0fh6h1bq.apps.googleusercontent.com

if [ ! -t 0 ]; then
  echo "Rode num terminal Git Bash (precisa colar o endereco): bash scripts/search-console-token.sh"
  exit 1
fi

echo "Abra no navegador (conta dona do Search Console) e clique em Permitir:"
echo
echo "https://accounts.google.com/o/oauth2/v2/auth?client_id=$CLIENT_ID&redirect_uri=https%3A%2F%2Fdevelopers.google.com%2Foauthplayground&response_type=code&access_type=offline&prompt=consent&scope=https%3A%2F%2Fwww.googleapis.com%2Fauth%2Fwebmasters%20https%3A%2F%2Fwww.googleapis.com%2Fauth%2Fsiteverification"
echo
read -r -s -p "Cole o endereco inteiro da pagina do Playground (nao aparece na tela): " u; echo
# O Git Bash cerca o texto colado com ESC[200~ ... ESC[201~ (bracketed paste).
u=$(printf '%s' "$u" | tr -d '\r\033' | sed -e 's/\[20[01]~//g' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
if [[ "$u" == *"code="* ]]; then
  code=$(printf '%s' "$u" | sed -e 's/.*[?&]code=\([^&]*\).*/\1/')
else
  code=$u
fi
code=$(printf '%s' "$code" | sed -e 's/%2F/\//gI')
code=$(printf '%s' "$code" | tr -cd 'A-Za-z0-9/_.-')
[ -n "$code" ] || { echo "Nao achei o codigo. Nada foi alterado."; exit 1; }
echo "Codigo recebido: ${#code} caracteres, comeca com ${code:0:4}"

{ printf '%s\n' "$code"; cat <<'REMOTO'
set -euo pipefail
ENV=/home/ubuntu/ConnectVeiculos/.env
cid=$(grep "^SEARCH_CONSOLE_CLIENT_ID=" "$ENV" | cut -d= -f2-)
sec=$(grep "^SEARCH_CONSOLE_CLIENT_SECRET=" "$ENV" | cut -d= -f2-)
resp=$(curl -s </dev/null https://oauth2.googleapis.com/token \
  --data-urlencode "code=$code" --data-urlencode "client_id=$cid" --data-urlencode "client_secret=$sec" \
  --data-urlencode "redirect_uri=https://developers.google.com/oauthplayground" --data-urlencode "grant_type=authorization_code")
rt=$(printf '%s' "$resp" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("refresh_token",""))')
if [ -z "$rt" ]; then
  echo "O Google recusou: $(printf '%s' "$resp" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("error",""), d.get("error_description",""))')"
  echo "Nada foi alterado. Se o codigo venceu, rode o script de novo."
  exit 1
fi
escopos=$(printf '%s' "$resp" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("scope",""))')
cp "$ENV" "$ENV.bak-$(date +%Y%m%d-%H%M%S)"
python3 - "$ENV" "$rt" <<'PY'
import sys
p, rt = sys.argv[1], sys.argv[2]
linhas = open(p).read().split('\n')
achou = False
for i, l in enumerate(linhas):
    if l.startswith('SEARCH_CONSOLE_REFRESH_TOKEN='):
        linhas[i] = 'SEARCH_CONSOLE_REFRESH_TOKEN=' + rt; achou = True
if not achou:
    linhas.insert(len(linhas) - 1 if linhas and linhas[-1] == '' else len(linhas), 'SEARCH_CONSOLE_REFRESH_TOKEN=' + rt)
open(p, 'w').write('\n'.join(linhas))
PY
echo "Token novo gravado (escopos: $escopos). Reiniciando o backend..."
cd /home/ubuntu/ConnectVeiculos && sudo docker compose up -d backend-cliente </dev/null 2>&1 | tail -1
REMOTO
} | ssh -i "$CHAVE_SSH" "$VM" 'read -r code; export code; bash -s'
echo "Pronto. Em ate ~20 minutos o dominio proprio entra no Search Console."
