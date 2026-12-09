---
name: local-accounts-and-profiles
description: Gestiona la creación y estandarización de la cuenta administrativa local SOPORTE y de los usuarios estándar según su perfil operativo (call center, admisiones, consultorios y personal administrativo.), aplicando políticas locales específicas por usuario en Windows 10 y Windows 11 Pro sin Active Directory.
---

# Skill: Cuentas Locales y Perfiles Operativos (`local-accounts-and-profiles`)

## Propósito
Estandarizar la creación, configuración y aislamiento de cuentas locales en equipos Windows 10 y Windows 11 Pro sin Active Directory para cualquier organización, asegurando que todos los equipos cuenten con el administrador `SOPORTE` y un usuario estándar configurado estrictamente según el rol seleccionado al ejecutar la herramienta.

## Cuándo usar esta Skill
- Al implementar o modificar `src/modules/Accounts.ps1` o el flujo de selección de roles en `src/Invoke-ImeHardening.ps1`.
- Al editar `config/profiles.json` para agregar, modificar o auditar perfiles de puestos de trabajo (ej. `agendamiento`, `call-center`, `estandar-restringido`).
- Al aplicar directivas de usuario local (`MMC` / MLGPO / `NTUSER.DAT`) específicamente sobre el usuario estándar sin afectar a `SOPORTE`.

## Reglas y Estándares Obligatorios

### 1. Cuenta Administrativa Local (nombre configurable)
- **Nombre configurable:** El nombre del administrador se define al ejecutar la herramienta (parámetro `-AdminUserName` o `adminAccount.username` en `config/profiles.json`; por defecto `SOPORTE`).
- **Privilegios y pertenencia a grupos:**
  - Debe pertenecer al grupo local de administradores (`Administrators` / `Administradores`, resuelto siempre mediante el SID bien conocido `S-1-5-32-544` para evitar fallos por idioma del sistema operativo entre Windows en español e inglés).
  - La cuenta debe estar habilitada (`Enabled = $true`) y configurada con `PasswordNeverExpires = $true` (si cumple la política local) para evitar bloqueos operativos de soporte.
- **Manejo seguro de credenciales:**
  - **Prohibido** almacenar la contraseña en texto plano dentro del repositorio, scripts o `config/profiles.json`.
  - Al ejecutar el script, obtener la contraseña mediante `Read-Host -AsSecureString` (con confirmación) o desde una variable de entorno temporal en memoria (`$env:ADMIN_PASS`), limpiándola al finalizar.
- **Protección contra auto-bloqueo:**
  - Validar que `SOPORTE` exista, esté activo y pertenezca a `S-1-5-32-544` **antes** de deshabilitar la cuenta `Administrator`/`Administrador` integrada o restringir cualquier otro usuario, tambien captura la excepción de que la cuenta de administrador este deshabilitada.

### 2. Creación y Aislamiento del Usuario Estándar
- **Nombre y rol dinámico:**
  - Permitir seleccionar el perfil operativo desde `config/profiles.json` (mediante menú interactivo o parámetro `-ProfileName` para ejecución desatendida) y definir o validar el nombre del usuario estándar del puesto (ej. `Agendamiento`, `CallCenter`, o nombre específico del puesto).
- **Privilegios mínimos:**
  - El usuario estándar debe pertenecer **únicamente** al grupo local de usuarios estándar (`Users` / `Usuarios`, resuelto por SID `S-1-5-32-545`).
  - Verificar explícitamente que el usuario estándar **no** pertenezca a `S-1-5-32-544` (Administradores) ni a grupos con privilegios elevados (`Remote Desktop Users`, `Power Users`, `Backup Operators`, etc.).

### 3. Aplicación de Directivas Locales Específicas por Usuario (Sin AD)
En entornos *workgroup* (sin Active Directory), existen dos escenarios reales al crear un usuario estándar desde PowerShell: el usuario **aún no ha iniciado sesión por primera vez** (no tiene carpeta en `C:\Users\<usuario>` ni `NTUSER.DAT`) o **ya tiene perfil creado**. El módulo debe soportar ambos:
- **Opción A — Directivas de Grupo Local Múltiples (MLGPO / `LGPO.exe`):**
  - En Windows 10/11 Pro, las directivas de usuario específicas (equivalentes a agregar el complemento *Directiva de grupo* orientado a un usuario específico en `mmc`) se almacenan en `C:\Windows\System32\GroupPolicyUsers\<SID-del-usuario>\User\Registry.pol`.
  - Si se utiliza `LGPO.exe` o generación estructurada de `Registry.pol` por `<SID>`, las directivas aplican exclusivamente a ese usuario estándar sin afectar a `SOPORTE`.
- **Opción B — Carga temporal de `NTUSER.DAT` (`reg load`):**
  - Si el perfil del usuario ya existe en `C:\Users\<usuario>\NTUSER.DAT`, cargar su colmena temporalmente en `HKU\TempUserHive`, escribir las claves bajo `Software\Microsoft\Windows\CurrentVersion\Policies\...`, ejecutar `[GC]::Collect()` y descargar la colmena con `reg unload` de forma garantizada (`try / finally`).
  - Si el perfil aún no existe porque el usuario nunca ha iniciado sesión, aplicar las políticas base en `C:\Users\Default\NTUSER.DAT` (cuando el equipo sea de uso dedicado) **o** inicializar el perfil/aplicar vía `GroupPolicyUsers\<SID>` para que entren en vigor desde el primer inicio de sesión.

### 4. Esquema de `config/profiles.json`
Todo perfil definido en `config/profiles.json` debe seguir una estructura declarativa clara:
- `id`: identificador técnico sin espacios (ej. `call-center`, `agendamiento`).
- `displayName`: nombre legible para el menú de selección.
- `defaultUsername`: nombre de usuario estándar sugerido (editable en tiempo de ejecución).
- `policies`: diccionario con las restricciones activas para ese rol (`blockControlPanel`, `blockThemesAndWallpaper`, `blockAdminTools`, `blockCmdAndPowerShell`, `blockRegistryTools`, `blockUsbStorage`, `blockDriverInstall`, `applyHostsBlocklist`).
- `allowedApps`: lista de aplicaciones/rutas permitidas (ej. navegador corporativo y cliente/acceso directo del ERP) para validación y accesos directos en escritorio.

### 5. Auditoría e Idempotencia
- Si `SOPORTE` o el usuario estándar ya existen, el script no debe fallar: debe actualizar su pertenencia a grupos, contraseña (si se indicó) y reaplicar limpiamente las políticas del perfil seleccionado.
- Registrar en el log local (`C:\ProgramData\WindowsHardening\logs\`) el usuario creado/actualizado, su SID, el perfil aplicado y el resultado de la verificación de grupos.