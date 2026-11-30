#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "${EUID}" -ne 0 ]]; then
  exec sudo -- "$0" "$@"
fi

if [[ ! -f "$ROOT/dkms.conf" ]]; then
  echo "ERROR: no se encontró $ROOT/dkms.conf" >&2
  exit 1
fi

if ! command -v dkms >/dev/null 2>&1; then
  echo "ERROR: DKMS no está instalado." >&2
  exit 1
fi

# shellcheck disable=SC1091
source "$ROOT/dkms.conf"

PKG="$PACKAGE_NAME"
VER="$PACKAGE_VERSION"
DEST="/usr/src/$PKG-$VER"

echo "Instalando $PKG $VER desde $ROOT"
install -d "$DEST"
tar \
  --exclude='.git' \
  --exclude='result' \
  --exclude='result-*' \
  --exclude='results/local' \
  -C "$ROOT" -cf - . | tar -C "$DEST" -xf -

modprobe -r omen_boco_s5_quirk 2>/dev/null || true

if dkms status -m "$PKG" -v "$VER" 2>/dev/null | grep -q .; then
  dkms remove -m "$PKG" -v "$VER" --all || true
fi

dkms add -m "$PKG" -v "$VER"
dkms build -m "$PKG" -v "$VER"
dkms install -m "$PKG" -v "$VER"

if modprobe omen_boco_s5_quirk; then
  echo "Módulo cargado. Comprueba el estado con: ./scripts/s5-check.sh"
else
  echo "ADVERTENCIA: el módulo se instaló pero no se pudo cargar." >&2
  echo "Revisa dmesg y la configuración de Secure Boot/firma." >&2
  exit 1
fi
