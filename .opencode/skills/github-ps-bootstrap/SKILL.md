---
name: github-ps-bootstrap
description: Define cómo ejecutar y estructurar el proyecto PowerShell directamente desde un repositorio público de GitHub sin descargarlo manualmente, garantizando TLS moderno, validación de privilegios, manejo de errores, logs y respaldos.
---

# Skill: Ejecución Remota desde GitHub y Resiliencia (`github-ps-bootstrap`)

## Propósito
Permitir que un auxiliar de sistemas ejecute la herramienta en equipos Windows 10 y Windows 11 Pro directamente desde GitHub mediante PowerShell, sin requerir clonado manual del repositorio ni pasos frágiles.

## Cuándo usar esta Skill
- Al implementar `src/Invoke-ImeHardening.ps1`, `src/modules/AuditAndBackup.ps1` o el comando de arranque remoto en `README.md`.
- Al resolver rutas de módulos (`src/modules/*.ps1`) y archivos de configuración (`config/profiles.json`, `config/sites-blocklist.txt`) tanto en ejecución local como remota desde GitHub.
- Al configurar trazabilidad de errores, códigos de salida y respaldos locales en `C:\ProgramData\WindowsHardening\`.

## Reglas y Estándares Obligatorios

1. **Verificación de Privilegios y Entorno:**
   - Exigir ejecución como **Administrador** (`[Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()` con rol `Administrator`); si no se cumple, detener la ejecución con un mensaje claro y código de salida distinto de cero.
   - Forzar protocolo seguro de red (`[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12` o superior) antes de realizar peticiones HTTPS a `raw.githubusercontent.com`.

2. **Soporte Dual (Ejecución Remota desde GitHub y Ejecución Local):**
   - Si el script se ejecuta en memoria (`irm ... | iex`) o en un directorio temporal sin los archivos hermanos, descargar de forma controlada en una carpeta temporal segura (ej. `C:\ProgramData\WindowsHardening\runtime\`) los módulos necesarios y los archivos de `config/` desde la rama/ref configurada (ej. `main` o etiqueta de versión).
   - Si el script ya se ejecuta desde una copia local con `config/` y `modules/` presentes, usar las rutas locales relativas a `$PSScriptRoot` sin sobrescribir configuraciones locales si así se indica.

3. **Respaldos y Logs en Disco:**
   - Centralizar registros y respaldos en `C:\ProgramData\WindowsHardening\`:
     - `logs\hardening-YYYYMMDD-HHmmss.log` (registro detallado de acciones, errores y perfil aplicado).
     - `backups\backup-YYYYMMDD-HHmmss\` (respaldo previo de registro/políticas/`hosts` antes de modificar).
   - Limpiar o aislar archivos temporales de descarga tras finalizar, conservando siempre el log y el último respaldo válido.

4. **Manejo de Errores y Cierre Seguro:**
   - Usar `$ErrorActionPreference = 'Stop'` dentro de los bloques críticos con `try / catch / finally`.
   - Limpiar variables o `SecureString` de credenciales en memoria al terminar (`finally`).
   - Mostrar un resumen final claro: qué se aplicó, qué se omitió por idempotencia y dónde quedó guardado el log.