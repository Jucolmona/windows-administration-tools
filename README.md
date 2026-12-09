# Windows Administration Tools — IMECO

Herramienta en PowerShell para estandarizar cuentas locales y aplicar políticas de
seguridad (*hardening*) en estaciones de trabajo **Windows 10 y Windows 11 Pro** en
entornos **sin Active Directory** (workgroup / local). Pensada para organizaciones,
empresas y pymes que no cuentan con un servidor de directorio activo.

## Objetivo

- Crear y estandarizar la cuenta administrativa local **`SOPORTE-IMECO`**.
- Crear/configurar **usuarios estándar según su perfil operativo** (agendamiento,
  call center, admisiones, etc.).
- Aplicar directivas de seguridad local, directivas de grupo local y restricciones de
  usuario: bloqueo de USB/dispositivos, Panel de Control, apariencia/temas,
  herramientas administrativas, instalación de controladores y sitios vía `hosts`.
- Ejecutarse **directamente desde GitHub** mediante PowerShell, sin clonar manualmente.

## Requisitos

- Windows 10 / Windows 11 **Pro** (las ediciones Home aplican solo parcialmente).
- Windows PowerShell 5.1 o PowerShell 7+.
- Ejecución como **Administrador**.

## Estructura del repositorio

```text
windows-administration-tools/
├── AGENTS.md                 # Contexto maestro y reglas para agentes
├── README.md                 # Esta guía
├── LICENSE                   # MIT
├── config/
│   ├── profiles.json         # Cuenta administrativa y perfiles de usuario estándar
│   └── sites-blocklist.txt   # Dominios bloqueados vía archivo hosts / navegador
├── src/
│   ├── Invoke-ImeHardening.ps1
│   └── modules/              # Accounts, LocalPolicies, DeviceAndDriverLock, NetworkHosts, AuditAndBackup
├── tests/
├── docs/
└── .opencode/
    ├── skills/               # Skills de dominio
    └── memory/               # Estado, decisiones y bitácora del agente
```

## Uso

### Ejecución remota desde GitHub (recomendado)

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
irm 'https://raw.githubusercontent.com/Jucolmona/windows-administration-tools/main/src/Invoke-ImeHardening.ps1' | iex
```

### Ejecución local (clonado)

```powershell
powershell -ExecutionPolicy Bypass -File .\src\Invoke-ImeHardening.ps1
```

## Seguridad

- **Cero secretos:** no se almacenan contraseñas reales ni datos sensibles en el repositorio.
- Las credenciales se solicitan en memoria (`Read-Host -AsSecureString`) o vía
  `$env:IMECO_ADMIN_PASS` (limpiada al finalizar).
- Antes de modificar registro, políticas locales o `hosts`, se genera un respaldo local
  y se registra cada acción en un log (`C:\ProgramData\IMECO\Hardening\`).

## Estado

El script monolítico heredado `Aplicar-Politicas.ps1` está siendo **refactorizado** hacia
la estructura modular de `src/`. Véase `.opencode/memory/STATE.md` para el detalle del
avance y el plan de migración.
