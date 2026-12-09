# DECISIONS — Decisiones técnicas cerradas

## D-001 · Nombre fijo del administrador local: `SOPORTE-IMECO`
- **Decisión:** estandarizar el administrador local con el nombre exacto `SOPORTE-IMECO` (no el genérico `SOPORTE-COMPANY` que figuraba en `AGENTS.md`).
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
  - `Accounts.ps1` (SOPORTE-IMECO + usuario estándar por perfil, grupos por SID, carga de `NTUSER.DAT`/MLGPO)
  - `LocalPolicies.ps1` (directivas de seguridad local, políticas de usuario vía registro, `gpupdate`)
  - `DeviceAndDriverLock.ps1` (USB/almacenamiento removible, instalación de drivers, herramientas administrativas)
  - `NetworkHosts.ps1` (bloque `hosts` idempotente, URLBlocklist de navegador, DoH off)
  - `AuditAndBackup.ps1` (respaldo previo, log, modo auditoría, reversión)
  - `Invoke-ImeHardening.ps1` (orquestación, verificación de privilegios, TLS 1.2, menú/parámetros)
- **Contexto/Motivo:** mantener cohesión por dominio y permitir ejecución remota por módulos descargables.
- **Impacto/Alternativa descartada:** se descartó seguir manteniendo un único script monolítico.

## D-005 · Aplicación de políticas de usuario en workgroup (sin AD)
- **Decisión:** priorizar carga temporal de `NTUSER.DAT` (`reg load`/`reg unload` con `try/finally`) como base, y añadir soporte MLGPO/`Registry.pol` por `<SID>` (`GroupPolicyUsers\<SID>`) y `C:\Users\Default\NTUSER.DAT` para perfiles aún no creados.
- **Contexto/Motivo:** es la forma real de aplicar políticas por usuario específico sin afectar a `SOPORTE-IMECO`.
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
- **Impacto/Alternativa descartada:** afecta a `SOPORTE-IMECO`; reversión documentada en el runbook.

## D-009 · Usuario estándar sin contraseña (kiosco)
- **Decisión:** mantener `-NoPassword` (comportamiento heredado) para puestos kiosco, registrando AVISO.
- **Contexto/Motivo:** compatible con el flujo operativo de call center/agendamiento.
- **Impacto/Alternativa descartada:** riesgo de seguridad documentado; se puede endurecer en un turno futuro.

## D-010 · NTUSER.DAT como mecanismo principal de políticas de usuario
- **Decisión:** aplicar políticas de usuario montando `NTUSER.DAT` (`reg load`/`unload`) con creación de perfil automática (`CreateProfile`); MLGPO/`Registry.pol` queda diferido.
- **Contexto/Motivo:** la creación de perfil bajo demanda cubre el caso "usuario sin perfil previo".
- **Impacto/Alternativa descartada:** MLGPO (Opción A de la skill) se evaluará como alternativa.
