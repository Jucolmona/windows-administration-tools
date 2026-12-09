# Módulo: AuditAndBackup.ps1
# Utilidades compartidas: contexto global, logging, verificación de entorno,
# respaldos previos y auditoría del estado actual.
# Compatible con Windows PowerShell 5.1 y PowerShell 7+.

function Initialize-ImeContext {
    param(
        [string]$DataRoot = 'C:\ProgramData\WindowsHardening',
        [switch]$Simulate
    )
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $ctx = @{
        DataRoot   = $DataRoot
        LogDir     = Join-Path $DataRoot 'logs'
        BackupRoot = Join-Path $DataRoot 'backups'
        RuntimeDir = Join-Path $DataRoot 'runtime'
        LogPath    = Join-Path $DataRoot ('logs\hardening-{0}.log' -f $stamp)
        BackupDir  = Join-Path $DataRoot ('backups\backup-{0}' -f $stamp)
        Errors     = 0
        Warnings   = 0
        Simulate   = [bool]$Simulate
        Config     = $null
        Profile    = $null
        Blocklist  = @()
        StartTime  = Get-Date
    }
    foreach ($d in @($ctx.LogDir, $ctx.BackupRoot, $ctx.RuntimeDir, $ctx.BackupDir)) {
        if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    }
    return $ctx
}

function Write-ImeLog {
    param(
        [Parameter(Mandatory)][hashtable]$Context,
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO', 'AVISO', 'OK', 'ERROR')][string]$Level = 'INFO'
    )
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    $color = switch ($Level) {
        'ERROR' { 'Red' }
        'AVISO' { 'Yellow' }
        'OK'    { 'Green' }
        default { 'Gray' }
    }
    Write-Host $line -ForegroundColor $color
    if ($Context.LogPath) { Add-Content -LiteralPath $Context.LogPath -Value $line -Encoding UTF8 }
    if ($Level -eq 'ERROR') { $Context.Errors++ }
    if ($Level -eq 'AVISO') { $Context.Warnings++ }
}

function Assert-ImeAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Este script debe ejecutarse como Administrador (ventana de PowerShell elevada).'
    }
    # Forzar TLS 1.2 (o superior) para descargas HTTPS desde GitHub.
    [Net.ServicePointManager]::SecurityProtocol =
        [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    return $identity
}

function Test-ImeWindows {
    param([hashtable]$Context)
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        throw 'Ejecute PowerShell de 64 bits (no la versión x86).'
    }
    $os = Get-CimInstance Win32_OperatingSystem
    $build = [int]$os.BuildNumber
    if ($build -lt 10240) { throw "Sistema no compatible: $($os.Caption)." }
    $name = if ($build -ge 22000) { 'Windows 11' } else { 'Windows 10' }
    $edition = if ($os.Caption -match 'Home|Core') { 'Home' } else { 'Pro/Edu/Ent' }
    Write-ImeLog $Context "Sistema detectado: $name ($($os.Caption), compilación $build)"
    if ($edition -eq 'Home') {
        Write-ImeLog $Context 'Edición Home: varias políticas no aplican. Valide cada una en un inicio de sesión de prueba.' 'AVISO'
    }
    return [pscustomobject]@{ Name = $name; Edition = $edition; Build = $build; Caption = $os.Caption }
}

function Backup-ImeRegistryKey {
    param(
        [hashtable]$Context,
        [string]$Root,
        [string]$Path,
        [string]$Label
    )
    if (-not $Context.BackupDir) { return }
    $file = Join-Path $Context.BackupDir ('{0}.reg' -f $Label)
    if ($Context.Simulate) { Write-ImeLog $Context "[SIMULACIÓN] respaldaría $Root\$Path -> $file"; return }
    $out = & reg.exe export "$Root\$Path" $file /y 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        Write-ImeLog $Context "No se pudo respaldar $Root\${Path}: $out" 'AVISO'
    }
    else {
        Write-ImeLog $Context "Respaldo de registro: $file"
    }
}

function Backup-ImeFile {
    param([hashtable]$Context, [string]$Path, [string]$Label)
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $dest = Join-Path $Context.BackupDir ('{0}_{1}' -f $Label, (Split-Path -Leaf $Path))
    if ($Context.Simulate) { Write-ImeLog $Context "[SIMULACIÓN] respaldaría $Path -> $dest"; return }
    Copy-Item -LiteralPath $Path -Destination $dest -Force
    Write-ImeLog $Context "Respaldo de archivo: $dest"
}

function Import-ImeConfig {
    param([hashtable]$Context, [string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { throw "No se encontró el archivo de configuración: $Path" }
    $cfg = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $cfg.adminAccount -or -not $cfg.adminAccount.username) {
        throw 'profiles.json debe definir adminAccount.username.'
    }
    if (-not $cfg.profiles -or @($cfg.profiles).Count -eq 0) {
        throw 'profiles.json debe definir al menos un perfil en "profiles".'
    }
    if (-not $cfg.defaults) { $cfg | Add-Member -NotePropertyName defaults -NotePropertyValue @{} -Force }
    Write-ImeLog $Context "Configuración cargada: $($cfg.adminAccount.username) + $(@($cfg.profiles).Count) perfil(es)."
    return $cfg
}

function Invoke-ImeAudit {
    param([hashtable]$Context, [string]$StandardUser, [string]$AdminUser)
    Write-ImeLog $Context '=== AUDITORÍA del estado actual ==='

    $admin = $AdminUser
    if (-not $admin) { $admin = $Context.Config.adminAccount.username }
    $adminExists = Test-ImeLocalUser $admin
    Write-ImeLog $Context ("Administrador '{0}': {1}" -f $admin, $(if ($adminExists) { 'presente' } else { 'NO existe' }))
    if ($adminExists) {
        $isAdmin = Test-ImeIsGroupMember $admin 'S-1-5-32-544'
        Write-ImeLog $Context ("  Miembro de Administradores (S-1-5-32-544): {0}" -f $(if ($isAdmin) { 'sí' } else { 'NO' }))
    }

    if ($StandardUser) {
        $uExists = Test-ImeLocalUser $StandardUser
        Write-ImeLog $Context ("Usuario estándar '{0}': {1}" -f $StandardUser, $(if ($uExists) { 'presente' } else { 'NO existe' }))
        if ($uExists -and (Test-ImeIsGroupMember $StandardUser 'S-1-5-32-544')) {
            Write-ImeLog $Context '  ATENCIÓN: el usuario estándar pertenece a Administradores.' 'AVISO'
        }
    }

    $usbstor = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\USBSTOR' -Name Start -ErrorAction SilentlyContinue).Start
    Write-ImeLog $Context ("Controlador USBSTOR Start: {0} ({1})" -f $usbstor, $(if ($usbstor -eq 4) { 'deshabilitado' } else { 'habilitado' }))

    $devInst = (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeviceInstall\Restrictions' -Name DenyUnspecified -ErrorAction SilentlyContinue).DenyUnspecified
    Write-ImeLog $Context ("Restricción instalación de dispositivos (DenyUnspecified): {0}" -f $(if ($devInst -eq 1) { 'activa' } else { 'inactiva' }))

    $hosts = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    $hasBlock = $false
    if (Test-Path -LiteralPath $hosts) { $hasBlock = [bool](Select-String -Path $hosts -Pattern 'BEGIN HARDENING-BLOCKLIST' -Quiet) }
    Write-ImeLog $Context ("Bloque hosts: {0}" -f $(if ($hasBlock) { 'presente' } else { 'ausente' }))

    Write-ImeLog $Context '=== Fin de auditoría ==='
}

function Complete-ImeRun {
    param([hashtable]$Context, [string]$Title)
    $elapsed = (Get-Date) - $Context.StartTime
    Write-ImeLog $Context "=== $Title terminado en $([int]$elapsed.TotalSeconds)s | errores=$($Context.Errors) avisos=$($Context.Warnings) ==="
    if ($Context.Errors -gt 0) {
        Write-ImeLog $Context "Revise el log: $($Context.LogPath)" 'ERROR'
        return 1
    }
    Write-ImeLog $Context "Log: $($Context.LogPath)" 'OK'
    return 0
}
