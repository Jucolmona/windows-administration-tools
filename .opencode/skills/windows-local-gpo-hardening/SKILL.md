---
name: windows-local-gpo-hardening
description: Aplica y audita políticas locales de seguridad, directivas de grupo local, restricciones de usuario estándar, bloqueo de USB/dispositivos/drivers, herramientas administrativas y bloqueo de sitios vía hosts en equipos Windows 10 y Windows 11 Pro sin Active Directory.
---

# Skill: Windows Local GPO & Hardening (`windows-local-gpo-hardening`)

## Propósito
Estandarizar el endurecimiento (*hardening*) de estaciones de trabajo en **entornos sin Active Directory** (Windows 10 y Windows 11 Pro) para perfiles operativos de IMECO (como agendamiento o *call center*, consultorios, personal administrativo y admisiones o recepcion), garantizando que el usuario estándar solo pueda operar su navegador autorizado, impresoras, herramientas de office y el ERP, sin romper la administración de `SOPORTE-IMECO`.

## Cuándo usar esta Skill
- Al implementar o modificar `src/modules/LocalPolicies.ps1`, `src/modules/DeviceAndDriverLock.ps1`, `src/modules/NetworkHosts.ps1` o `src/modules/AuditAndBackup.ps1`.
- Al configurar restricciones de Panel de Control, apariencia/temas, herramientas administrativas (`mmc`, `cmd`, `powershell`, `regedit`, `msinfo32`, `devmgmt.msc`), almacenamiento removible/USB, instalación de controladores o archivo `hosts`.
- Al validar compatibilidad entre Windows 10 y Windows 11 Pro en modo *workgroup*.

## Principios y Reglas Operativas

1. **Separación por ámbito (Equipo vs. Usuario vs. Administrador `SOPORTE-IMECO`):**
   - Aplicar restricciones de almacenamiento removible, controladores/dispositivos y seguridad del sistema a nivel de **Equipo (`HKLM` / políticas de máquina)**.
   - Aplicar restricciones de interfaz de usuario, Panel de Control, temas/apariencia y herramientas restringidas al **usuario estándar (`HKCU` / directiva de usuario local)**, evitando bloquear herramientas administrativas cuando se opere con `SOPORTE-IMECO` o con privilegios elevados explícitos.
   - Ejecutar `gpupdate /force` tras actualizar políticas locales o de registro cuando aplique.

2. **Bloqueo de USB y Almacenamiento Removible sin romper periféricos esenciales:**
   - Priorizar políticas de **Removable Storage Access** (`HKLM\SOFTWARE\Policies\Microsoft\Windows\RemovableStorageDevices`) y/o control de `USBSTOR` (`HKLM\SYSTEM\CurrentControlSet\Services\USBSTOR`) para bloquear lectura/escritura o acceso a unidades removibles/USB.
   - **Nunca** aplicar bloqueos genéricos sobre clases de dispositivos que afecten teclados, ratones (HID), impresoras o escáneres necesarios para el puesto operativo sin validar su clase/GUID o Hardware ID.
   - Si se restringe la instalación de dispositivos (`Device Installation Restrictions`), contemplar `Apply layered order` y excepciones explícitas por Hardware ID / clase solo cuando sea estrictamente necesario.

3. **Bloqueo de Controladores (Drivers) y Herramientas Administrativas:**
   - Restringir que usuarios estándar instalen o actualicen controladores de dispositivos.
   - Bloquear el acceso a consolas y utilidades administrativas para el perfil estándar (por ejemplo, Panel de Control / Configuración restringida, `regedit`, `gpedit.msc`, `mmc`, `devmgmt.msc`, `msinfo32`, y consolas/scripts según el nivel del perfil), verificando que el perfil estándar conserve acceso al navegador web y al ERP.
   - Bloquear cambios de fondo, temas y apariencia en el perfil estándar (`NoChangingWallPaper` / `NoThemesTab` / políticas de escritorio correspondientes).

4. **Gestión Segura del Archivo `hosts` y Sitios Bloqueados:**
   - Administrar los dominios de `config/sites-blocklist.txt` dentro de un bloque delimitado y marcado (ej. `# BEGIN IMECO-BLOCKLIST` ... `# END IMECO-BLOCKLIST`) en `C:\Windows\System32\drivers\etc\hosts` para que la operación sea **idempotente** y no duplique entradas ni borre líneas legítimas previas.
   - Evitar bloquear dominios requeridos por el ERP, autenticación o servicios esenciales del sistema/navegador.

5. **Respaldo Previo, Auditoría y Reversión:**
   - Antes de modificar claves de registro, políticas locales o el archivo `hosts`, exportar/respaldar el estado actual en una carpeta de respaldo local (fuera del repo) y registrar cada acción en un log con marca de tiempo.
   - Soportar un modo de verificación/auditoría y un mecanismo documentado de reversión para evitar bloqueos accidentales en producción.