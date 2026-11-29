#!/usr/bin/env bash
# Gera a release assinada do AutoCare (AAB para a Play, APK e mapping do R8) na
# maquina local. O GitHub so verifica o codigo (ci.yml); nao ha release la.
#
# Uso: scripts/gera-release.sh
#
# Pre-requisitos: JDK 17+ (no JAVA_HOME ou no PATH) e a assinatura e os IDs do
# AdMob em release.properties (modelo em release.properties.example) ou no
# ambiente. A versao vem de version.properties.
#
# Saida em release/<versao>/ (fora do git): autocare-<versao>.aab, .apk,
# mapping-<versao>.txt, SHA256SUMS e build-info.txt. Uma versao ja gerada nao e
# sobrescrita: publicar de novo exige subir a versao.
set -euo pipefail
cd "$(dirname "$0")/.."

erro() { echo "ERRO: $*" >&2; exit 1; }
passo() { printf '\n== %s\n' "$*"; }

# --- Pre-condicoes -----------------------------------------------------------

# O AAB tem de corresponder a um commit: sem isso o mapping e o codigo no git
# nao batem e nao ha como reproduzir a versao publicada.
if [ -n "$(git status --porcelain --untracked-files=no)" ] ||
   [ -n "$(git ls-files --others --exclude-standard -- app/)" ]; then
  git status --short -- . ':!release.properties' >&2 || true
  erro "ha mudancas nao commitadas. Commite (ou guarde com git stash) antes de gerar a release."
fi

ramo=$(git rev-parse --abbrev-ref HEAD)
if [ "$ramo" != main ]; then
  echo "AVISO: gerando a partir de '$ramo', nao da main." >&2
fi

versao=$(sed -n 's/^VERSION_NAME[[:space:]]*=[[:space:]]*//p' version.properties | tr -d '[:space:]')
[[ "$versao" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] ||
  erro "VERSION_NAME '$versao' em version.properties nao e semver."

saida="release/$versao"
[ ! -e "$saida" ] || erro "$saida ja existe: a versao $versao ja foi gerada. Suba a versao em version.properties."

# Sem keystore o Gradle gera um AAB nao assinado, que a Play recusa.
keystore="${RELEASE_KEYSTORE_PATH:-}"
if [ -z "$keystore" ] && [ -f release.properties ]; then
  keystore=$(sed -n 's/^RELEASE_KEYSTORE_PATH[[:space:]]*=[[:space:]]*//p' release.properties | tr -d '[:space:]')
fi
[ -n "$keystore" ] || erro "RELEASE_KEYSTORE_PATH vazio. Preencha release.properties (modelo em release.properties.example)."
keystore="${keystore/#\~/$HOME}"
[ -f "$keystore" ] || erro "keystore nao encontrado: $keystore"

java_bin="${JAVA_HOME:+$JAVA_HOME/bin/}java"
java_major=$("$java_bin" -version 2>&1 | sed -nE '1s/.*version "(1\.)?([0-9]+).*/\2/p')
[ "${java_major:-0}" -ge 17 ] ||
  erro "o build exige JDK 17+ (achado: ${java_major:-nenhum} em $java_bin). Aponte JAVA_HOME para um JDK 17."

sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$(sed -n 's/^sdk\.dir=//p' local.properties 2>/dev/null)}}"
apksigner=$(find "$sdk/build-tools" -name apksigner 2>/dev/null | sort -V | tail -1)
[ -n "$apksigner" ] || erro "apksigner nao encontrado no SDK ($sdk). Defina ANDROID_HOME."

commit=$(git rev-parse HEAD)
echo "AutoCare $versao a partir de $ramo @ ${commit:0:7}"

# --- Build ------------------------------------------------------------------

# Mesmo portao do CI mais o lint da release: o commit pode nunca ter passado
# pelo CI (gerado antes do push, por exemplo).
passo "Testes, lint e build assinado"
./gradlew testDebugUnitTest lintRelease bundleRelease assembleRelease --console=plain

aab=app/build/outputs/bundle/release/app-release.aab
apk=app/build/outputs/apk/release/app-release.apk
mapping=app/build/outputs/mapping/release/mapping.txt
for f in "$aab" "$apk" "$mapping"; do
  [ -f "$f" ] || erro "o build nao gerou $f."
done

# --- Verificacao --------------------------------------------------------------

passo "Assinatura"
"$apksigner" verify --print-certs "$apk" 2>/dev/null | grep -E 'certificate (DN|SHA-256)'
"${JAVA_HOME:+$JAVA_HOME/bin/}jarsigner" -verify "$aab" | grep -q 'jar verified' ||
  erro "o AAB nao esta assinado."
echo "AAB assinado."

# --- Arquivo ----------------------------------------------------------------

passo "Arquivando em $saida"
mkdir -p "$saida"
cp "$aab" "$saida/autocare-$versao.aab"
cp "$apk" "$saida/autocare-$versao.apk"
cp "$mapping" "$saida/mapping-$versao.txt"
(cd "$saida" && sha256sum autocare-"$versao".* mapping-"$versao".txt > SHA256SUMS)
version_code=$("$(dirname "$apksigner")/aapt2" dump badging "$apk" 2>/dev/null |
  sed -n "1s/.*versionCode='\([0-9]*\)'.*/\1/p")
cat > "$saida/build-info.txt" <<EOF
versao=$versao
versionCode=$version_code
commit=$commit
ramo=$ramo
gerado_em=$(date -Iseconds)
EOF
ls -la "$saida"

cat <<EOF

Pronto. Proximos passos:
  1. Play Console -> teste interno: envie $saida/autocare-$versao.aab
  2. No mesmo pacote, envie $saida/mapping-$versao.txt (Explorador de pacotes de app ->
     Downloads -> Arquivo de desofuscacao do ReTrace). Guarde a pasta $saida fora da
     maquina tambem: sem o mapping, os crashes desta versao ficam ilegiveis.
  3. Marque o commit publicado:  git tag v$versao $commit && git push origin v$versao
EOF
