# Runbook Operativo — Windows Administration Tools (IMECO)

Manual para auxiliares de sistemas. Cubre la puesta en marcha, verificación y
reversión de la herramienta de hardening en equipos Windows 10 / Windows 11 Pro
**sin Active Directory**.

## 1. Antes de empezar

- Ejecutar en un equipo físico o VM de prueba **antes** de producción.
- Verificar que el equipo esté en red y pueda descargar de GitHub (o usar copia local).
- Tener a mano la contraseña que se asignará a `SOPORTE-IMECO` (mín. 12 caracteres).
- Cerrar la sesión del usuario estándar objetivo si ya existe (para que su perfil
  no esté cargado y la herramienta pueda montarlo).

## 2. Ejecución remota (recomendado)

Abrir **PowerShell como Administrador** y pegar:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
irm 'https://raw.githubusercontent.com/Jucolmona/windows-administration-tools/main/src/Invoke-ImeHardening.ps1' | iex
```

La herramienta descargará los módulos y la configuración a
`C:\ProgramData\IMECO\Hardening\runtime\` y mostrará el menú de perfiles.

## 3. Ejecución local (clonado)

```powershell
powershell -ExecutionPolicy Bypass -File .\src\Invoke-ImeHardening.ps1 -ProfileName call-center
```

### Parámetros principales

| Parámetro | Descripción |
|---|---|
| `-Accion` | `Aplicar` (defecto), `Revertir` o `Auditar` |
| `-ProfileName` | `call-center`, `admisiones`, `consultorios`, `personal-administrativo`, `estandar-restringido` |
| `-StandardUserName` | Nombre del usuario estándar (si no, se usa el `defaultUsername` del perfil) |
| `-Simulate` | Simulación: no cambia nada |
| `-Force` | Omite la confirmación |
| `-Unattended` | Sin preguntas (usa `defaultUsername`) |

### Ejemplos

```powershell
# Simular antes de aplicar
powershell -ExecutionPolicy Bypass -File .\src\Invoke-ImeHardening.ps1 -ProfileName admisiones -Simulate

# Aplicar desatendido
powershell -ExecutionPolicy Bypass -File .\src\Invoke-ImeHardening.ps1 -ProfileName admisiones -Unattended

# Auditar el estado actual
powershell -ExecutionPolicy Bypass -File .\src\Invoke-ImeHardening.ps1 -Accion Auditar

# Revertir
powershell -ExecutionPolicy Bypass -File .\src\Invoke-ImeHardening.ps1 -Accion Revertir -ProfileName admisiones
```

## 4. Qué hace la herramienta

1. **`SOPORTE-IMECO`**: crea/valida la cuenta administrativa local (habilitada, en
   `Administradores`, contraseña nunca en disco).
2. **Usuario estándar** según el perfil elegido (solo en `Usuarios`, sin privilegios).
3. **Políticas de usuario** (vía `NTUSER.DAT`): Panel de Control, temas/fondo,
   herramientas administrativas, `cmd`/PowerShell, registro.
4. **Dispositivos**: bloqueo de USB/almacenamiento removible y de instalación de
   controladores (con excepción de teclados/ratones e impresoras).
5. **Sitios**: bloque de `hosts` (marcado `BEGIN/END IMECO-BLOCKLIST`), lista de
   bloqueo de Edge/Chrome y desactivación de DNS-over-HTTPS.
6. **Seguridad local** (`secedit`): longitud mínima de contraseña, complejidad,
   bloqueo de cuenta y cuenta invitado deshabilitada.
7. **`gpupdate /force`** al finalizar.

## 5. Verificación

- Iniciar sesión con el usuario estándar y comprobar:
  - No abre Panel de Control ni Configuración.
  - No puede ejecutar `mmc`, `regedit`, `cmd`, `powershell`.
  - USB no monta unidades.
  - Sitios de `config/sites-blocklist.txt` no cargan.
- En el navegador: `edge://policy` / `chrome://policy` muestra `URLBlocklist`.
- Logs en `C:\ProgramData\IMECO\Hardening\logs\`.
- Respaldos en `C:\ProgramData\IMECO\Hardening\backups\`.

## 6. Reversión y recuperación

- Revertir políticas de usuario, dispositivos y sitios: `-Accion Revertir`.
- El respaldo del `hosts` y los `.reg` exportados quedan en la carpeta de backup
  (`C:\ProgramData\IMECO\Hardening\backups\backup-<fecha-hora>\`).
- La política de seguridad local se puede restaurar reimportando
  `security-current.inf` (exportado antes de `secedit`) o manualmente en `secpol.msc`.
- Si se bloqueó USB a nivel de equipo y soporte necesita usarlo:
  `reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\RemovableStorageDevices" /v Deny_All /f`
  (y `Deny_Read`/`Deny_Write`), o ejecute `-Accion Revertir`.

## 7. Notas de seguridad

- La contraseña de `SOPORTE-IMECO` **nunca** se guarda en disco; se ingresa en memoria
  o vía `$env:IMECO_ADMIN_PASS` (se limpia al finalizar).
- El usuario estándar se crea **sin contraseña** (estilo kiosco); revisar este punto
  si el puesto requiere contraseña de usuario.
- Validar siempre en un equipo de prueba antes de producción.
