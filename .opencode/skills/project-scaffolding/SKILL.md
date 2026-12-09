---
name: project-scaffolding
description: Crea, verifica y mantiene la estructura estándar de carpetas y archivos base del repositorio windows-administration-tools para cualquier organización, migrando archivos existentes sin perder código.
---

# Skill: Arquitectura y Estructura del Repositorio (`project-scaffolding`)

## Propósito
Garantizar que todo el código, configuraciones, documentación, pruebas y memoria de contexto del proyecto `windows-administration-tools` sigan una estructura modular limpia, idempotente y compatible con ejecución directa desde GitHub vía PowerShell.

## Cuándo usar esta Skill
- Al inicializar o reorganizar el repositorio.
- Cuando se detecten archivos sueltos en la raíz que deban ubicarse en su módulo correspondiente.
- Antes de crear nuevos scripts, perfiles de usuario o archivos de documentación.

## Estructura Obligatoria del Proyecto

El agente debe crear y mantener exactamente esta jerarquía de directorios y archivos base:

```text
windows-administration-tools/
├── AGENTS.md                        # Contexto maestro, reglas y mapa de skills
├── README.md                        # Guía de uso y comando de ejecución remota desde GitHub
├── .gitignore                       # Exclusiones (logs locales, backups, secretos)
├── LICENSE                          # Licencia del proyecto
├── config/
│   ├── profiles.json                # Perfiles de usuario estándar (ej. agendamiento, call-center)
│   └── sites-blocklist.txt          # Lista de dominios/sitios bloqueados vía archivo hosts
├── src/
│   ├── Invoke-ImeHardening.ps1      # Punto de entrada principal (menú/parámetros y orquestación)
│   └── modules/
│       ├── Accounts.ps1             # Creación/estandarización de SOPORTE y usuarios estándar
│       ├── LocalPolicies.ps1        # Directivas de seguridad local, grupo local y políticas de usuario
│       ├── DeviceAndDriverLock.ps1  # Bloqueo de USB, drivers y herramientas administrativas
│       ├── NetworkHosts.ps1         # Gestión segura e idempotente del archivo hosts
│       └── AuditAndBackup.ps1       # Respaldo previo, validación de estado y generación de logs
├── tests/
│   └── Validate-Project.ps1         # Validación de sintaxis PowerShell (AST) y estructura JSON
├── docs/
│   └── runbook.md             # Manual operativo para auxiliares de sistemas en la organización
└── .opencode/
    ├── skills/
    │   ├── project-scaffolding/
    │   │   └── SKILL.md             # Esta skill
    │   ├── windows-local-gpo-hardening/
    │   │   └── SKILL.md             # Reglas de políticas locales, registro, USB y drivers
    │   ├── local-accounts-and-profiles/
    │   │   └── SKILL.md             # Estándar SOPORTE y perfiles estándar
    │   ├── github-ps-bootstrap/
    │   │   └── SKILL.md             # Ejecución remota desde GitHub sin clonar y manejo de errores
    │   └── context-handoff-journal/
    │       └── SKILL.md             # Protocolo de actualización de memoria entre sesiones
    └── memory/
        ├── STATE.md                 # Estado actual del desarrollo, pendientes y bloqueos
        ├── DECISIONS.md             # Decisiones técnicas cerradas
        └── CHANGELOG-AGENT.md       # Bitácora cronológica de cambios aplicados por agentes