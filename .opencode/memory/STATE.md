# STATE — Estado del proyecto

## Estado actual
- **Repositorio:** `windows-administration-tools` (IMECO) — branch `main` — remoto `Jucolmona/windows-administration-tools`.
- **Refactor completado** (el heredado `Aplicar-Politicas.ps1` quedó dividido en estructura modular):
  - `src/Invoke-ImeHardening.ps1` — orquestador: privilegios, TLS 1.2, selección de perfil, orquestación y bootstrap remoto desde GitHub.
  - `src/modules/Accounts.ps1` — `SOPORTE-IMECO` + usuario estándar por perfil, grupos por SID, carga temporal de `NTUSER.DAT`.
  - `src/modules/LocalPolicies.ps1` — políticas de usuario (registro) + directivas de seguridad local (`secedit`) + `gpupdate`.
  - `src/modules/DeviceAndDriverLock.ps1` — USB/almacenamiento removible + bloqueo de instalación de drivers, con excepciones HID/impresoras.
  - `src/modules/NetworkHosts.ps1` — bloque `hosts` idempotente + `URLBlocklist` de navegador + DoH off.
  - `src/modules/AuditAndBackup.ps1` — contexto global, logging, respaldos previos y auditoría.
- **Configuración:** `config/profiles.json` expandido (`adminAccount` + `defaults` + 5 perfiles). `config/config.json` (heredado) se conserva sin uso.
- **Tests/docs:** `tests/Validate-Project.ps1` (AST + JSON + codificación), `docs/runbook-imeco.md`.
- **Validación:** 10/10 archivos OK (sintaxis AST, JSON, codificación). 38 funciones verificadas. Prueba funcional de `Build-ImeUserPolicySet` (24 entradas) e `Import-ImeBlocklist` (0 dominios) OK.
- **`Aplicar-Politicas.ps1` (raíz):** conservado como referencia heredada; **pendiente de retirar** tras validar el refactor en producción.

## Último avance
- Turno actual: creación de módulos + orquestador + `profiles.json` + tests + runbook.
- Bugs corregidos durante la validación:
  - **Codificación:** los `.ps1` deben ser UTF-8 **con BOM** (Windows PowerShell 5.1 los lee como ANSI si no).
  - **`$var:` en string** (`"$Root\$Path: $out"`) → usar `${Path}`.
  - **Retorno de arrays:** quitar `return ,$arr` (los llamadores usan `@()`); se corrigió `Import-ImeBlocklist`.

## Próximos pasos (priorizado)
1. Probar en Windows 10 y Windows 11 Pro reales (máquina/VM): carga de `NTUSER.DAT`, `secedit`, `DisallowRun`, `DenyUnspecified`, bloque USB y `hosts`.
2. Verificar que `SOPORTE-IMECO` no quede bloqueado por las restricciones.
3. Retirar `Aplicar-Politicas.ps1` y `config/config.json` (heredados) tras validar en producción.
4. (Opcional) Implementar MLGPO/`Registry.pol` (Opción A) como alternativa a `NTUSER.DAT`.
5. (Opcional) Decidir política de contraseña del usuario estándar (hoy `-NoPassword` estilo kiosco).

## Riesgos y pendientes de prueba
- El usuario estándar se crea **sin contraseña** (`-NoPassword`); revisar si el puesto lo requiere.
- `RemovableStorageDevices` y `USBSTOR` a nivel de equipo afectan también a `SOPORTE-IMECO`; reversión documentada en el runbook.
- `DenyUnspecified` (bloqueo de instalación de dispositivos) es a nivel de máquina; las excepciones HID/impresoras deben verificarse en hardware real.
- El bootstrap remoto (`irm | iex`) descarga módulos a `C:\ProgramData\IMECO\Hardening\runtime\`; probar contra el repositorio publicado.
