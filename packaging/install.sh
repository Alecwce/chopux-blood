#!/usr/bin/env bash
set -euo pipefail

NO_DESKTOP="${CHOPUX_BLOOD_NO_DESKTOP:-0}"
for arg in "$@"; do
  case "$arg" in
    --no-desktop) NO_DESKTOP="1" ;;
    -h|--help)
      echo "Uso: $0 [--no-desktop]"
      echo "  --no-desktop  Instala solo el binario sin la entrada .desktop"
      exit 0
      ;;
    *)
      echo "Argumento desconocido: $arg" >&2
      exit 2
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${INSTALL_DIR:-${HOME}/.local/bin}"
BIN_NAME="chopux-blood"
REPO="Alecwce/chopux-blood"
SRC_DIR="${SCRIPT_DIR}"
TMPD=""
TMP_DESKTOP=""
cleanup() {
  if [[ -n "${TMPD}" ]]; then rm -rf "${TMPD}"; fi
  if [[ -n "${TMP_DESKTOP}" ]]; then rm -f "${TMP_DESKTOP}"; fi
}
trap cleanup EXIT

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
  SRC_DIR="${TMPD}/${BIN_NAME}-${VER_NUM}-linux-x86_64"
  install -m 0755 "${SRC_DIR}/${BIN_NAME}" "${INSTALL_DIR}/${BIN_NAME}"
fi

install_launcher() {
  if [[ "${NO_DESKTOP}" == "1" ]]; then
    return 0
  fi
  if [[ ! -f "${SRC_DIR}/chopux-blood.desktop" || ! -f "${SRC_DIR}/chopux-blood-launcher" ]]; then
    echo "Aviso: este paquete no incluye el lanzador .desktop; se omite." >&2
    return 0
  fi
  DATA_HOME="${XDG_DATA_HOME:-${HOME}/.local/share}"
  DESKTOP_DIR="${DATA_HOME}/applications"
  ICON_DIR="${DATA_HOME}/icons/hicolor/scalable/apps"
  mkdir -p "${DESKTOP_DIR}" "${ICON_DIR}"
  install -m 0755 "${SRC_DIR}/chopux-blood-launcher" "${INSTALL_DIR}/chopux-blood-launcher"
  if [[ -f "${SRC_DIR}/chopux-blood.svg" ]]; then
    install -m 0644 "${SRC_DIR}/chopux-blood.svg" "${ICON_DIR}/chopux-blood.svg"
  fi
  TMP_DESKTOP="$(mktemp)"
  sed "s|^Exec=.*|Exec=\"${INSTALL_DIR}/chopux-blood-launcher\"|" "${SRC_DIR}/chopux-blood.desktop" > "${TMP_DESKTOP}"
  install -m 0644 "${TMP_DESKTOP}" "${DESKTOP_DIR}/chopux-blood.desktop"
  rm -f "${TMP_DESKTOP}"
  TMP_DESKTOP=""
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "${DESKTOP_DIR}" >/dev/null 2>&1 || true
  fi
  echo "Lanzador instalado: ${DESKTOP_DIR}/chopux-blood.desktop"
}

install_launcher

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
echo "Abre la TUI desde el menú de aplicaciones («Chopux Blood») o ejecuta: chopux-blood-launcher"
