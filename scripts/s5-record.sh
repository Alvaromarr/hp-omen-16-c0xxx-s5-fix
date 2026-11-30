#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${S5_RESULTS_DIR:-$ROOT/results/local}"
BAT="${BAT:-/sys/class/power_supply/BAT0}"
AC="${AC:-/sys/class/power_supply/ACAD}"
phase="${1:-}"
label="${2:-manual}"

if [[ "$phase" != before && "$phase" != after ]]; then
  echo "usage: $0 before|after [label]" >&2
  exit 2
fi

if [[ ! "$label" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "ERROR: the label may only contain letters, numbers, dots, hyphens, and underscores." >&2
  exit 2
fi

mkdir -p "$OUT"
snapshot="$OUT/${label}-${phase}.txt"

read_value() {
  cat "$1" 2>/dev/null || true
}

{
  echo "timestamp=$(date -Is)"
  echo "epoch=$(date +%s)"
  echo "kernel=$(uname -r)"
  echo "cmdline=$(cat /proc/cmdline)"
  echo "board=$(read_value /sys/class/dmi/id/board_name)"
  echo "product=$(read_value /sys/class/dmi/id/product_name)"
  echo "battery_status=$(read_value "$BAT/status")"
  echo "battery_capacity=$(read_value "$BAT/capacity")"
  echo "battery_energy_now_uwh=$(read_value "$BAT/energy_now")"
  echo "battery_energy_full_uwh=$(read_value "$BAT/energy_full")"
  echo "battery_power_now_uw=$(read_value "$BAT/power_now")"
  echo "battery_voltage_now_uv=$(read_value "$BAT/voltage_now")"
  echo "ac_online=$(read_value "$AC/online")"

  if [[ -L /sys/bus/pci/devices/0000:03:00.0/driver ]]; then
    echo "dgpu_driver=$(basename "$(readlink -f /sys/bus/pci/devices/0000:03:00.0/driver)")"
  else
    echo "dgpu_driver=none"
  fi

  if [[ -L /sys/bus/pci/devices/0000:05:00.0/driver ]]; then
    echo "wifi_driver=$(basename "$(readlink -f /sys/bus/pci/devices/0000:05:00.0/driver)")"
  else
    echo "wifi_driver=none"
  fi

  if [[ -d /sys/module/omen_boco_s5_quirk ]]; then
    echo "omen_boco_s5_quirk=loaded"
  else
    echo "omen_boco_s5_quirk=not-loaded"
  fi

  echo "dgpu_power_state=$(read_value /sys/bus/pci/devices/0000:03:00.0/power_state)"
  echo
  echo "pci_states:"
  for dev in 0000:00:01.1 0000:01:00.0 0000:02:00.0 0000:03:00.0 0000:03:00.1; do
    printf '%s power_state=%s d3cold_allowed=%s control=%s wakeup=%s\n' \
      "$dev" \
      "$(read_value "/sys/bus/pci/devices/$dev/power_state")" \
      "$(read_value "/sys/bus/pci/devices/$dev/d3cold_allowed")" \
      "$(read_value "/sys/bus/pci/devices/$dev/power/control")" \
      "$(read_value "/sys/bus/pci/devices/$dev/power/wakeup")"
  done

  echo
  echo "dmesg_tail:"
  journalctl -k -b --no-pager 2>/dev/null | tail -200 || true
} | tee "$snapshot"

if [[ "$phase" == after ]]; then
  before="$OUT/${label}-before.txt"

  if [[ -f "$before" ]]; then
    e0="$(sed -n 's/^battery_energy_now_uwh=//p' "$before" | tail -1)"
    e1="$(sed -n 's/^battery_energy_now_uwh=//p' "$snapshot" | tail -1)"
    t0="$(sed -n 's/^epoch=//p' "$before" | tail -1)"
    t1="$(sed -n 's/^epoch=//p' "$snapshot" | tail -1)"

    if [[ "$e0" =~ ^[0-9]+$ && "$e1" =~ ^[0-9]+$ && "$t0" =~ ^[0-9]+$ && "$t1" =~ ^[0-9]+$ ]]; then
      awk -v e0="$e0" -v e1="$e1" -v t0="$t0" -v t1="$t1" '
        BEGIN {
          seconds = t1 - t0;
          drain_uwh = e0 - e1;
          printf "off_seconds=%d\n", seconds;
          printf "drain_uwh=%d\n", drain_uwh;
          printf "drain_wh=%.3f\n", drain_uwh / 1000000;
          if (seconds > 0)
            printf "average_mw=%.3f\n", (drain_uwh / 1000) / (seconds / 3600);
        }
      ' | tee -a "$snapshot"
    fi
  fi

  if [[ -d /sys/fs/pstore ]]; then
    mkdir -p "$OUT/${label}-pstore"
    cp -a /sys/fs/pstore/. "$OUT/${label}-pstore/" 2>/dev/null || true
  fi
fi
