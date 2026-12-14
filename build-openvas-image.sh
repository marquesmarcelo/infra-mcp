#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# build-openvas-image.sh — monta a imagem do openvas-mcp e publica no Harbor.
#
# Existe porque o pacote do GHCR (ghcr.io/greenbone-hive/openvas-mcp) NÃO é
# público: anônimo responde UNAUTHORIZED e conta comum autenticada responde
# DENIED/read_package. Ver "A imagem não é pública no GHCR" no README.md e o
# issue greenbone-hive/openvas-mcp#153.
#
#   ./build-openvas-image.sh                 # binário oficial do release + push
#   ./build-openvas-image.sh --no-push       # só constrói, não publica
#   ./build-openvas-image.sh --arch arm64    # nó arm64
#   ./build-openvas-image.sh --from-source   # compila o crate do clone (lento)
#   ./build-openvas-image.sh --dry-run       # mostra o que faria
#
# Por padrão NÃO compila nada: usa o binário que a Greenbone publica no release,
# confere o SHA-256 e o empacota numa base distroless. O binário amd64 é musl
# estático, então a base é a `static`; o arm64 é glibc e pede a `cc`.
# ---------------------------------------------------------------------------
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${OPENVAS_MCP_VERSION:-v0.2.2}"   # tag do release = tag da imagem
REGISTRY="${REGISTRY_OVERRIDE:-harbor-internal.dpu.def.br}"
PROJECT="${PROJECT_OVERRIDE:-mcp-infra}"
UPSTREAM="greenbone-hive/openvas-mcp"
CLONE="openvas-mcp-server"

ARCH=amd64; PUSH=1; DRY=0; FROM_SOURCE=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch)        ARCH="${2:?--arch pede amd64 ou arm64}"; shift 2 ;;
    --no-push)     PUSH=0; shift ;;
    --from-source) FROM_SOURCE=1; shift ;;
    --dry-run)     DRY=1; shift ;;
    -h|--help)     sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "ERRO: opção desconhecida '$1' (veja --help)"; exit 1 ;;
  esac
done
[[ $ARCH == amd64 || $ARCH == arm64 ]] || { echo "ERRO: --arch aceita amd64 ou arm64"; exit 1; }

IMAGE="$REGISTRY/$PROJECT/openvas-mcp:$VERSION"
say() { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
run() { if [[ $DRY -eq 1 ]]; then printf '   [dry-run] %s\n' "$*"; else "$@"; fi; }

command -v docker >/dev/null || { echo "ERRO: docker não encontrado."; exit 1; }

# ── Caminho 1: binário oficial do release (padrão) ────────────────────────
build_from_binary() {
  case "$ARCH" in
    amd64) ASSET="gvm-mcp-linux-amd64-musl.tar.gz"; BASE="gcr.io/distroless/static-debian12:nonroot" ;;
    arm64) ASSET="gvm-mcp-linux-arm64.tar.gz";      BASE="gcr.io/distroless/cc-debian12:nonroot" ;;
  esac
  # Diretório novo e vazio: o conteúdo baixado é dado não confiável, e o
  # Dockerfile que escrevemos não deve conviver com ele até a hora do build.
  local tmp; tmp=$(mktemp -d /tmp/openvas-mcp-build.XXXXXX)
  trap 'rm -rf "$tmp"' RETURN
  local url="https://github.com/$UPSTREAM/releases/download/$VERSION"

  say "baixando $ASSET de $UPSTREAM $VERSION"
  run curl -fsSL -o "$tmp/$ASSET"        "$url/$ASSET"
  run curl -fsSL -o "$tmp/$ASSET.sha256" "$url/$ASSET.sha256"

  say "conferindo SHA-256"
  if [[ $DRY -eq 0 ]]; then
    ( cd "$tmp" && sha256sum -c "$ASSET.sha256" ) || {
      echo "ERRO: checksum NÃO confere — não vou empacotar este arquivo."; exit 1; }
  else
    printf '   [dry-run] sha256sum -c %s\n' "$ASSET.sha256"
  fi

  mkdir -p "$tmp/ctx"
  run tar -xzf "$tmp/$ASSET" -C "$tmp/ctx" gvm-mcp
  # Reproduz os defaults de ambiente da imagem do upstream. USER numérico para
  # o runAsNonRoot do kubelet não depender de resolver o nome "nonroot".
  cat > "$tmp/ctx/Dockerfile" <<EOF
FROM $BASE
COPY gvm-mcp /gvm-mcp
ENV MCP_TRANSPORT=streamable-http \\
    MCP_BIND_ADDR=0.0.0.0:8000 \\
    MCP_ALLOWED_HOSTS=*
EXPOSE 8000
USER 65532:65532
ENTRYPOINT ["/gvm-mcp"]
EOF
  say "construindo $IMAGE ($ARCH, base $BASE)"
  run docker build -t "$IMAGE" "$tmp/ctx"
}

# ── Caminho 2: compilar do código do clone ────────────────────────────────
build_from_source() {
  [[ -d $CLONE ]] || { echo "ERRO: $CLONE/ não existe. Veja 'Recriar os clones' no README.md"; exit 1; }
  local tag; tag=$(git -C "$CLONE" describe --tags --exact-match 2>/dev/null || echo "")
  if [[ $tag != "$VERSION" ]]; then
    echo "ERRO: $CLONE/ está em '${tag:-sem tag}' e a imagem seria $VERSION."
    echo "      Rode: git -C $CLONE checkout $VERSION"
    exit 1
  fi
  say "compilando o crate em Rust de $CLONE ($VERSION) — demora alguns minutos"
  run docker build --build-arg "GVM_MCP_VERSION=${VERSION#v}" \
                   --build-arg "GVM_MCP_VCS_REF=$VERSION" \
                   -t "$IMAGE" "$CLONE"
}

if [[ $FROM_SOURCE -eq 1 ]]; then build_from_source; else build_from_binary; fi

# ── Confere que a imagem responde antes de publicar ───────────────────────
if [[ $DRY -eq 0 ]]; then
  say "conferindo a imagem"
  saida=$(docker run --rm "$IMAGE" --version) || { echo "ERRO: a imagem não executa."; exit 1; }
  echo "    $saida"
  [[ $saida == *"${VERSION#v}"* ]] || { echo "ERRO: a imagem diz '$saida', esperado ${VERSION#v}."; exit 1; }
fi

if [[ $PUSH -eq 1 ]]; then
  say "publicando $IMAGE"
  run docker push "$IMAGE"
  # O prepare.sh lê daqui para reescrever as imagens dos manifestos. Linha
  # idempotente: regrava em vez de acumular.
  if [[ $DRY -eq 0 ]]; then
    touch images.lock
    grep -v "^mirror:openvas-mcp:" images.lock > images.lock.tmp || true
    echo "mirror:openvas-mcp:$VERSION=$IMAGE" >> images.lock.tmp
    mv images.lock.tmp images.lock
    say "images.lock atualizado — rode ./k8s/prepare.sh para refletir nos manifestos"
  fi
else
  say "--no-push: imagem ficou só local como $IMAGE"
fi
