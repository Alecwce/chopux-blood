#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKG_NAME="chopux-blood"
PKG_VERSION="0.5.0"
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
mkdir -p "${STAGE_TAR}"

# Payload .deb
install -m 0755 "${BIN_SRC}" "${STAGE_DEB}/usr/local/bin/${PKG_NAME}"
if [[ -f "${ROOT_DIR}/README.md" ]]; then
  install -m 0644 "${ROOT_DIR}/README.md" "${STAGE_DEB}/usr/share/doc/${PKG_NAME}/README.md"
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
Description: Auditor CLI ultrarrápido de skills para agentes IA (Blood 0.0.25)
 Binario nativo Linux x86_64 compilado con Blood 0.0.25 sin runtime GTK ni
 WebKit. Escanea carpetas de skills de agentes IA y detecta duplicados y
 conflictos en milisegundos dependiendo únicamente de libc6.
EOF

dpkg-deb --build --root-owner-group "${STAGE_DEB}" "${DEB_FILE}"

# Payload .tar.gz portable (sin sudo)
install -m 0755 "${BIN_SRC}" "${STAGE_TAR}/${PKG_NAME}"
install -m 0755 "${ROOT_DIR}/packaging/install.sh" "${STAGE_TAR}/install.sh"
if [[ -f "${ROOT_DIR}/README.md" ]]; then
  install -m 0644 "${ROOT_DIR}/README.md" "${STAGE_TAR}/README.md"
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
