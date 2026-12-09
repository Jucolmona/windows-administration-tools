# Módulo: Accounts.ps1
# Cuentas locales: estandarización de SOPORTE, creación/aislamiento del
# usuario estándar según perfil, resolución de grupos por SID y carga temporal
# de NTUSER.DAT para aplicar políticas por usuario sin AD.

$SidAdministrators = 'S-1-5-32-544'
$SidUsers          = 'S-1-5-32-545'
$UserNameRegex     = '^[A-Za-z0-9._-]{1,20}$'
$ImeHiveName       = 'ImeUserHive_Tmp'

# --- Grupos locales por SID (idioma agnóstico) ---

function Get-ImeLocalGroupBySid {
    param([string]$Sid)
    try { return (Get-LocalGroup -SID $Sid -ErrorAction Stop).Name }
    catch { return $null }
}

function Add-ImeLocalGroupMember {
    param([string]$Sid, [string]$Member)
    $group = Get-ImeLocalGroupBySid $Sid
    if (-not $group) { throw "No se encontró el grupo local con SID $Sid" }
    try {
        Add-LocalGroupMember -Group $group -Member $Member -ErrorAction Stop
    }
    catch [Microsoft.PowerShell.Commands.MemberExistsException] {
        # ya es miembro: no es error
    }
}

function Test-ImeLocalUser {
    param([string]$Name)
    return [bool](Get-LocalUser -Name $Name -ErrorAction SilentlyContinue)
}

function Get-ImeUserSid {
    param([string]$Name)
    $u = Get-LocalUser -Name $Name -ErrorAction Stop
    return $u.SID.Value
}

function Test-ImeIsGroupMember {
    param([string]$Name, [string]$GroupSid)
    try {
        $group = Get-ImeLocalGroupBySid $GroupSid
        if (-not $group) { return $false }
        $members = @(Get-LocalGroupMember -Group $group -ErrorAction Stop | Where-Object { $_.Name -like "*\$Name" })
        return ($members.Count -gt 0)
    }
    catch {
        return $false
    }
}

# --- Manejo seguro de credenciales ---

function ConvertTo-ImePlainText {
    param([securestring]$Secure)
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

function Read-ImeSecurePassword {
    param([string]$Prompt = 'Contraseña del administrador', [int]$MinLength = 12)
    while ($true) {
        $a = Read-Host "$Prompt" -AsSecureString
        $b = Read-Host 'Repita la contraseña' -AsSecureString
        if ((ConvertTo-ImePlainText $a) -ne (ConvertTo-ImePlainText $b)) {
            Write-Host '  Las contraseñas no coinciden.' -ForegroundColor Yellow
            continue
        }
        if ($a.Length -lt $MinLength) {
            Write-Host "  Use al menos $MinLength caracteres." -ForegroundColor Yellow
            continue
        }
        return $a
    }
}

function Get-ImeSecurePassword {
    param([hashtable]$Context)
    if ($env:ADMIN_PASS) {
        return (ConvertTo-SecureString -String $env:ADMIN_PASS -AsPlainText -Force)
    }
    return (Read-ImeSecurePassword)
}

# --- Cuenta administrativa local (nombre configurable) ---

function Resolve-ImeAdminUserName {
    param([hashtable]$Context, [string]$Requested, [switch]$Unattended)
    if ($Requested) {
        if ($Requested -notmatch $UserNameRegex) { throw "Nombre de usuario inválido: $Requested" }
        return $Requested
    }
    $def = $Context.Config.adminAccount.username
    if ($Unattended) {
        if (-not $def) { throw 'No se indicó nombre de administrador y la configuración no define adminAccount.username.' }
        return $def
    }
    while ($true) {
        $msg = 'Nombre del usuario ADMINISTRADOR'
        if ($def) { $msg += " (Enter = '$def')" }
        $n = (Read-Host $msg).Trim()
        if (-not $n -and $def) { return $def }
        if ($n -match $UserNameRegex) { return $n }
        Write-Host '  Nombre inválido: 1-20 caracteres (letras, números, punto, guion o guion bajo).' -ForegroundColor Yellow
    }
}

function Initialize-ImeAdminAccount {
    param([hashtable]$Context, [string]$Name)
    $cfg = $Context.Config.adminAccount
    $name = $Name

    if (Test-ImeLocalUser $name) {
        Write-ImeLog $Context "El administrador '$name' ya existe; se valida su estado." 'AVISO'
        Add-ImeLocalGroupMember $SidAdministrators $name
        try { Enable-LocalUser -Name $name -ErrorAction SilentlyContinue } catch { }
        if ($cfg.passwordNeverExpires) {
            try { Set-LocalUser -Name $name -PasswordNeverExpires $true -ErrorAction SilentlyContinue } catch { }
        }
        Write-ImeLog $Context "Administrador '$name' verificado (habilitado y en Administradores)." 'OK'
        return $name
    }

    if ($Context.Simulate) {
        Write-ImeLog $Context "[SIMULACIÓN] Se crearía el administrador '$name'."
        return $name
    }

    $pass = Get-ImeSecurePassword $Context
    New-LocalUser -Name $name -Password $pass -FullName $cfg.fullName -Description $cfg.description `
        -PasswordNeverExpires:$([bool]$cfg.passwordNeverExpires) -AccountNeverExpires -ErrorAction Stop | Out-Null
    Add-ImeLocalGroupMember $SidAdministrators $name
    Write-ImeLog $Context "Administrador '$name' creado y agregado a Administradores." 'OK'
    return $name
}

# --- Usuario estándar según perfil ---

function Resolve-ImeStandardUserName {
    param([hashtable]$Context, [string]$Requested, [switch]$Unattended)
    if ($Requested) {
        if ($Requested -notmatch $UserNameRegex) { throw "Nombre de usuario inválido: $Requested" }
        return $Requested
    }
    $def = $Context.Profile.defaultUsername
    if ($Unattended) {
        if (-not $def) { throw 'No se indicó nombre de usuario y el perfil no define defaultUsername.' }
        return $def
    }
    while ($true) {
        $msg = 'Nombre del usuario ESTÁNDAR'
        if ($def) { $msg += " (Enter = '$def')" }
        $n = (Read-Host $msg).Trim()
        if (-not $n -and $def) { return $def }
        if ($n -match $UserNameRegex) { return $n }
        Write-Host '  Nombre inválido: 1-20 caracteres (letras, números, punto, guion o guion bajo).' -ForegroundColor Yellow
    }
}

function Initialize-ImeStandardUser {
    param([hashtable]$Context, [string]$Name)

    if (Test-ImeLocalUser $Name) {
        if (Test-ImeIsGroupMember $Name $SidAdministrators) {
            throw "El usuario '$Name' es administrador; no se le aplicarán políticas de usuario estándar."
        }
        Write-ImeLog $Context "El usuario estándar '$Name' ya existe; se reutiliza." 'AVISO'
    }
    else {
        if ($Context.Simulate) {
            Write-ImeLog $Context "[SIMULACIÓN] Se crearía el usuario estándar '$Name'."
        }
        else {
            New-LocalUser -Name $Name -NoPassword -UserMayNotChangePassword -AccountNeverExpires `
                -Description 'Usuario estándar (perfil estándar)' -ErrorAction Stop | Out-Null
            Write-ImeLog $Context "Usuario estándar '$Name' creado." 'OK'
        }
    }
    if (-not $Context.Simulate) {
        Add-ImeLocalGroupMember $SidUsers $Name
    }
    return $Name
}

function Assert-ImeStandardUserIsolation {
    param([hashtable]$Context, [string]$Name)
    if (Test-ImeIsGroupMember $Name $SidAdministrators) {
        throw "El usuario '$Name' pertenece a Administradores; aislamiento no válido."
    }
    $elevated = @('S-1-5-32-555', 'S-1-5-32-547', 'S-1-5-32-551')
    foreach ($gs in $elevated) {
        if (Test-ImeIsGroupMember $Name $gs) {
            Write-ImeLog $Context "El usuario '$Name' pertenece a un grupo con privilegios (SID $gs)." 'AVISO'
        }
    }
}

# --- Carga temporal de NTUSER.DAT (aplicar HKCU sin sesión iniciada) ---

function New-ImeUserProfile {
    param([string]$Sid, [string]$Name)
    if (-not ('ImeUserEnv' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class ImeUserEnv {
    [DllImport("userenv.dll", CharSet = CharSet.Unicode)]
    public static extern int CreateProfile(string pszUserSid, string pszUserName, StringBuilder pszProfilePath, uint cchProfilePath);
}
'@
    }
    $sb = New-Object System.Text.StringBuilder 260
    $hr = [ImeUserEnv]::CreateProfile($Sid, $Name, $sb, 260)
    if ($hr -ne 0 -and $hr -ne -2147024713) {
        throw ('No se pudo crear el perfil (HRESULT 0x{0:X8}).' -f $hr)
    }
    $path = $sb.ToString()
    if (-not $path) {
        $path = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$Sid" -ErrorAction SilentlyContinue).ProfileImagePath
    }
    return $path
}

function Get-ImeProfilePath {
    param([string]$Sid, [string]$Name)
    $prof = Get-CimInstance Win32_UserProfile | Where-Object { $_.SID -eq $Sid } | Select-Object -First 1
    if ($prof -and $prof.LocalPath) { return $prof.LocalPath }
    return (New-ImeUserProfile $Sid $Name)
}

function Mount-ImeUserHive {
    param([hashtable]$Context, [string]$Name)
    $sid = Get-ImeUserSid $Name

    if (Test-Path -LiteralPath "Registry::HKEY_USERS\$sid") {
        Write-ImeLog $Context "El usuario '$Name' tiene sesión abierta; los cambios aplicarán al volver a iniciar sesión." 'AVISO'
        return [pscustomobject]@{ Root = "HKU\$sid"; Loaded = $false }
    }

    $path = Get-ImeProfilePath $sid $Name
    $dat = Join-Path $path 'NTUSER.DAT'
    if (-not (Test-Path -LiteralPath $dat)) { throw "No se encontró $dat" }

    $null = & reg.exe unload "HKU\$ImeHiveName" 2>&1

    if ($Context.Simulate) {
        Write-ImeLog $Context "[SIMULACIÓN] Cargaría $dat en HKU\$ImeHiveName"
        return [pscustomobject]@{ Root = "HKU\<$Name>"; Loaded = $false }
    }

    $out = & reg.exe load "HKU\$ImeHiveName" $dat 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "No se pudo cargar el perfil de '$Name': $out" }
    return [pscustomobject]@{ Root = "HKU\$ImeHiveName"; Loaded = $true }
}

function Dismount-ImeUserHive {
    param([object]$Hive)
    if (-not $Hive -or -not $Hive.Loaded) { return }
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    for ($i = 1; $i -le 5; $i++) {
        $null = & reg.exe unload "HKU\$ImeHiveName" 2>&1
        if ($LASTEXITCODE -eq 0) { return }
        Start-Sleep -Milliseconds 500
    }
    Write-Host '  No se pudo descargar el perfil temporal; se liberará al reiniciar.' -ForegroundColor Yellow
}
