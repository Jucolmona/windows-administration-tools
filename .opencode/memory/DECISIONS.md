# DECISIONS — Decisiones técnicas cerradas

## D-001 · Nombre fijo del administrador local: `SOPORTE` *(reemplazada por D-011)*
- **Decisión:** estandarizar el administrador local con el nombre exacto `SOPORTE` (no el genérico `SOPORTE-COMPANY` que figuraba en `AGENTS.md`).
- **Contexto/Motivo:** coherencia con `config/profiles.json` (`adminAccount.username`) y con las skills `local-accounts-and-profiles` y `windows-local-gpo-hardening`.
- **Impacto/Alternativa descartada:** se descartó mantener un nombre libre digitado; se requiere nombre fijo + contraseña segura en memoria (nunca en repo).

## D-002 · Resolución de grupos por SID bien conocido (idioma agnóstico)
- **Decisión:** usar `S-1-5-32-544` (Administradores) y `S-1-5-32-545` (Usuarios) en lugar de los nombres localizados `Administradores`/`Administrators`.
- **Contexto/Motivo:** evita fallos por idioma entre Windows en español e inglés.
- **Impacto/Alternativa descartada:** ya lo hacía `Aplicar-Politicas.ps1`; se mantiene y formaliza como estándar para `Accounts.ps1`.

## D-003 · Migración de configuración: preservar `config/config.json` y converger a `profiles.json`
- **Decisión:** en el turno actual solo se migran los archivos (git mv) sin tocar el código. El esquema plano de `config.json` se conserva temporalmente y será **absorbido** por `config/profiles.json` en el refactor.
- **Contexto/Motivo:** `profiles.json` ya contiene `adminAccount` + perfiles con `policies`; el `config.json` heredado es redundante.
- **Impacto/Alternativa descartada:** se descartó editar `Aplicar-Politicas.ps1` en este turno (orden estricto del usuario).

## D-004 · Estructura modular objetivo (5 módulos + orquestador)
- **Decisión:** separar el script heredado en:
  - `Accounts.ps1` (SOPORTE + usuario estándar por perfil, grupos por SID, carga de `NTUSER.DAT`/MLGPO)
  - `LocalPolicies.ps1` (directivas de seguridad local, políticas de usuario vía registro, `gpupdate`)
  - `DeviceAndDriverLock.ps1` (USB/almacenamiento removible, instalación de drivers, herramientas administrativas)
  - `NetworkHosts.ps1` (bloque `hosts` idempotente, URLBlocklist de navegador, DoH off)
  - `AuditAndBackup.ps1` (respaldo previo, log, modo auditoría, reversión)
  - `Invoke-ImeHardening.ps1` (orquestación, verificación de privilegios, TLS 1.2, menú/parámetros)
- **Contexto/Motivo:** mantener cohesión por dominio y permitir ejecución remota por módulos descargables.
- **Impacto/Alternativa descartada:** se descartó seguir manteniendo un único script monolítico.

## D-005 · Aplicación de políticas de usuario en workgroup (sin AD)
- **Decisión:** priorizar carga temporal de `NTUSER.DAT` (`reg load`/`reg unload` con `try/finally`) como base, y añadir soporte MLGPO/`Registry.pol` por `<SID>` (`GroupPolicyUsers\<SID>`) y `C:\Users\Default\NTUSER.DAT` para perfiles aún no creados.
- **Contexto/Motivo:** es la forma real de aplicar políticas por usuario específico sin afectar a `SOPORTE`.
- **Impacto/Alternativa descartada:** se descarta aplicar solo a `HKLM` (afectaría a todos los usuarios).

## D-006 · Codificación UTF-8 con BOM en los `.ps1`
- **Decisión:** guardar todos los `.ps1` como UTF-8 **con BOM** y validarlo en `tests/Validate-Project.ps1`.
- **Contexto/Motivo:** Windows PowerShell 5.1 lee los `.ps1` sin BOM como ANSI (Windows-1252), corrompiendo acentos y rompiendo el parser.
- **Impacto/Alternativa descartada:** se descartó ASCII-only (pierde acentos en mensajes) y ANSI (menos portable).

## D-007 · Convención de retorno de arrays
- **Decisión:** las funciones devuelven arrays sin `return ,$arr`; los llamadores envuelven con `@(...)`.
- **Contexto/Motivo:** `return ,$arr` + `@(...)` duplica el envoltorio y genera un elemento vacío fantasma.
- **Impacto/Alternativa descartada:** se corrigió `Import-ImeBlocklist` (antes devolvía 1 dominio vacío).

## D-008 · Bloqueo USB a nivel de equipo
- **Decisión:** bloquear almacenamiento removible vía `HKLM\...\RemovableStorageDevices` (Deny_All/Read/Write) y `USBSTOR Start=4` opcional (`defaults.disableUsbStorDriver`).
- **Contexto/Motivo:** la skill `windows-local-gpo-hardening` indica ámbito de equipo para USB/dispositivos.
- **Impacto/Alternativa descartada:** afecta a `SOPORTE`; reversión documentada en el runbook.

## D-009 · Usuario estándar sin contraseña (kiosco)
- **Decisión:** mantener `-NoPassword` (comportamiento heredado) para puestos kiosco, registrando AVISO.
- **Contexto/Motivo:** compatible con el flujo operativo de call center/agendamiento.
- **Impacto/Alternativa descartada:** riesgo de seguridad documentado; se puede endurecer en un turno futuro.

## D-010 · NTUSER.DAT como mecanismo principal de políticas de usuario
- **Decisión:** aplicar políticas de usuario montando `NTUSER.DAT` (`reg load`/`unload`) con creación de perfil automática (`CreateProfile`); MLGPO/`Registry.pol` queda diferido.
- **Contexto/Motivo:** la creación de perfil bajo demanda cubre el caso "usuario sin perfil previo".
- **Impacto/Alternativa descartada:** MLGPO (Opción A de la skill) se evaluará como alternativa.

## D-011 · Nombre de administrador configurable en tiempo de ejecución
- **Decisión:** el nombre del administrador local se define al ejecutar: parámetro `-AdminUserName`, o `adminAccount.username` en `config/profiles.json` (por defecto `SOPORTE`), o pregunta interactiva.
- **Contexto/Motivo:** petición del usuario: la herramienta debe ser genérica y permitir elegir el nombre del administrador en cada despliegue (no fijar un nombre de empresa).
- **Impacto/Alternativa descartada:** reemplaza D-001 (nombre fijo). Se añadió `Resolve-ImeAdminUserName` y `-AdminUserName` al orquestador; `Initialize-ImeAdminAccount` recibe el nombre por parámetro.

## D-012 · Desmarca de branding corporativo ("IMECO") hacia un nombre genérico
- **Decisión:** quitar la referencia "IMECO" de README, docs, config y literales visibles (ruta de datos, variable de entorno, marcadores de `hosts`, mensajes). Se conserva el prefijo interno de código `Ime` y el nombre `Invoke-ImeHardening.ps1`.
- **Contexto/Motivo:** petición del usuario: la herramienta no debe presentarse como "para IMECO"; debe ser reutilizable.
- **Impacto/Alternativa descartada:** renombrados `C:\ProgramData\IMECO\Hardening` → `C:\ProgramData\WindowsHardening`, `$env:IMECO_ADMIN_PASS` → `$env:ADMIN_PASS`, `IMECO-BLOCKLIST` → `HARDENING-BLOCKLIST`. Se descartó renombrar el prefijo `Ime` (refactor amplio no solicitado).

## D-013 · Retiro de archivos heredados a `legacy/`
- **Decisión:** mover `Aplicar-Politicas.ps1` y `config/config.json` a `legacy/` (ya no se usan; el refactor los sustituye).
- **Contexto/Motivo:** pendiente de la refactorización; el script monolítico queda como referencia histórica.
- **Impacto/Alternativa descartada:** se descartó borrarlos (Git conserva el historial; se prefiere mover a `legacy/` para no perder código).

## D-014 · Entry point ASCII + sin BOM para `irm | iex`
- **Decisión:** `src/Invoke-ImeHardening.ps1` se guarda **ASCII puro y sin BOM**; los módulos (`src/modules/*.ps1`) conservan UTF-8 con BOM.
- **Contexto/Motivo:** el BOM UTF-8 al inicio del script rompe el parseo del bloque de comentarios `<# ... #>` cuando se ejecuta con `irm ... | iex` (error "Falta una expresión después del operador unario '-'"). Sin BOM y en ASCII, el entry point funciona tanto vía `iex` como por `-File` en PowerShell 5.1.
- **Impacto/Alternativa descartada:** los mensajes del orquestador pierden acentos (se transliteraron a ASCII). Los módulos solo se cargan desde disco (dot-source), por lo que su BOM sigue siendo válido y correcto.

## D-015 · Perfiles genéricos y lista de sitios configurable
- **Decisión:** reemplazar los perfiles específicos por 3 perfiles genéricos por nivel de restricción (`restringido`, `operativo`, `oficina`), editables en `config/profiles.json`. La lista de sitios se resuelve en este orden: `-BlocklistPath` → `blocklistFile` del perfil → pregunta interactiva → `defaults.blocklistFile` (ejemplo `sites-blocklist.txt`).
- **Contexto/Motivo:** petición del usuario: la herramienta debe adaptarse a cualquier compañía (no roles de un lugar concreto) y permitir una lista de sitios propia cargada desde una ruta.
- **Impacto/Alternativa descartada:** se añadió `Resolve-ImeBlocklistPath` y se reordenó el orquestador (perfil antes que blocklist). `sites-blocklist.txt` queda como ejemplo con dominios comentados.
