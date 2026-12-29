#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${INSTALL_DIR:-${HOME}/.local/bin}"
BIN_NAME="chopux-blood"
REPO="Alecwce/chopux-blood"

mkdir -p "${INSTALL_DIR}"

if [[ -x "${SCRIPT_DIR}/${BIN_NAME}" ]]; then
  BIN_SRC="${SCRIPT_DIR}/${BIN_NAME}"
  install -m 0755 "${BIN_SRC}" "${INSTALL_DIR}/${BIN_NAME}"
elif [[ -x "${SCRIPT_DIR}/../target/${BIN_NAME}" ]]; then
  BIN_SRC="${SCRIPT_DIR}/../target/${BIN_NAME}"
  install -m 0755 "${BIN_SRC}" "${INSTALL_DIR}/${BIN_NAME}"
else
  ARCH="$(uname -m)"
  if [[ "$(uname -s)" != "Linux" || "${ARCH}" != "x86_64" ]]; then
    echo "Error: binario precompilado disponible solo para Linux x86_64 (detectado: $(uname -s) ${ARCH})." >&2
    exit 1
  fi
  if ! command -v curl >/dev/null 2>&1; then
    echo "Error: se requiere curl para descargar desde GitHub Releases." >&2
    exit 1
  fi
  VERSION="${CHOPUX_BLOOD_VERSION:-latest}"
  TMPD="$(mktemp -d)"
  trap 'rm -rf "${TMPD}"' EXIT
  if [[ "${VERSION}" == "latest" ]]; then
    TAG="$(curl -fsSL "https://api.github.com/repos/${REPO}/releases/latest" | sed -n 's/.*"tag_name":[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
  else
    TAG="${VERSION}"
  fi
  if [[ -z "${TAG}" ]]; then
    echo "Error: no se pudo resolver la versión de ${REPO}." >&2
    exit 1
  fi
  VER_NUM="${TAG#v}"
  ARCHIVE="${BIN_NAME}-${VER_NUM}-linux-x86_64.tar.gz"
  BASE_URL="https://github.com/${REPO}/releases/download/${TAG}"
  echo "Descargando ${ARCHIVE} (${TAG})..."
  curl -fsSL "${BASE_URL}/${ARCHIVE}" -o "${TMPD}/${ARCHIVE}"
  curl -fsSL "${BASE_URL}/SHA256SUMS.txt" -o "${TMPD}/SHA256SUMS.txt"
  (
    cd "${TMPD}"
    grep " ${ARCHIVE}$" SHA256SUMS.txt | sha256sum -c -
    tar -xzf "${ARCHIVE}"
  )
  install -m 0755 "${TMPD}/${BIN_NAME}-${VER_NUM}-linux-x86_64/${BIN_NAME}" "${INSTALL_DIR}/${BIN_NAME}"
fi

echo "Instalado en: ${INSTALL_DIR}/${BIN_NAME}"
case ":${PATH}:" in
  *":${INSTALL_DIR}:"*)
    echo "Listo: ${INSTALL_DIR} ya está en tu PATH."
    ;;
  *)
    echo "Aviso: añade ${INSTALL_DIR} a tu PATH:"
    echo "  export PATH=\"${INSTALL_DIR}:\$PATH\""
    ;;
esac
