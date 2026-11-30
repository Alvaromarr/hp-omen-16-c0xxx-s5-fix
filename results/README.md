# Resultados publicados

## Evidencia A/B de la serie upstream

Esta tabla corresponde a la serie **PM: Use hibernation callbacks for system
power off** probada en el HP OMEN 16-c0xxx (placa `8902`, BIOS F.27), con kernel
`7.4.0-rc3` y `iommu=pt` en ambos lados.

| Modo | Tiempo apagado | Energía inicial | Energía final | Drenaje | Consumo medio |
|---|---:|---:|---:|---:|---:|
| `PMSG_POWEROFF` | 27 h 7 min 40 s | 67.766 Wh | 67.766 Wh | 0.000 Wh | 0 mW |
| `shutdown=legacy` | 12 h 52 min 44 s | 67.766 Wh | 62.682 Wh | 5.084 Wh | ~395 mW |

En ambos casos la dGPU estaba enlazada a `amdgpu` y la WiFi a `rtw89_8852ae`.
Tras el arranque, la prueba nueva mostró el árbol PCIe en `D3cold` y no se
encontraron entradas en `pstore`.

## Alcance

Estos datos validan la serie upstream en este hardware. No son una medición
del módulo out-of-tree `omen_boco_s5_quirk`; para validar el módulo, usa
`scripts/s5-record.sh` y publica un resumen saneado.

Los registros crudos no se incluyen porque contienen información específica
del equipo (MACs, identificadores y logs completos).
