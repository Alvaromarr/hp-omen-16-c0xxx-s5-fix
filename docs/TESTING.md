# Pruebas

## Objetivo

Comprobar que la dGPU y su árbol PCIe quedan sin alimentación en S5 y que el
equipo arranca correctamente después. La medida principal es el cambio de
energía de la batería durante el tiempo apagado.

## Preparación

- Kernel y configuración idénticos entre las pruebas que se comparan.
- Mismos parámetros de IOMMU.
- dGPU enlazada a `amdgpu`.
- WiFi enlazada a `rtw89_8852ae`, si se usa como comprobación adicional.
- Portátil desenchufado y batería estabilizada.
- Tiempo de apagado suficientemente largo para superar la resolución del
  medidor de batería.

Comprobación inicial:

```bash
./scripts/s5-check.sh
cat /sys/class/power_supply/BAT0/energy_now
```

## Prueba del módulo out-of-tree

```bash
./scripts/s5-record.sh before modulo
sudo poweroff
# esperar el periodo elegido y volver a encender
./scripts/s5-record.sh after modulo
```

Los archivos se guardan en `results/local/`. El script calcula:

- duración apagado,
- energía perdida,
- consumo medio.

No publiques esos archivos sin revisarlos: incluyen `cmdline`, logs y
potencialmente identificadores del equipo.

## Prueba A/B de la serie upstream

Con un kernel que incluya la serie:

1. Arrancar con el flujo nuevo y medir con etiqueta `pm-aware`.
2. Arrancar el mismo kernel con `shutdown=legacy` y medir con etiqueta
   `legacy`.

```bash
# Flujo nuevo
./scripts/s5-record.sh before pm-aware
sudo poweroff
./scripts/s5-record.sh after pm-aware

# Control legacy
./scripts/s5-record.sh before legacy
sudo poweroff
./scripts/s5-record.sh after legacy
```

## Lectura de resultados

Un resultado de `0.000 Wh` solo indica que el cambio está por debajo de la
resolución del medidor. Para periodos cortos puede ser normal incluso con un
equipo que drena. Usa apagados largos y compara tasas de consumo.

Ejemplo de resultado correcto:

```text
off_seconds=97660
drain_uwh=0
drain_wh=0.000
average_mw=0.000
```

Ejemplo de resultado con drenaje:

```text
off_seconds=46364
drain_uwh=5084000
drain_wh=5.084
average_mw=395.026
```

## Revisión posterior al arranque

```bash
./scripts/s5-check.sh
lspci -nnk -s 03:00.0
sudo dmesg | grep -iE 'omen_boco_s5_quirk|amdgpu|pstore'
```

También conviene revisar `/sys/fs/pstore` o `/var/lib/pstore` después de un
apagado sospechoso.

## Publicación de evidencias

Antes de publicar un log:

- elimina MACs, UUIDs, números de serie y rutas personales,
- conserva kernel, modelo, BIOS, parámetros relevantes y el resultado,
- indica si el resultado corresponde al módulo o a la serie upstream,
- no presentes el módulo como validación de la serie ni viceversa.
