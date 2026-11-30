# Testing

## Goal

Verify that the dGPU and its PCIe subtree are unpowered in S5 and that the
laptop boots correctly afterwards. The primary measurement is battery energy
lost while the system is powered off.

## Preparation

- Use the same kernel and configuration for every comparison.
- Keep the same IOMMU parameters.
- Confirm that the dGPU is bound to `amdgpu`.
- Confirm that Wi-Fi is bound to `rtw89_8852ae` when using it as a check.
- Unplug the laptop and let the battery settle.
- Use a long enough shutdown period to exceed the battery meter resolution.

Initial check:

```bash
./scripts/s5-check.sh
cat /sys/class/power_supply/BAT0/energy_now
```

## Testing the out-of-tree module

```bash
./scripts/s5-record.sh before module-test
sudo poweroff
# Wait for the desired period, then boot again.
./scripts/s5-record.sh after module-test
```

Snapshots are written to `results/local/`. The script reports shutdown
duration, energy lost, and average power draw.

Do not publish these files without reviewing them: they contain `cmdline`,
logs, and potentially machine identifiers.

## Upstream A/B test

With a kernel that includes the series:

```bash
# New PM-aware path
./scripts/s5-record.sh before pm-aware
sudo poweroff
./scripts/s5-record.sh after pm-aware

# Legacy control
./scripts/s5-record.sh before legacy
sudo poweroff
./scripts/s5-record.sh after legacy
```

## Interpreting results

`0.000 Wh` only means the change is below the meter resolution. Short tests
may report zero even on a machine that drains. Use long shutdown periods and
compare average power draw.

Example result without measurable drain:

```text
off_seconds=97660
drain_uwh=0
drain_wh=0.000
average_mw=0.000
```

Example result with drain:

```text
off_seconds=46364
drain_uwh=5084000
drain_wh=5.084
average_mw=395.026
```

## After boot

```bash
./scripts/s5-check.sh
lspci -nnk -s 03:00.0
sudo dmesg | grep -iE 'omen_boco_s5_quirk|amdgpu|pstore'
```

Also check `/sys/fs/pstore` or `/var/lib/pstore` after a failed or suspicious
shutdown.

Before sharing logs, remove MAC addresses, UUIDs, serial numbers, and personal
paths. State whether the result applies to the module or the upstream series.
