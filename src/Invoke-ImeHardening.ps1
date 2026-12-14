<#
.SYNOPSIS
    Estandariza cuentas locales y aplica politicas de seguridad (hardening) en
    Windows 10 y Windows 11 Pro sin Active Directory, para cualquier organizacion.

.DESCRIPTION
    Punto de entrada de la herramienta. Verifica privilegios y entorno, resuelve
    la ubicacion de modulos/configuracion (local o descargada desde GitHub),
    carga el perfil operativo y orquesta los modulos:
      - Accounts.ps1            : SOPORTE + usuario estandar por perfil
      - LocalPolicies.ps1       : directivas de seguridad local y politicas de usuario
      - DeviceAndDriverLock.ps1 : USB, instalacion de drivers y dispositivos
      - NetworkHosts.ps1        : bloqueo de sitios (hosts + navegador + DoH)
      - AuditAndBackup.ps1      : logging, respaldos y auditoria

.PARAMETER Accion
    Aplicar (por defecto), Revertir o Auditar.

.PARAMETER ProfileName
    Identificador de perfil en config/profiles.json (ej. call-center).

.PARAMETER StandardUserName
    Nombre del usuario estandar. Si se omite, se usa defaultUsername del perfil
    o se pregunta de forma interactiva.

.PARAMETER AdminUserName
    Nombre del usuario administrador local. Si se omite, se usa el valor de
    adminAccount.username en profiles.json o se pregunta de forma interactiva.

.PARAMETER Simulate
    Modo simulacion: no modifica nada, solo muestra que haria.

.PARAMETER Force
    Omite la confirmacion interactiva.

.PARAMETER Unattended
    Ejecucion desatendida (no pide datos; usa defaultUsername y -Force).

.PARAMETER ConfigPath
    Ruta alternativa a profiles.json.

.PARAMETER BlocklistPath
    Ruta alternativa al archivo de sitios bloqueados.

.EXAMPLE
    # Simulacion
    powershell -ExecutionPolicy Bypass -File .\src\Invoke-ImeHardening.ps1 -Simulate

.EXAMPLE
    # Aplicar con perfil call-center y confirmacion
    powershell -ExecutionPolicy Bypass -File .\src\Invoke-ImeHardening.ps1 -ProfileName call-center

.EXAMPLE
    # Aplicar desatendido (sin preguntas)
    powershell -ExecutionPolicy Bypass -File .\src\Invoke-ImeHardening.ps1 -ProfileName admisiones -Unattended

.EXAMPLE
    # Revertir
    powershell -ExecutionPolicy Bypass -File .\src\Invoke-ImeHardening.ps1 -Accion Revertir -ProfileName call-center
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Aplicar', 'Revertir', 'Auditar')]
    [string]$Accion = 'Aplicar',
    [string]$ProfileName,
    [string]$StandardUserName,
    [string]$AdminUserName,
    [switch]$Simulate,
    [switch]$Force,
    [switch]$Unattended,
    [string]$ConfigPath,
    [string]$BlocklistPath
)

$ErrorActionPreference = 'Stop'
$DataRoot = 'C:\ProgramData\WindowsHardening'
$RepoOwner = 'Jucolmona'
$RepoName = 'windows-administration-tools'
$RepoBranch = 'main'

# ----------------------------------------------------------------------------
# Resolucion de ubicacion de modulos y configuracion (local o desde GitHub)
# ----------------------------------------------------------------------------
function Resolve-ImeLocations {
    param([string]$DataRoot)

    $src = $PSScriptRoot
    $isLocal = $false
    if ($src) {
        $modsProbe = Join-Path $src 'modules\AuditAndBackup.ps1'
        $isLocal = (Test-Path -LiteralPath $modsProbe)
    }

    if ($isLocal) {
        $modsDir = Join-Path $src 'modules'
        $cfgDir = Join-Path $src '..\config'
        return [pscustomobject]@{ Modules = $modsDir; Config = $cfgDir }
    }

    # Ejecucion remota (irm | iex) o sin archivos hermanos: descargar al runtime.
    $rt = Join-Path $DataRoot 'runtime'
    $modsDir = Join-Path $rt 'modules'
    $cfgDir = Join-Path $rt 'config'
    foreach ($d in @($modsDir, $cfgDir)) {
        if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    }

    $base = "https://raw.githubusercontent.com/$RepoOwner/$RepoName/$RepoBranch"
    $files = @(
        @{ From = "$base/src/modules/AuditAndBackup.ps1";     To = Join-Path $modsDir 'AuditAndBackup.ps1' },
        @{ From = "$base/src/modules/Accounts.ps1";           To = Join-Path $modsDir 'Accounts.ps1' },
        @{ From = "$base/src/modules/LocalPolicies.ps1";      To = Join-Path $modsDir 'LocalPolicies.ps1' },
        @{ From = "$base/src/modules/DeviceAndDriverLock.ps1";To = Join-Path $modsDir 'DeviceAndDriverLock.ps1' },
        @{ From = "$base/src/modules/NetworkHosts.ps1";       To = Join-Path $modsDir 'NetworkHosts.ps1' },
        @{ From = "$base/config/profiles.json";               To = Join-Path $cfgDir 'profiles.json' },
        @{ From = "$base/config/sites-blocklist.txt";         To = Join-Path $cfgDir 'sites-blocklist.txt' }
    )
    foreach ($f in $files) {
        Write-Host "Descargando $($f.From) ..." -ForegroundColor Gray
        Invoke-WebRequest -Uri $f.From -OutFile $f.To -UseBasicParsing
    }
    return [pscustomobject]@{ Modules = $modsDir; Config = $cfgDir }
}

# ----------------------------------------------------------------------------
# Carga de modulos
# ----------------------------------------------------------------------------
$locations = Resolve-ImeLocations -DataRoot $DataRoot
. (Join-Path $locations.Modules 'AuditAndBackup.ps1')
. (Join-Path $locations.Modules 'Accounts.ps1')
. (Join-Path $locations.Modules 'LocalPolicies.ps1')
. (Join-Path $locations.Modules 'DeviceAndDriverLock.ps1')
. (Join-Path $locations.Modules 'NetworkHosts.ps1')

# ----------------------------------------------------------------------------
# Seleccion de perfil
# ----------------------------------------------------------------------------
function Select-ImeProfile {
    param([hashtable]$Context, [string]$Requested, [switch]$Unattended)
    $profiles = @($Context.Config.profiles)
    if ($Requested) {
        $p = $profiles | Where-Object { $_.id -eq $Requested } | Select-Object -First 1
        if (-not $p) { throw "Perfil no encontrado: $Requested" }
        return $p
    }
    if ($Unattended) {
        if ($profiles.Count -eq 1) { return $profiles[0] }
        throw 'Debe indicar -ProfileName en modo desatendido (hay mas de un perfil).'
    }
    Write-Host ''
    Write-Host 'Seleccione el perfil operativo:' -ForegroundColor Cyan
    for ($i = 0; $i -lt $profiles.Count; $i++) {
        Write-Host ("  [{0}] {1}" -f ($i + 1), $profiles[$i].displayName)
    }
    while ($true) {
        $sel = Read-Host 'Numero del perfil'
        $idx = 0
        if ([int]::TryParse($sel, [ref]$idx) -and $idx -ge 1 -and $idx -le $profiles.Count) {
            return $profiles[$idx - 1]
        }
        Write-Host '  Seleccion invalida.' -ForegroundColor Yellow
    }
}

# ----------------------------------------------------------------------------
# Programa principal
# ----------------------------------------------------------------------------
$exitCode = 0
try {
    Assert-ImeAdministrator

    $ctx = Initialize-ImeContext -DataRoot $DataRoot -Simulate:$Simulate
    Write-ImeLog $ctx "=== Inicio | Accion=$Accion | Simular=$($Simulate.IsPresent) ==="

    Test-ImeWindows $ctx | Out-Null

    $cfgFile = if ($ConfigPath) { $ConfigPath }
               else { Join-Path $locations.Config 'profiles.json' }
    $ctx.Config = Import-ImeConfig $ctx $cfgFile

    $ctx.Profile = Select-ImeProfile $ctx $ProfileName -Unattended:$Unattended
    Write-ImeLog $ctx "Perfil seleccionado: $($ctx.Profile.id) - $($ctx.Profile.displayName)"

    # Bloqueo de sitios: resolver ruta del archivo (parametro, perfil o pregunta interactiva)
    if ($ctx.Profile.policies.applyHostsBlocklist) {
        $blockFile = Resolve-ImeBlocklistPath $ctx $BlocklistPath $locations.Config -Unattended:$Unattended
        if ($blockFile) {
            $ctx.Blocklist = @(Import-ImeBlocklist $ctx $blockFile)
        }
        else {
            $ctx.Blocklist = @()
            Write-ImeLog $ctx 'Sin lista de sitios: no se bloquearan dominios.'
        }
    }
    else {
        $ctx.Blocklist = @()
        Write-ImeLog $ctx 'Bloqueo de sitios desactivado en este perfil.'
    }
    Write-ImeLog $ctx "Dominios bloqueados cargados: $($ctx.Blocklist.Count)"

    # --- Accion Auditar: solo reporta y termina ---
    if ($Accion -eq 'Auditar') {
        $user = $StandardUserName
        if (-not $user -and -not $Unattended) { $user = $ctx.Profile.defaultUsername }
        $adminUser = $AdminUserName
        if (-not $adminUser) { $adminUser = $ctx.Config.adminAccount.username }
        Invoke-ImeAudit $ctx $user $adminUser
        $exitCode = Complete-ImeRun $ctx 'Auditoria'
        exit $exitCode
    }

    # Resolver usuario estandar
    $stdUser = $null
    if ($Accion -eq 'Aplicar') {
        $stdUser = Resolve-ImeStandardUserName $ctx $StandardUserName -Unattended:$Unattended
    }
    else {
        $stdUser = $StandardUserName
        if (-not $stdUser -and -not $Unattended) {
            $stdUser = $ctx.Profile.defaultUsername
        }
    }

    # Resolver usuario administrador (solo relevante para Aplicar)
    $adminUser = $null
    if ($Accion -eq 'Aplicar') {
        $adminUser = Resolve-ImeAdminUserName $ctx $AdminUserName -Unattended:$Unattended
    }

    # Confirmacion
    if (-not $Force -and -not $Simulate -and -not $Unattended) {
        Write-Host ''
        Write-Host "Accion: $Accion" -ForegroundColor Cyan
        Write-Host ("  Perfil: {0} ({1})" -f $ctx.Profile.id, $ctx.Profile.displayName)
        if ($stdUser) { Write-Host "  Usuario estandar: $stdUser" }
        if ($adminUser) { Write-Host "  Administrador: $adminUser" }
        if ((Read-Host 'Continuar? (S/N)') -notmatch '^[sSyY]') {
            Write-ImeLog $ctx 'Cancelado por el usuario.'
            exit 0
        }
    }

    # Dispatch
    switch ($Accion) {
        'Aplicar' {
            $null = Initialize-ImeAdminAccount $ctx $adminUser
            if ($stdUser) {
                $null = Initialize-ImeStandardUser $ctx $stdUser
                Assert-ImeStandardUserIsolation $ctx $stdUser
            }
            Apply-ImeLocalPolicies $ctx $stdUser
            Apply-ImeDeviceAndDriverLock $ctx
            Apply-ImeNetworkRestrictions $ctx
        }
        'Revertir' {
            Revert-ImeLocalPolicies $ctx $stdUser
            Revert-ImeDeviceAndDriverLock $ctx
            Revert-ImeNetworkRestrictions $ctx
        }
    }

    Write-Host ''
    Write-ImeLog $ctx 'El usuario estandar debe cerrar sesion y volver a entrar; los navegadores deben reiniciarse (edge://policy para verificar).' 'AVISO'
    $exitCode = Complete-ImeRun $ctx $Accion
}
catch {
    $msg = $_.Exception.Message
    Write-Host "ERROR: $msg" -ForegroundColor Red
    try { if ($ctx) { Write-ImeLog $ctx $msg 'ERROR' } } catch { }
    $exitCode = 1
}
finally {
    if ($env:ADMIN_PASS) { Remove-Item Env:\ADMIN_PASS -ErrorAction SilentlyContinue }
}

exit $exitCode
