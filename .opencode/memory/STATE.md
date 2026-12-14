# STATE — Estado del proyecto

## Estado actual
- **Repositorio:** `windows-administration-tools` — branch `main` — remoto `Jucolmona/windows-administration-tools`.
- **Herramienta genérica** (sin branding corporativo): administrador local con **nombre configurable** (`-AdminUserName` o `adminAccount.username` en `profiles.json`; por defecto `SOPORTE`).
- **Refactor completado** en estructura modular:
  - `src/Invoke-ImeHardening.ps1` — orquestador: privilegios, TLS 1.2, selección de perfil, orquestación y bootstrap remoto desde GitHub.
  - `src/modules/Accounts.ps1` — administrador local (nombre configurable) + usuario estándar por perfil, grupos por SID, carga de `NTUSER.DAT`.
  - `src/modules/LocalPolicies.ps1` — políticas de usuario (registro) + directivas de seguridad local (`secedit`) + `gpupdate`.
  - `src/modules/DeviceAndDriverLock.ps1` — USB/almacenamiento removible + bloqueo de instalación de drivers, con excepciones HID/impresoras.
  - `src/modules/NetworkHosts.ps1` — bloque `hosts` idempotente + `URLBlocklist` + DoH off.
  - `src/modules/AuditAndBackup.ps1` — contexto global, logging, respaldos previos y auditoría.
- **Configuración:** `config/profiles.json` (`adminAccount` + `defaults` + 3 perfiles genéricos) y `config/sites-blocklist.txt` (ejemplo). Lista de sitios configurable (`-BlocklistPath` / `blocklistFile` / menú).
- **Retirado a `legacy/`:** `Aplicar-Politicas.ps1` y `config/config.json` (heredados; ya no se usan).
- **Tests/docs:** `tests/Validate-Project.ps1` (AST + JSON + codificación), `docs/runbook.md`, `README.md`.
- **Validación:** 9/9 archivos OK (AST/JSON/codificación); 38 funciones; prueba funcional del administrador configurable OK.

## Último avance
- Turno actual (5ª intervención):
  - Perfiles genéricos: 5 específicos → 3 por nivel de restricción (`restringido`, `operativo`, `oficina`), editables en `profiles.json`.
  - Lista de sitios configurable: `Resolve-ImeBlocklistPath` (`-BlocklistPath` → `blocklistFile` del perfil → menú → `defaults.blocklistFile`). `sites-blocklist.txt` queda como ejemplo.
  - README: sección "Personalización".
- Intervención previa (4ª): corrección de `irm | iex` (entry point ASCII sin BOM) y README de simulación.
- Bugs previos corregidos: codificación UTF-8 con BOM (módulos); `$var:` en string; retorno de arrays.

## Próximos pasos (priorizado)
1. Probar en Windows 10 y Windows 11 Pro reales (máquina/VM): carga de `NTUSER.DAT`, `secedit`, `DisallowRun`, `DenyUnspecified`, bloque USB y `hosts`.
2. Verificar que el administrador local no quede bloqueado por las restricciones.
3. (Opcional) Implementar MLGPO/`Registry.pol` (Opción A) como alternativa a `NTUSER.DAT`.
4. (Opcional) Decidir política de contraseña del usuario estándar (hoy `-NoPassword` estilo kiosco).
5. (Opcional) Renombrar el prefijo interno `Ime` / `Invoke-ImeHardening.ps1` si se desea eliminar por completo la huella de marca.

## Riesgos y pendientes de prueba
- El usuario estándar se crea **sin contraseña** (`-NoPassword`); revisar si el puesto lo requiere.
- `RemovableStorageDevices` y `USBSTOR` a nivel de equipo afectan también al administrador; reversión documentada en el runbook.
- `DenyUnspecified` (bloqueo de instalación de dispositivos) es a nivel de máquina; excepciones HID/impresoras por verificar en hardware real.
- El bootstrap remoto (`irm | iex`) descarga módulos a `C:\ProgramData\WindowsHardening\runtime\`; probar contra el repositorio publicado.
- Skills y memoria conservan el prefijo interno `Ime`; verificar coherencia si se renombra en el futuro.
