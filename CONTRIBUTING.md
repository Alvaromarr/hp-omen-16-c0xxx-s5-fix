# Contributing

Before opening an issue, include:

- laptop model and motherboard (`sudo dmidecode -s baseboard-product-name`),
- BIOS version,
- kernel version (`uname -r`),
- output of `lspci -nnk -s 03:00.0`,
- module state (`lsmod | grep omen_boco_s5_quirk`),
- relevant `dmesg` messages.

Do not attach full ACPI dumps or raw logs without removing serial numbers,
UUIDs, MAC addresses, and other machine identifiers.

Keep the GPL-2.0-only license for module changes and describe the hardware and
kernel used for testing.
