# Upstream PM-aware shutdown series

## Status

As of **2026-11-30**, this series is under discussion on `linux-pm` and is not
merged:

> **PM: Use hibernation callbacks for system power off**
> Mario Limonciello, v1, 2026-11-02

Links:

- Cover letter:
  <https://lore.kernel.org/linux-pm/20261102-superm1-s4-at-s5-v1-0-313e0012dd39@kernel.org/>
- Patchwork:
  <https://patchwork.kernel.org/project/linux-pm/cover/20261102-superm1-s4-at-s5-v1-0-313e0012dd39@kernel.org/>

## What changes

During shutdown, Linux runs `device_shutdown()`. In PCI,
`pci_device_shutdown()` first calls `pm_runtime_resume()`, which can bring a
runtime-suspended device back to `D0` before its driver's `->shutdown()`
callback runs.

The series reuses the hibernation callbacks for `SYSTEM_POWER_OFF`:

```text
dpm_suspend_start(PMSG_POWEROFF)
dpm_suspend_end(PMSG_POWEROFF)
```

If this succeeds, `device_shutdown()` is skipped and devices remain in the
low-power state reached by their `->poweroff*()` callbacks. The second patch
adds `shutdown=legacy` to restore the old path when needed.

## Why it fixes this laptop

The `PMSG_POWEROFF` path puts the dGPU and its bridges in `D3cold` before the
platform enters S5. This allows the ACPI `_PR3`/`M237` power-resource logic to
run and cut the dGPU rail.

After the next boot, the tested machine reported:

```text
0000:00:01.1  D3cold
0000:01:00.0  D3cold
0000:02:00.0  D3cold
0000:03:00.0  D3cold
0000:03:00.1  D3cold
```

The dGPU remained bound to `amdgpu` and Wi-Fi to `rtw89_8852ae`.

## A/B evidence

Test setup:

- HP OMEN 16-c0xxx, board `8902`, BIOS F.27.
- Ryzen 7 5800H and Radeon RX 6600M.
- Kernel `7.4.0-rc3` with the v1 series applied.
- `iommu=pt` on both sides of the test.
- Same drivers: `amdgpu` and `rtw89_8852ae`.

| Mode | Shutdown time | Initial energy | Final energy | Drain | Average power |
|---|---:|---:|---:|---:|---:|
| `PMSG_POWEROFF` | 27 h 7 min 40 s | 67.766 Wh | 67.766 Wh | 0.000 Wh | 0 mW |
| `shutdown=legacy` | 12 h 52 min 44 s | 67.766 Wh | 62.682 Wh | 5.084 Wh | ~395 mW |

The battery meter does not resolve below 1 mWh, so `0.000 Wh` means “no
measurable change”, not an absolute zero. The legacy drain projected over the
longer test would be approximately `10.7 Wh`.

## IOMMU note

On this machine, kernel `7.4-rc3` did not initialize `amdgpu` with the default
IOMMU translation mode and reported:

```text
IO_PAGE_FAULT
PSP load kdb failed
```

With `iommu=pt` the dGPU worked correctly. This is separate from the S5 drain;
keep the IOMMU configuration identical on both sides of an A/B test.

## Relation to this repository

`omen_boco_s5_quirk` is the out-of-tree workaround for kernels without the
series. If the series needs a fix, send a follow-up patch to the upstream thread
rather than maintaining a local fork. Test results with `Tested-by` are also
useful. See [`TESTING.md`](TESTING.md).
