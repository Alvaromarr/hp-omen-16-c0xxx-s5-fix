# Changelog

## 0.1.0 — 2026-11-30

- Primera versión pública del repositorio.
- Módulo `omen_boco_s5_quirk` basado en el modelo estándar PCI/ACPI para
  transicionar la dGPU y sus puentes a `D3hot`/`D3cold` durante el apagado.
- Sin rutas ACPI hardcodeadas: localiza la dGPU a través de su root port con
  soporte `_PR3`.
- Soporte de compilación con DKMS, Make y Nix.
- Documentación de la causa raíz y de la serie upstream en discusión.
- Scripts de instalación, comprobación y medición del drenaje.
