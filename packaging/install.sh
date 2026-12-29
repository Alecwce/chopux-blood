#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${INSTALL_DIR:-${HOME}/.local/bin}"
BIN_NAME="chopux-blood"

if [[ -x "${SCRIPT_DIR}/${BIN_NAME}" ]]; then
  BIN_SRC="${SCRIPT_DIR}/${BIN_NAME}"
elif [[ -x "${SCRIPT_DIR}/../target/${BIN_NAME}" ]]; then
  BIN_SRC="${SCRIPT_DIR}/../target/${BIN_NAME}"
else
  echo "Error: no se encontró el binario ${BIN_NAME}." >&2
  echo "Ejecuta este script desde el .tar.gz descomprimido o tras compilar target/${BIN_NAME}." >&2
  exit 1
fi

mkdir -p "${INSTALL_DIR}"
install -m 0755 "${BIN_SRC}" "${INSTALL_DIR}/${BIN_NAME}"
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
