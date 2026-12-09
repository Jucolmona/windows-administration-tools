---
name: context-handoff-journal
description: Protocolo obligatorio para que el agente registre estado, decisiones técnicas y bitácora de cambios en .opencode/memory/ evitando perder contexto entre sesiones o compresiones de ventana.
---

# Skill: Bitácora y Persistencia de Contexto (`context-handoff-journal`)

## Propósito
Evitar la pérdida de contexto en sesiones largas de OpenCode, cambios de modelo o reapertura de ventanas, manteniendo una fuente de verdad actualizada en `.opencode/memory/`.

## Cuándo usar esta Skill
- Al iniciar una sesión de trabajo (para leer el estado previo).
- Al completar una tarea, modificar un módulo `.ps1`, cambiar el esquema de `config/profiles.json` o tomar una decisión de diseño.
- Cuando el agente perciba que la conversación está avanzando mucho o que se acerca el límite de contexto.

## Reglas y Estándares Obligatorios

1. **Lectura Inicial (`STATE.md` y `DECISIONS.md`):**
   - Antes de proponer cambios grandes, revisar `.opencode/memory/STATE.md` y `.opencode/memory/DECISIONS.md` para respetar lo ya decidido y no repetir trabajo ya completado.

2. **Actualización de `.opencode/memory/STATE.md`:**
   - Mantener siempre cuatro secciones claras:
     - **Estado actual:** qué componentes o módulos existen y en qué fase están (`borrador`, `en revisión`, `probado`, `pendiente`).
     - **Último avance:** qué se hizo en la última intervención y qué archivos se crearon o editaron.
     - **Próximos pasos:** lista priorizada de lo que sigue.
     - **Riesgos y pendientes de prueba:** puntos a verificar en Windows 10 o Windows 11 Pro antes de usar en producción.

3. **Registro en `.opencode/memory/DECISIONS.md`:**
   - Registrar cada decisión arquitectónica o de seguridad con formato breve: **Decisión**, **Contexto/Motivo** y **Impacto/Alternativa descartada** (por ejemplo, por qué se usa SID de grupos o cómo se manejan políticas de usuario en workgroup).

4. **Bitácora Cronológica en `.opencode/memory/CHANGELOG-AGENT.md`:**
   - Añadir una entrada fechada por cada bloque de cambios relevantes indicando los archivos tocados y el resultado obtenido.

5. **Regla de Cero Relleno:**
   - Escribir notas concisas, técnicas y accionables; no copiar código extenso dentro de los archivos de memoria (referenciar rutas de archivos y nombres de funciones).