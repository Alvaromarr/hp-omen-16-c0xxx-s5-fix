# HP OMEN 16-c0xxx — S5 battery drain fix

An out-of-tree Linux kernel module that properly powers down the AMD discrete
GPU and its PCIe subtree when the laptop is shut down, preventing battery
drain while the system remains in **S5 (powered off)**.

## Status

- **Fix provided here:** an out-of-tree workaround for kernels that do not yet
  include a generic solution.
- **Upstream path:** a patch series is currently being discussed on `linux-pm`
  and also fixes this problem. As of **2026-11-30**, it has **not been merged**.
- **Future:** once the generic solution lands in mainline, this module will no
  longer be necessary and should be retired.

Tested hardware:

| Field | Value |
|---|---|
| Laptop | HP OMEN 16-c0xxx (AMD Advantage) |
| Motherboard | `8902` |
| Tested BIOS | F.27 |
| CPU | AMD Ryzen 7 5800H |
| dGPU | AMD Radeon RX 6600M, `1002:73ff`, `03:00.0` |
| Tested Wi-Fi | `rtw89_8852ae`, `05:00.0` |

The module uses a DMI check so it does not load on other machines. For
development, it can be forced with `force=1`, but this is not recommended.

## Root cause

On this motherboard, the dGPU is connected through:

```text
\_SB.PCI0.GPP0 (00:01.1)
└── SWUS (01:00.0)
    └── SWDS (02:00.0)
        ├── 03:00.0  Radeon RX 6600M
        └── 03:00.1  HDMI audio
```

All three bridges share the ACPI `PowerResource (M237)` through `_PR0`, `_PR2`,
and `_PR3`. `GPP0.M237._OFF()` runs `M241(Zero)`, which:

1. Notifies the SMU through `\_SB.ALIB(0x0C, ...)`.
2. Disables the PCIe link through `\_SB.ALIB(0x06, ...)` and `M023(...)`.
3. Sets `EC0.GFXT = 0`.
4. Cuts the dGPU power rail and asserts its reset GPIOs (`0x44` and `0x55`).

During a normal shutdown, `pci_device_shutdown()` calls
`pm_runtime_resume()`, bringing the dGPU back to `D0`. After that,
`amdgpu_pci_shutdown()` suspends IP blocks but does not return the PCIe subtree
to `D3cold`. In addition, the `_PTS(5)` method on BIOS `8902` does not invoke
`M237._OFF()`. As a result, the GPU and its bridges may remain powered in S5.

## What this module does

The module follows the standard Linux PCI/ACPI power-management model and does
not hardcode ACPI paths such as `\_SB.PCI0.GPP0` or `M237._OFF`.

At load time it verifies the DMI match and locates the discrete AMD GPU whose
PCIe root port advertises `_PR3` support through `pci_pr3_present()`.

It registers a `SYS_OFF_MODE_POWER_OFF_PREPARE` handler at load time with
priority `SYS_OFF_PRIO_FIRMWARE + 1`, so during system power-off it runs:

1. After `device_shutdown()` and `amdgpu_pci_shutdown()`.
2. Before `acpi_power_off_prepare()` and `_PTS(5)`.

The handler then:

1. Walks the root-port subtree from the endpoints up to the root bridge.
2. Disables wakeups on every device in the subtree.
3. Transitions the endpoints to `D3hot`.
4. Transitions the bridges to `D3cold`.
5. Relies on the standard ACPI D3cold path for the root port and its `_PR3`
   power resource, which executes `M237._OFF()` on this platform.

## In-kernel solution under discussion

Mario Limonciello posted the following series on `linux-pm`:

> **PM: Use hibernation callbacks for system power off**
> v1, 2026-11-02

The series reuses the hibernation callbacks for system power-off
(`PMSG_POWEROFF`) instead of relying on `device_shutdown()`, which resumes
devices to `D0`. It also adds `shutdown=legacy` as an escape hatch.

Canonical links:

- Cover letter:
  <https://lore.kernel.org/linux-pm/20261102-superm1-s4-at-s5-v1-0-313e0012dd39@kernel.org/>
- Patch 1/2:
  <https://lore.kernel.org/linux-pm/20261102-superm1-s4-at-s5-v1-1-313e0012dd39@kernel.org/>
- Patch 2/2:
  <https://lore.kernel.org/linux-pm/20261102-superm1-s4-at-s5-v1-2-313e0012dd39@kernel.org/>
- Patchwork:
  <https://patchwork.kernel.org/project/linux-pm/cover/20261102-superm1-s4-at-s5-v1-0-313e0012dd39@kernel.org/>

On this machine, the series also leaves the dGPU in `D3cold` and eliminates
the drain. The A/B comparison is documented in
[`docs/upstream-pm-aware.md`](docs/upstream-pm-aware.md) and
[`results/README.md`](results/README.md).

If the series is merged into mainline:

```bash
sudo ./scripts/uninstall-dkms.sh
```

Also remove `omen_boco_s5_quirk` from `boot.kernelModules` on NixOS.

## Installation

### DKMS (recommended on traditional distributions)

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
git clone https://github.com/YOUR_USERNAME/omen-s5-fix.git
cd omen-s5-fix
sudo ./scripts/install-dkms.sh
```

The script copies the sources to `/usr/src/omen-s5-fix-0.1.0`, registers the
module with DKMS, builds it, and attempts to load it with `modprobe`.

### NixOS

With flakes:

```nix
{
  inputs.omen-s5-fix.url = "github:YOUR_USERNAME/omen-s5-fix";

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

The package can also be used directly:

```nix
{ config, ... }: {
  boot.extraModulePackages = [
    (config.boot.kernelPackages.callPackage ./omen-s5-fix/nix/package.nix { })
  ];
  boot.kernelModules = [ "omen_boco_s5_quirk" ];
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

The load log should report the selected root port. During power-off, the module
logs `S5 prepare start` and `S5 prepare done`, including the root port PCI and
ACPI power states. The dGPU driver must still be `amdgpu`.

## Battery drain test

`scripts/s5-record.sh` captures a snapshot of battery status, PCIe state,
drivers, and logs. Generated snapshots are stored in `results/local/`, which is
ignored by Git.

Basic workflow:

```bash
# Before shutting down, with the laptop unplugged
./scripts/s5-record.sh before my-test

# Power off and wait for the desired period
sudo poweroff

# After booting again
./scripts/s5-record.sh after my-test
```

The script calculates duration, battery drain, and average power draw when
both snapshots are available. For a rigorous comparison, keep the same kernel,
IOMMU configuration, and loaded drivers.

### IOMMU note

On the test machine, kernel 7.4-rc3 required `iommu=pt` for `amdgpu` to
initialize the dGPU correctly. With the default translation mode, it reported
`IO_PAGE_FAULT` followed by `PSP load kdb failed`. This is a separate issue from
the S5 drain and must remain identical on both sides of an A/B test.

## Limitations and safety

- The module is intended for HP motherboard `8902`.
- Do not force it on other hardware without reviewing the ACPI tree.
- It changes PCIe device power states during shutdown; use it at your own risk.
- The module is not signed. With Secure Boot enabled, your distribution may
  require signing the module or using MOK.
- The module is not intended for `reboot`, `kexec`, or suspend; it only acts on
  `SYSTEM_POWER_OFF`.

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

## Repository layout

```text
.
├── README.md
├── LICENSE
├── Makefile
├── dkms.conf
├── omen_boco_s5_quirk.c
├── nix/package.nix
├── flake.nix
├── docs/
│   ├── TESTING.md
│   └── upstream-pm-aware.md
├── results/README.md
└── scripts/
    ├── install-dkms.sh
    ├── uninstall-dkms.sh
    ├── s5-check.sh
    └── s5-record.sh
```

## Publishing to GitHub

From the repository directory:

```bash
git init -b main
git add .
git commit -m "Initial import: HP OMEN 16-c0xxx S5 dGPU fix"
git remote add origin git@github.com:YOUR_USERNAME/omen-s5-fix.git
git push -u origin main
```

Before publishing, replace `YOUR_USERNAME` in the README and verify that there
are no personal paths or logs containing machine identifiers.

## License and credits

The code in this repository is distributed under **GPL-2.0-only**, the same
license as the Linux kernel. See [`LICENSE`](LICENSE).

The upstream series belongs to its authors and must retain its original
attribution. This repository does not include a copy of those patches; it links
to the canonical `lore.kernel.org` messages.
