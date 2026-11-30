# HP OMEN 16-c0xxx — S5 battery drain fix

An out-of-tree Linux kernel module that powers down the AMD discrete GPU and
its PCIe subtree when the laptop is shut down. This prevents battery drain
while the system remains in **S5 (powered off)**.

## Status

This module is a workaround for kernels that do not yet include a generic
upstream fix. A patch series that also resolves the issue is currently under
discussion on `linux-pm`; as of **2026-11-30**, it has not been merged.

The module uses a DMI check and only loads on HP motherboard `8902`. It can be
forced with `force=1` for development, but this is not recommended.

## Tested hardware

| Field | Value |
|---|---|
| Laptop | HP OMEN 16-c0xxx (AMD Advantage) |
| Motherboard | `8902` |
| Tested BIOS | F.27 |
| CPU | AMD Ryzen 7 5800H |
| dGPU | AMD Radeon RX 6600M, `1002:73ff`, `03:00.0` |
| Tested Wi-Fi | `rtw89_8852ae`, `05:00.0` |

## Root cause

The dGPU is connected through this PCIe hierarchy:

```text
\_SB.PCI0.GPP0 (00:01.1)
└── SWUS (01:00.0)
    └── SWDS (02:00.0)
        ├── 03:00.0  Radeon RX 6600M
        └── 03:00.1  HDMI audio
```

The bridges share the ACPI power resource `M237` through `_PR0`, `_PR2`, and
`_PR3`. During shutdown, `pci_device_shutdown()` resumes the devices to `D0`,
while `amdgpu_pci_shutdown()` does not return the PCIe subtree to `D3cold`.
Because `_PTS(5)` on BIOS `8902` does not invoke `M237._OFF()`, the GPU and its
bridges can remain powered in S5.

## How it works

The module uses standard PCI/ACPI power management and does not hardcode ACPI
paths such as `\_SB.PCI0.GPP0` or `M237._OFF`.

At load time it verifies the DMI match and finds the discrete AMD GPU whose
PCIe root port supports `_PR3` through `pci_pr3_present()`. It registers a
`SYS_OFF_MODE_POWER_OFF_PREPARE` handler with priority
`SYS_OFF_PRIO_FIRMWARE + 1`, so the handler runs after `device_shutdown()` and
before `acpi_power_off_prepare()`.

During power-off it walks the root-port subtree bottom-up, disables wakeups,
puts the endpoints in `D3hot`, and puts the bridges in `D3cold`. The standard
ACPI D3cold path then runs the root port's `_PR3` power resource, which executes
`M237._OFF()` on this platform.

## Upstream fix under discussion

Mario Limonciello posted this series on `linux-pm`:

> **PM: Use hibernation callbacks for system power off**
> v1, 2026-11-02

The series reuses the hibernation callbacks for system power-off
(`PMSG_POWEROFF`) instead of depending on `device_shutdown()`, which resumes
devices to `D0`. It also adds `shutdown=legacy` as an escape hatch.

- Cover letter:
  <https://lore.kernel.org/linux-pm/20261102-superm1-s4-at-s5-v1-0-313e0012dd39@kernel.org/>
- Patchwork:
  <https://patchwork.kernel.org/project/linux-pm/cover/20261102-superm1-s4-at-s5-v1-0-313e0012dd39@kernel.org/>

On this machine, the series also leaves the dGPU in `D3cold` and eliminates
the drain. See [`docs/upstream-pm-aware.md`](docs/upstream-pm-aware.md) and
[`results/README.md`](results/README.md).

If the series is merged into mainline, remove this module with
`sudo ./scripts/uninstall-dkms.sh` and remove `omen_boco_s5_quirk` from
`boot.kernelModules` on NixOS.

## Installation

### DKMS

Requirements:

- `dkms`
- kernel headers for the running kernel
- `make` and a C compiler

Debian/Ubuntu:

```bash
sudo apt install dkms build-essential "linux-headers-$(uname -r)"
```

Fedora:

```bash
sudo dnf install dkms kernel-devel gcc make
```

Clone the repository and run:

```bash
git clone https://github.com/Alvaromarr/hp-omen-16-c0xxx-s5-fix.git
cd hp-omen-16-c0xxx-s5-fix
sudo ./scripts/install-dkms.sh
```

The script copies the sources to `/usr/src/omen-s5-fix-0.1.0`, registers the
module with DKMS, builds it, and loads it with `modprobe`.

### NixOS

With flakes:

```nix
{
  inputs.omen-s5-fix.url = "github:Alvaromarr/hp-omen-16-c0xxx-s5-fix";

  outputs = { self, nixpkgs, omen-s5-fix, ... }: {
    nixosConfigurations.my-laptop = nixpkgs.lib.nixosSystem {
      modules = [
        ./configuration.nix
        omen-s5-fix.nixosModules.default
      ];
    };
  };
}
```

Build the package manually:

```bash
nix build .#
```

### Manual build

```bash
make
sudo make install
sudo depmod -a
sudo modprobe omen_boco_s5_quirk
```

## Verification

```bash
lsmod | grep omen_boco_s5_quirk
sudo dmesg | grep -i omen_boco_s5_quirk
lspci -nnk -s 03:00.0
./scripts/s5-check.sh
```

The load log should report the selected root port. During power-off the module
logs `S5 prepare start` and `S5 prepare done`, including the root port PCI and
ACPI power states. The dGPU driver must still be `amdgpu`.

## Battery drain test

`scripts/s5-record.sh` captures battery status, PCIe state, drivers, and logs.
Generated snapshots are stored in `results/local/`, which is ignored by Git.

```bash
# Before shutting down, with the laptop unplugged
./scripts/s5-record.sh before my-test

# Power off and wait for the desired period
sudo poweroff

# After booting again
./scripts/s5-record.sh after my-test
```

The script calculates shutdown duration, battery drain, and average power draw.
For a meaningful comparison, keep the kernel, IOMMU configuration, and loaded
drivers identical.

### IOMMU note

On the test machine, kernel 7.4-rc3 required `iommu=pt` for `amdgpu` to
initialize the dGPU correctly. With the default translation mode it reported
`IO_PAGE_FAULT` followed by `PSP load kdb failed`. This is separate from the S5
drain and must remain identical on both sides of an A/B test.

## Limitations

- Intended only for HP motherboard `8902`.
- Do not force it on other hardware without reviewing the ACPI tree.
- It changes PCIe power states during shutdown; use it at your own risk.
- The module is unsigned. Secure Boot may require signing it or using MOK.
- It only acts on `SYSTEM_POWER_OFF`, not `reboot`, `kexec`, or suspend.

## Uninstallation

DKMS:

```bash
sudo ./scripts/uninstall-dkms.sh
```

Manual:

```bash
sudo modprobe -r omen_boco_s5_quirk
sudo make uninstall
sudo depmod -a
```

## License

This project is distributed under **GPL-2.0-only**. See [`LICENSE`](LICENSE).
The upstream series remains the work of its original authors.
