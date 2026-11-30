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

# shellcheck disable=SC1091
source "$ROOT/dkms.conf"

PKG="$PACKAGE_NAME"
VER="$PACKAGE_VERSION"
DEST="/usr/src/$PKG-$VER"

modprobe -r omen_boco_s5_quirk 2>/dev/null || true

if dkms status -m "$PKG" -v "$VER" 2>/dev/null | grep -q .; then
  dkms remove -m "$PKG" -v "$VER" --all
fi

rm -rf "$DEST"
depmod -a

echo "Eliminado $PKG $VER."
