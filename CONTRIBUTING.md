# Contribuir

Antes de abrir un issue, incluye:

- modelo y placa (`sudo dmidecode -s baseboard-product-name`),
- versión de BIOS,
- kernel (`uname -r`),
- salida de `lspci -nnk -s 03:00.0`,
- estado del módulo (`lsmod | grep omen_boco_s5_quirk`),
- mensajes relevantes de `dmesg`.

No adjuntes volcados completos de ACPI ni logs crudos sin revisar antes que no
contengan números de serie, UUIDs, MACs u otros identificadores del equipo.

Para cambios en el módulo, mantén la licencia GPL-2.0-only y explica qué
hardware y kernel se han probado.
