# Changelog

## 0.1.0 — 2026-11-30

- Initial public release.
- Added `omen_boco_s5_quirk`, using standard PCI/ACPI power management to move
  the dGPU and bridges to `D3hot`/`D3cold` during shutdown.
- No hardcoded ACPI paths; the dGPU is found through its `_PR3` root port.
- Added DKMS, Make, and Nix build support.
- Added testing and upstream-series documentation.
- Added installation, verification, and battery-drain measurement scripts.
