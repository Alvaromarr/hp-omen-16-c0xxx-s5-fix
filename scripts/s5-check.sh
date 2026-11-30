#!/usr/bin/env bash
set -euo pipefail

DGPU="0000:03:00.0"
DGPU_AUDIO="0000:03:00.1"
BRIDGES=("0000:00:01.1" "0000:01:00.0" "0000:02:00.0")

status=0

read_value() {
  cat "$1" 2>/dev/null || true
}

echo "kernel=$(uname -r)"
echo "cmdline=$(cat /proc/cmdline)"
echo "board=$(read_value /sys/class/dmi/id/board_name)"
echo "product=$(read_value /sys/class/dmi/id/product_name)"
echo "bios=$(read_value /sys/class/dmi/id/bios_version)"

if [[ -d "/sys/module/omen_boco_s5_quirk" ]]; then
  echo "omen_boco_s5_quirk=loaded"
  value="$(read_value /sys/module/omen_boco_s5_quirk/parameters/force)"
  [[ -n "$value" ]] && echo "omen_boco_s5_quirk.force=$value"
else
  echo "omen_boco_s5_quirk=not-loaded"
  status=1
fi

if [[ -L "/sys/bus/pci/devices/$DGPU/driver" ]]; then
  echo "dgpu_driver=$(basename "$(readlink -f "/sys/bus/pci/devices/$DGPU/driver")")"
else
  echo "dgpu_driver=none"
fi

if [[ -L "/sys/bus/pci/devices/0000:05:00.0/driver" ]]; then
  echo "wifi_driver=$(basename "$(readlink -f "/sys/bus/pci/devices/0000:05:00.0/driver")")"
else
  echo "wifi_driver=none"
fi

echo
echo "pci_states:"
for dev in "${BRIDGES[@]}" "$DGPU" "$DGPU_AUDIO"; do
  printf '%s power_state=%s d3cold_allowed=%s wakeup=%s\n' \
    "$dev" \
    "$(read_value "/sys/bus/pci/devices/$dev/power_state")" \
    "$(read_value "/sys/bus/pci/devices/$dev/d3cold_allowed")" \
    "$(read_value "/sys/bus/pci/devices/$dev/power/wakeup")"
done

if command -v lspci >/dev/null 2>&1; then
  echo
  lspci -nnk -s "$DGPU" || true
fi

echo
echo "pstore:"
if [[ -d /var/lib/pstore ]]; then
  find /var/lib/pstore -maxdepth 1 -type f -printf '  %f %s bytes\n' 2>/dev/null || true
else
  echo "  /var/lib/pstore does not exist"
fi

exit "$status"
