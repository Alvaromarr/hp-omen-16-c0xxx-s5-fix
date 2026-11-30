# Solución genérica en discusión en `linux-pm`

## Estado

A fecha **2026-11-30**, la siguiente serie está en discusión y **no está
mergeada** en mainline:

> **PM: Use hibernation callbacks for system power off**
> Mario Limonciello, v1, 2026-11-02

Mensajes canónicos:

- Cover letter:
  <https://lore.kernel.org/linux-pm/20261102-superm1-s4-at-s5-v1-0-313e0012dd39@kernel.org/>
- `[PATCH 1/2] PM: Use hibernation callbacks for system power off`:
  <https://lore.kernel.org/linux-pm/20261102-superm1-s4-at-s5-v1-1-313e0012dd39@kernel.org/>
- `[PATCH 2/2] PM: Add shutdown=legacy command line option`:
  <https://lore.kernel.org/linux-pm/20261102-superm1-s4-at-s5-v1-2-313e0012dd39@kernel.org/>
- Patchwork:
  <https://patchwork.kernel.org/project/linux-pm/cover/20261102-superm1-s4-at-s5-v1-0-313e0012dd39@kernel.org/>

La versión y el estado pueden cambiar. Los enlaces de `lore.kernel.org` son la
referencia preferida.

## Qué cambia

Durante el apagado, Linux ejecuta `device_shutdown()`. En PCI,
`pci_device_shutdown()` llama primero a `pm_runtime_resume()`, por lo que un
dispositivo suspendido en runtime puede volver a `D0` justo antes de ejecutar
el callback `->shutdown()` del driver.

La serie propone reutilizar el flujo de callbacks de hibernación para
`SYSTEM_POWER_OFF`:

```text
dpm_suspend_start(PMSG_POWEROFF)
dpm_suspend_end(PMSG_POWEROFF)
```

Si funciona, no se ejecuta `device_shutdown()` y los dispositivos permanecen
en el estado de baja energía alcanzado por los callbacks `->poweroff*()`.

El segundo parche añade `shutdown=legacy` para restaurar el camino antiguo si
algún equipo tiene problemas.

## Por qué arregla este portátil

El flujo `PMSG_POWEROFF` coloca la dGPU y sus puentes en `D3cold` antes de que
la plataforma entre en S5. Eso permite que se ejecute la lógica ACPI asociada a
`_PR3`/`M237` y que el raíl de la dGPU quede realmente apagado.

En el equipo de prueba, tras el siguiente arranque:

```text
0000:00:01.1  D3cold
0000:01:00.0  D3cold
0000:02:00.0  D3cold
0000:03:00.0  D3cold
0000:03:00.1  D3cold
```

La dGPU seguía enlazada a `amdgpu` y la WiFi a `rtw89_8852ae`.

## Evidencia A/B

Equipo:

- HP OMEN 16-c0xxx, placa `8902`, BIOS F.27.
- Ryzen 7 5800H + Radeon RX 6600M.
- Kernel `7.4.0-rc3` con la serie v1 aplicada.
- `iommu=pt` en ambos lados de la prueba.
- Mismos drivers cargados: `amdgpu` y `rtw89_8852ae`.

| Modo | Tiempo apagado | Energía inicial | Energía final | Drenaje | Consumo medio |
|---|---:|---:|---:|---:|---:|
| `PMSG_POWEROFF` (nuevo) | 27 h 7 min 40 s | 67.766 Wh | 67.766 Wh | 0.000 Wh | 0 mW |
| `shutdown=legacy` | 12 h 52 min 44 s | 67.766 Wh | 62.682 Wh | 5.084 Wh | ~395 mW |

El medidor de batería no resuelve por debajo de 1 mWh, así que `0.000 Wh`
significa “sin cambio apreciable”, no una medida de precisión absoluta.

La proyección del consumo legacy durante el tiempo de la prueba nueva sería de
aproximadamente `10.7 Wh`.

## Nota sobre IOMMU

En este equipo, el kernel `7.4-rc3` no inicializaba `amdgpu` con el modo de
traducción IOMMU por defecto. Aparecían:

```text
IO_PAGE_FAULT
PSP load kdb failed
```

Con `iommu=pt` la dGPU funcionaba correctamente. Este es un problema distinto
del drenaje en S5 y no debe mezclarse con el resultado del apagado. En una
prueba A/B hay que mantener el mismo ajuste de IOMMU en ambos lados.

## Relación con este repositorio

- La serie upstream es la solución preferida a largo plazo.
- `omen_boco_s5_quirk` es el workaround para kernels que no la incluyen.
- No se debe mantener una “variante local” de la serie upstream: si hace falta
  corregir algo, lo correcto es enviar un parche adicional al hilo, manteniendo
  la autoría y el `Signed-off-by` de los autores originales.
- Una contribución muy valiosa es enviar un `Tested-by` con datos concretos y
  reproducibles, tal como se describe en [`TESTING.md`](TESTING.md).

## Procedimiento de prueba

1. Compilar un kernel con la serie aplicada.
2. Arrancar con el flujo nuevo.
3. Medir el drenaje durante un apagado prolongado.
4. Arrancar el mismo kernel con `shutdown=legacy`.
5. Repetir la medida en condiciones equivalentes.
6. Revisar `pstore`, los drivers y el estado PCIe tras el arranque.
7. Enviar los resultados al hilo upstream con el `Tested-by` correspondiente.
