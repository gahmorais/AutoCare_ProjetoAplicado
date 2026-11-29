#!/usr/bin/env bash
# Confere o bump de versao de um PR: se ele muda o app, a VERSION_NAME de
# version.properties tem de subir exatamente um passo semver em relacao a base.
#
# Uso: verifica-versao.sh <ref-da-base>   (ex.: origin/main)
#
# Passos validos a partir de X.Y.Z: X.Y.(Z+1), X.(Y+1).0 ou (X+1).0.0. Pular
# numeros, descer ou repetir a versao reprova. PRs que so mexem em docs, README
# ou CI nao mudam o app e nao precisam de bump.
set -euo pipefail

base="${1:?informe a ref da base, ex.: origin/main}"
arquivo=version.properties
semver='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'

le_versao() { # $1: conteudo do version.properties
  printf '%s\n' "$1" | sed -n 's/^VERSION_NAME[[:space:]]*=[[:space:]]*//p' | tr -d '[:space:]'
}

# O que conta como mudanca no app: codigo, recursos e tudo que altera o build.
mudou_app=$(git diff --name-only "$base"...HEAD -- \
  app/ build.gradle settings.gradle gradle.properties gradle/ "$arquivo" | head -1)
if [ -z "$mudou_app" ]; then
  echo "PR nao muda o app (so docs/CI): bump de versao nao exigido."
  exit 0
fi

nova=$(le_versao "$(cat "$arquivo")")
if ! [[ "$nova" =~ $semver ]]; then
  echo "::error file=$arquivo::VERSION_NAME '$nova' nao e semver (MAJOR.MINOR.PATCH)."
  exit 1
fi

if ! conteudo_base=$(git show "$base:$arquivo" 2>/dev/null); then
  echo "A base ainda nao tem $arquivo: primeira versao, $nova."
  exit 0
fi
antiga=$(le_versao "$conteudo_base")
[[ "$antiga" =~ $semver ]] || { echo "::error::Versao da base '$antiga' invalida."; exit 1; }
IFS=. read -r ma mi pa <<<"$antiga"

validas=("$ma.$mi.$((pa + 1))" "$ma.$((mi + 1)).0" "$((ma + 1)).0.0")
for v in "${validas[@]}"; do
  if [ "$nova" = "$v" ]; then
    echo "Versao $antiga -> $nova."
    exit 0
  fi
done

if [ "$nova" = "$antiga" ]; then
  motivo="o PR muda o app mas nao sobe a versao ($antiga)"
else
  motivo="$antiga -> $nova nao e um passo semver"
fi
echo "::error file=$arquivo::Bump de versao: $motivo. Use ${validas[0]} (correcao), ${validas[1]} (funcionalidade) ou ${validas[2]} (quebra de compatibilidade)."
exit 1
