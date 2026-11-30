# Published results

## Upstream A/B evidence

This table comes from testing **PM: Use hibernation callbacks for system power
off** on the HP OMEN 16-c0xxx (board `8902`, BIOS F.27), kernel `7.4.0-rc3`,
with `iommu=pt` on both sides.

| Mode | Shutdown time | Initial energy | Final energy | Drain | Average power |
|---|---:|---:|---:|---:|---:|
| `PMSG_POWEROFF` | 27 h 7 min 40 s | 67.766 Wh | 67.766 Wh | 0.000 Wh | 0 mW |
| `shutdown=legacy` | 12 h 52 min 44 s | 67.766 Wh | 62.682 Wh | 5.084 Wh | ~395 mW |

In both runs the dGPU was bound to `amdgpu` and Wi-Fi to `rtw89_8852ae`. After
the new-path test, the PCIe subtree was in `D3cold` and `pstore` was empty.

## Scope

These results validate the upstream series on this hardware. They are not a
measurement of the out-of-tree `omen_boco_s5_quirk` module. To validate the
module, use `scripts/s5-record.sh` and publish a sanitized summary.

Raw logs are not included because they contain machine-specific data.
