# AGENTS.md — Windows Administration Tools

## Contexto del Proyecto
Herramienta en PowerShell para estandarizar cuentas locales y aplicar políticas de seguridad en estaciones de trabajo Windows 10 y Windows 11 Pro sin Active Directory (entorno workgroup / local) en cualquier organizacion, empresa o pymes que no cuenten con un servidor de directorio activo.

## Requisitos Funcionales Clave
1. **Administrador local:** Crear/configurar un usuario administrador local con nombre configurable al ejecutar (`-AdminUserName` o `adminAccount.username` en `config/profiles.json`; por defecto `SOPORTE`), privilegios administrativos completos y contraseña segura (nunca hardcodeada en el repo).
2. **Usuarios estándar por perfil/rol:** Permitir crear o configurar cuentas de usuario estándar eligiendo un perfil al ejecutar el script (ej. `agendamiento`, `call-center`, `estandar-restringido`).
3. **Políticas y restricciones:**
   - Aplicar directivas de seguridad local, directivas de grupo local y políticas orientadas al usuario estándar (equivalentes a lo configurado en `mmc` / políticas locales).
   - Mantener y refinar las restricciones ya trabajadas (bloqueo de USB, bloqueo de Panel de Control, bloqueo de cambios de apariencia/temas, bloqueo de sitios vía `hosts`).
   - Bloquear acceso a herramientas administrativas, modificación de controladores (drivers) y configuraciones no autorizadas.
   - Permitir únicamente el flujo operativo necesario (navegador web autorizado, herramientas ofimaticas y ERP).
4. **Ejecución remota desde GitHub:** Debe poder ejecutarse desde PowerShell directamente contra el repositorio público sin necesidad de clonar manualmente.

## Reglas para los Agentes en OpenCode
- **Leer antes de actuar:** Al iniciar cualquier tarea, leer `.opencode/memory/STATE.md` y `.opencode/memory/DECISIONS.md`, además del `SKILL.md` correspondiente al dominio.
- **No perder contexto:** Al finalizar un bloque de trabajo o antes de que se agote la ventana de contexto, actualizar `.opencode/memory/STATE.md`, registrar decisiones relevantes en `.opencode/memory/DECISIONS.md` y anexar un resumen en `.opencode/memory/CHANGELOG-AGENT.md`.
- **Seguridad y compatibilidad:** Compatibilidad con Windows PowerShell 5.1 y PowerShell 7+ en Windows 10 y Windows 11 Pro. Verificar rutas de registro y servicios antes de aplicar cambios destructivos. Incluir siempre `-WhatIf` o modo de verificación/respaldo cuando aplique.
- **Cero secretos:** Nunca escribir contraseñas reales ni datos sensibles de pacientes o credenciales de red en archivos del repositorio.

## Skills Disponibles
- `.opencode/skills/project-scaffolding/SKILL.md`
- `.opencode/skills/windows-local-gpo-hardening/SKILL.md`
- `.opencode/skills/local-accounts-and-profiles/SKILL.md`
- `.opencode/skills/github-ps-bootstrap/SKILL.md`
- `.opencode/skills/context-handoff-journal/SKILL.md`