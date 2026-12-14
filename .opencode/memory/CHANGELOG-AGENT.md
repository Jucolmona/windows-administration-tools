# CHANGELOG-AGENT — Bitácora de cambios aplicados por agentes

## 2026-12-08 — Scaffolding inicial, migración y diagnóstico (Paso 1–3)
- **Leído:** `AGENTS.md`, skills (`project-scaffolding`, `windows-local-gpo-hardening`,
  `local-accounts-and-profiles`, `github-ps-bootstrap`, `context-handoff-journal`),
  `Aplicar-Politicas.ps1`, `config.json`, `sitios.txt`, `config/profiles.json`, `LICENSE`.
- **Creado:** `.gitignore`, `README.md`, `.opencode/memory/{STATE,DECISIONS,CHANGELOG-AGENT}.md`,
  directorios `src/`, `src/modules/`, `tests/`, `docs/`, `.opencode/memory/`.
- **Migrado (git mv):** `sitios.txt` → `config/sites-blocklist.txt`; `config.json` → `config/config.json`.
- **Editado `AGENTS.md`:** `SOPORTE-COMPANY` → `SOPORTE`; alta de skill `project-scaffolding`.
- **Resultado:** estructura base lista. `Aplicar-Politicas.ps1` **sin modificar**; diagnóstico y
  plan de refactorización entregados al usuario para validación previa.

## 2026-12-08 (2ª intervención) — Refactor modular completo
- **Creado:** `src/Invoke-ImeHardening.ps1` + `src/modules/{Accounts,LocalPolicies,DeviceAndDriverLock,NetworkHosts,AuditAndBackup}.ps1`.
- **Actualizado:** `config/profiles.json` (5 perfiles + `defaults` + `security`), `tests/Validate-Project.ps1`, `docs/runbook.md`.
- **Corregido:** codificación UTF-8 con BOM; bug `$var:` en string (`${Path}`); convención de retorno de arrays.
- **Validado:** 10/10 archivos OK (AST/JSON/codificación); 38 funciones cargadas; prueba funcional de políticas (24 entradas) y blocklist (0 dominios) OK.
- **Resultado:** refactor funcional y validado. `Aplicar-Politicas.ps1` y `config/config.json` se conservan como heredados pendientes de retiro tras validación en producción.

## 2026-12-08 (3ª intervención) — Administrador configurable + desmarca "IMECO" + retiro de heredados
- **Retirado a `legacy/`:** `Aplicar-Politicas.ps1` y `config/config.json` (git mv).
- **Administrador configurable:** añadido `-AdminUserName` y `Resolve-ImeAdminUserName`; `Initialize-ImeAdminAccount` recibe el nombre; `Invoke-ImeAudit` acepta `AdminUser`.
- **Desmarca genérica:** README y literales sin "IMECO"; `C:\ProgramData\WindowsHardening`, `$env:ADMIN_PASS`, `HARDENING-BLOCKLIST`; `adminAccount.username` por defecto `SOPORTE`.
- **Docs:** `docs/runbook-imeco.md` → `docs/runbook.md`; `AGENTS.md` y skill `local-accounts-and-profiles` actualizadas.
- **Validado:** 9/9 archivos OK; prueba funcional del administrador configurable (`-AdminUserName` / default) OK.

## 2026-12-13 (4ª intervención) — Corrección de ejecución remota `irm | iex`
- **Bug:** el BOM UTF-8 al inicio de `Invoke-ImeHardening.ps1` rompía el parseo con `irm ... | iex` (bloque de comentarios malinterpretado: "Falta una expresión después del operador unario '-'").
- **Fix:** `src/Invoke-ImeHardening.ps1` convertido a **ASCII puro sin BOM** (los módulos conservan UTF-8 con BOM).
- **README:** añadida sección "Prueba sin efectos (simulación)" con `-Simulate`.
- **Validado:** `[ScriptBlock]::Create` OK (simula `iex`); 9/9 archivos OK.

## 2026-12-13 (5ª intervención) — Perfiles genéricos + lista de sitios configurable
- **Perfiles:** 5 específicos → 3 genéricos por nivel de restricción (`restringido`, `operativo`, `oficina`), editables en `config/profiles.json`.
- **Lista de sitios:** nueva `Resolve-ImeBlocklistPath` (`-BlocklistPath` → `blocklistFile` del perfil → menú interactivo → `defaults.blocklistFile`).
- **`sites-blocklist.txt`:** convertido en ejemplo (dominios de muestra comentados).
- **README:** sección "Personalización".
- **Validado:** 9/9 archivos OK; prueba funcional (3 perfiles, resolución de ruta, import de ejemplo/custom) OK.
