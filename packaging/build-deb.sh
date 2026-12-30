#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKG_NAME="chopux-blood"
PKG_VERSION="$(sed -n 's/.*version: "\([^"]*\)".*/\1/p' "${ROOT_DIR}/package.blood")"
if [[ -z "${PKG_VERSION}" ]]; then
  echo "Error: no se pudo leer la versión de package.blood" >&2
  exit 1
fi
if ! grep -q "^const APP_VERSION: str = \"${PKG_VERSION}\"" "${ROOT_DIR}/report.blood"; then
  echo "Error: APP_VERSION en report.blood no coincide con package.blood (${PKG_VERSION})" >&2
  exit 1
fi
PKG_ARCH="amd64"
MAINTAINER="Alex II Lazo <alexlazoas23@gmail.com>"
BIN_SRC="${ROOT_DIR}/target/chopux-blood"
DIST_DIR="${ROOT_DIR}/dist"
STAGE_DEB="${DIST_DIR}/${PKG_NAME}_${PKG_VERSION}_${PKG_ARCH}"
STAGE_TAR="${DIST_DIR}/${PKG_NAME}-${PKG_VERSION}-linux-x86_64"
DEB_FILE="${DIST_DIR}/${PKG_NAME}_${PKG_VERSION}_${PKG_ARCH}.deb"
TAR_FILE="${DIST_DIR}/${PKG_NAME}-${PKG_VERSION}-linux-x86_64.tar.gz"
SHA_FILE="${DIST_DIR}/SHA256SUMS.txt"

if [[ ! -x "${BIN_SRC}" ]]; then
  echo "Error: no existe el binario ${BIN_SRC}. Compila primero con blood build --release." >&2
  exit 1
fi

rm -rf "${STAGE_DEB}" "${STAGE_TAR}" "${DEB_FILE}" "${TAR_FILE}" "${SHA_FILE}"
mkdir -p "${STAGE_DEB}/DEBIAN" "${STAGE_DEB}/usr/local/bin" "${STAGE_DEB}/usr/share/doc/${PKG_NAME}"
mkdir -p "${STAGE_DEB}/usr/share/applications" "${STAGE_DEB}/usr/share/icons/hicolor/scalable/apps"
mkdir -p "${STAGE_TAR}"

# Payload .deb
install -m 0755 "${BIN_SRC}" "${STAGE_DEB}/usr/local/bin/${PKG_NAME}"
install -m 0755 "${ROOT_DIR}/packaging/chopux-blood-launcher" "${STAGE_DEB}/usr/local/bin/chopux-blood-launcher"
sed 's|^Exec=.*|Exec="/usr/local/bin/chopux-blood-launcher"|' \
  "${ROOT_DIR}/packaging/chopux-blood.desktop" > "${STAGE_DEB}/usr/share/applications/${PKG_NAME}.desktop"
chmod 0644 "${STAGE_DEB}/usr/share/applications/${PKG_NAME}.desktop"
install -m 0644 "${ROOT_DIR}/packaging/chopux-blood.svg" \
  "${STAGE_DEB}/usr/share/icons/hicolor/scalable/apps/${PKG_NAME}.svg"
for doc in README.md CHANGELOG.md LICENSE; do
  if [[ -f "${ROOT_DIR}/${doc}" ]]; then
    install -m 0644 "${ROOT_DIR}/${doc}" "${STAGE_DEB}/usr/share/doc/${PKG_NAME}/${doc}"
  fi
done
if [[ -d "${ROOT_DIR}/schema" ]]; then
  mkdir -p "${STAGE_DEB}/usr/share/doc/${PKG_NAME}/schema"
  install -m 0644 "${ROOT_DIR}"/schema/*.json "${STAGE_DEB}/usr/share/doc/${PKG_NAME}/schema/"
fi

INSTALLED_SIZE="$(du -sk "${STAGE_DEB}/usr" | awk '{print $1}')"

cat > "${STAGE_DEB}/DEBIAN/control" <<EOF
Package: ${PKG_NAME}
Version: ${PKG_VERSION}
Section: utils
Priority: optional
Architecture: ${PKG_ARCH}
Installed-Size: ${INSTALLED_SIZE}
Depends: libc6 (>= 2.27)
Maintainer: ${MAINTAINER}
Homepage: https://github.com/Alecwce/chopux-blood
Description: Auditor CLI y TUI ultrarrápido de skills para agentes IA (Blood 0.0.25)
 Binario nativo Linux x86_64 compilado con Blood 0.0.25 sin runtime GTK ni
 WebKit. Escanea carpetas de skills de agentes IA y detecta duplicados y
 conflictos en milisegundos dependiendo únicamente de libc6. Incluye TUI
 Andean Cyber-Loom y lanzador de escritorio .desktop.
EOF

dpkg-deb --build --root-owner-group "${STAGE_DEB}" "${DEB_FILE}"

# Payload .tar.gz portable (sin sudo)
install -m 0755 "${BIN_SRC}" "${STAGE_TAR}/${PKG_NAME}"
install -m 0755 "${ROOT_DIR}/packaging/install.sh" "${STAGE_TAR}/install.sh"
install -m 0755 "${ROOT_DIR}/packaging/chopux-blood-launcher" "${STAGE_TAR}/chopux-blood-launcher"
install -m 0644 "${ROOT_DIR}/packaging/chopux-blood.desktop" "${STAGE_TAR}/chopux-blood.desktop"
install -m 0644 "${ROOT_DIR}/packaging/chopux-blood.svg" "${STAGE_TAR}/chopux-blood.svg"
for doc in README.md CHANGELOG.md LICENSE; do
  if [[ -f "${ROOT_DIR}/${doc}" ]]; then
    install -m 0644 "${ROOT_DIR}/${doc}" "${STAGE_TAR}/${doc}"
  fi
done
if [[ -d "${ROOT_DIR}/schema" ]]; then
  mkdir -p "${STAGE_TAR}/schema"
  install -m 0644 "${ROOT_DIR}"/schema/*.json "${STAGE_TAR}/schema/"
fi

tar -C "${DIST_DIR}" -czf "${TAR_FILE}" "$(basename "${STAGE_TAR}")"

# Checksums
(
  cd "${DIST_DIR}"
  sha256sum "$(basename "${DEB_FILE}")" "$(basename "${TAR_FILE}")" > "$(basename "${SHA_FILE}")"
)

rm -rf "${STAGE_DEB}" "${STAGE_TAR}"

echo "=== Artefactos generados ==="
ls -lh "${DEB_FILE}" "${TAR_FILE}" "${SHA_FILE}"
echo "=== dpkg-deb -I ==="
dpkg-deb -I "${DEB_FILE}"
echo "=== dpkg-deb -c ==="
dpkg-deb -c "${DEB_FILE}"
echo "=== SHA256SUMS ==="
cat "${SHA_FILE}"
