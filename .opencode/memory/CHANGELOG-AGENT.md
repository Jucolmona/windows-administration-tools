# CHANGELOG-AGENT — Bitácora de cambios aplicados por agentes

## 2026-12-08 — Scaffolding inicial, migración y diagnóstico (Paso 1–3)
- **Leído:** `AGENTS.md`, skills (`project-scaffolding`, `windows-local-gpo-hardening`,
  `local-accounts-and-profiles`, `github-ps-bootstrap`, `context-handoff-journal`),
  `Aplicar-Politicas.ps1`, `config.json`, `sitios.txt`, `config/profiles.json`, `LICENSE`.
- **Creado:** `.gitignore`, `README.md`, `.opencode/memory/{STATE,DECISIONS,CHANGELOG-AGENT}.md`,
  directorios `src/`, `src/modules/`, `tests/`, `docs/`, `.opencode/memory/`.
- **Migrado (git mv):** `sitios.txt` → `config/sites-blocklist.txt`; `config.json` → `config/config.json`.
- **Editado `AGENTS.md`:** `SOPORTE-COMPANY` → `SOPORTE-IMECO`; alta de skill `project-scaffolding`.
- **Resultado:** estructura base lista. `Aplicar-Politicas.ps1` **sin modificar**; diagnóstico y
  plan de refactorización entregados al usuario para validación previa.

## 2026-12-08 (2ª intervención) — Refactor modular completo
- **Creado:** `src/Invoke-ImeHardening.ps1` + `src/modules/{Accounts,LocalPolicies,DeviceAndDriverLock,NetworkHosts,AuditAndBackup}.ps1`.
- **Actualizado:** `config/profiles.json` (5 perfiles + `defaults` + `security`), `tests/Validate-Project.ps1`, `docs/runbook-imeco.md`.
- **Corregido:** codificación UTF-8 con BOM; bug `$var:` en string (`${Path}`); convención de retorno de arrays.
- **Validado:** 10/10 archivos OK (AST/JSON/codificación); 38 funciones cargadas; prueba funcional de políticas (24 entradas) y blocklist (0 dominios) OK.
- **Resultado:** refactor funcional y validado. `Aplicar-Politicas.ps1` y `config/config.json` se conservan como heredados pendientes de retiro tras validación en producción.
