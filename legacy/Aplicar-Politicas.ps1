<#
.SYNOPSIS
    Crea un administrador local y un usuario estándar sin contraseña, y aplica
    (o revierte) políticas de seguridad locales y bloqueo de sitios web.
    Compatible con Windows 10 y Windows 11 (sin dominio). Solo herramientas nativas.

.DESCRIPTION
    - Crea un administrador local (nombre y contraseña los digita usted).
    - Crea un usuario estándar SIN contraseña (nombre lo digita usted).
    - Aplica las políticas SOLO al usuario estándar (perfil propio en el registro).
    - Actualiza el archivo hosts con los dominios de sitios.txt.
    - Escribe políticas de navegador (Edge/Chrome) para reforzar el bloqueo.
    - Todo se controla con config.json. Se puede revertir con -Accion Revertir.

.EXAMPLE
    # Primero una simulación (no cambia nada):
    powershell -ExecutionPolicy Bypass -File .\Aplicar-Politicas.ps1 -Simular

.EXAMPLE
    # Aplicar de verdad (crea usuarios y aplica políticas):
    powershell -ExecutionPolicy Bypass -File .\Aplicar-Politicas.ps1

.EXAMPLE
    # Solo aplicar políticas a un usuario estándar que ya existe:
    powershell -ExecutionPolicy Bypass -File .\Aplicar-Politicas.ps1 -OmitirCrearUsuarios -UsuarioEstandar operador1

.EXAMPLE
    # Revertir todo (no borra usuarios):
    powershell -ExecutionPolicy Bypass -File .\Aplicar-Politicas.ps1 -Accion Revertir
#>
#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding()]
param(
    [ValidateSet('Aplicar', 'Revertir')][string]$Accion = 'Aplicar',
    [string]$UsuarioEstandar,
    [switch]$OmitirCrearUsuarios,
    [switch]$Simular,
    [switch]$SinConfirmar,
    [string]$ArchivoConfig = (Join-Path $PSScriptRoot 'config.json'),
    [string]$ArchivoSitios = (Join-Path $PSScriptRoot 'sitios.txt')
)

# ----------------------------------------------------------------------------
# Constantes y estado
# ----------------------------------------------------------------------------
$SID_ADMINS = 'S-1-5-32-544'   # Administradores (independiente del idioma)
$SID_USERS  = 'S-1-5-32-545'   # Usuarios
$RegexNombre = '^[A-Za-z0-9._-]{1,20}$'
$HiveTemporal = 'PolLocales_Tmp'

$DirDatos = Join-Path $env:ProgramData 'PoliticasLocales'
if (-not (Test-Path -LiteralPath $DirDatos)) { New-Item -ItemType Directory -Path $DirDatos -Force | Out-Null }
$ArchivoLog = Join-Path $DirDatos ('log_{0}.txt' -f (Get-Date -Format 'yyyyMMdd'))

$script:Errores  = 0
$script:Entradas = New-Object System.Collections.ArrayList
$script:Claves   = New-Object System.Collections.ArrayList

# ----------------------------------------------------------------------------
# Utilidades generales
# ----------------------------------------------------------------------------
function Write-Log {
    param([string]$Mensaje, [string]$Nivel = 'INFO')
    $linea = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Nivel, $Mensaje
    $color = switch ($Nivel) { 'ERROR' { 'Red' } 'AVISO' { 'Yellow' } 'OK' { 'Green' } default { 'Gray' } }
    Write-Host $linea -ForegroundColor $color
    Add-Content -Path $ArchivoLog -Value $linea -Encoding UTF8
}

function ConvertTo-Plano {
    param([securestring]$Segura)
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Segura)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

function Comprobar-Sistema {
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        throw 'Ejecute el script en PowerShell de 64 bits (no en la versión x86).'
    }
    $os = Get-CimInstance Win32_OperatingSystem
    $build = [int]$os.BuildNumber
    if ($build -lt 10240) { throw "Sistema no compatible: $($os.Caption)." }
    $ver = if ($build -ge 22000) { 'Windows 11' } else { 'Windows 10' }
    Write-Log "Sistema detectado: $ver - $($os.Caption) (compilación $build)"
    if ($os.Caption -match 'Home|Core') {
        Write-Log 'Edición Home: algunas políticas pueden no aplicarse. Verifique cada una en un inicio de sesión de prueba.' 'AVISO'
    }
}

function Cargar-Config {
    if (-not (Test-Path -LiteralPath $ArchivoConfig)) { throw "No se encontró el archivo de configuración: $ArchivoConfig" }
    Get-Content -LiteralPath $ArchivoConfig -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Leer-Sitios {
    $res = New-Object System.Collections.Generic.List[string]
    if (-not (Test-Path -LiteralPath $ArchivoSitios)) {
        Write-Log "No se encontró $ArchivoSitios; no habrá dominios que bloquear." 'AVISO'
        return , $res.ToArray()
    }
    foreach ($linea in (Get-Content -LiteralPath $ArchivoSitios -Encoding UTF8)) {
        $d = ($linea -split '#')[0].Trim().ToLower()
        if (-not $d) { continue }
        $d = $d -replace '^[a-z]+://', ''
        $d = ($d -split '[/:?]')[0]
        if ($d -notmatch '^([a-z0-9-]+\.)+[a-z]{2,}$') {
            Write-Log "Dominio inválido omitido: $linea" 'AVISO'
            continue
        }
        if (-not $res.Contains($d)) { $res.Add($d) }
    }
    return , $res.ToArray()
}

# ----------------------------------------------------------------------------
# Registro (reg.exe, para poder escribir también en perfiles cargados)
# ----------------------------------------------------------------------------
function Invoke-Reg {
    param([string[]]$Argumentos)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $salida = & reg.exe @Argumentos 2>&1 | Out-String }
    finally { $ErrorActionPreference = $prev }
    [pscustomobject]@{ Codigo = $LASTEXITCODE; Salida = $salida.Trim() }
}

function Set-Reg {
    param($Raiz, $Ruta, $Nombre, $Valor, $Tipo)
    Write-Log ('  + {0}\{1}  {2} = {3}' -f $Raiz, $Ruta, $Nombre, $Valor)
    if ($Simular) { return }
    $r = Invoke-Reg @('add', "$Raiz\$Ruta", '/v', $Nombre, '/t', $Tipo, '/d', [string]$Valor, '/f')
    if ($r.Codigo -ne 0) { Write-Log "    Falló: $($r.Salida)" 'ERROR'; $script:Errores++ }
}

function Quitar-Valor {
    param($Raiz, $Ruta, $Nombre)
    Write-Log ('  - {0}\{1}  {2}' -f $Raiz, $Ruta, $Nombre)
    if ($Simular) { return }
    [void](Invoke-Reg @('delete', "$Raiz\$Ruta", '/v', $Nombre, '/f'))   # si no existe, no es error
}

function Quitar-Clave {
    param($Raiz, $Ruta)
    Write-Log ('  - clave {0}\{1}' -f $Raiz, $Ruta)
    if ($Simular) { return }
    [void](Invoke-Reg @('delete', "$Raiz\$Ruta", '/f'))
}

# ----------------------------------------------------------------------------
# Definición de políticas (una sola lista sirve para aplicar y para revertir)
#   Ambito: 'U' = por usuario (HKCU del usuario estándar), 'E' = del equipo (HKLM)
# ----------------------------------------------------------------------------
function Nueva-Entrada {
    param($Ambito, $Ruta, $Nombre, $Valor, $Tipo = 'REG_DWORD', $Restaurar = $null)
    [void]$script:Entradas.Add([pscustomobject]@{
            Ambito = $Ambito; Ruta = $Ruta; Nombre = $Nombre
            Valor = [string]$Valor; Tipo = $Tipo; Restaurar = $Restaurar
        })
}

function Nueva-ClavePropia {
    param($Ambito, $Ruta)
    [void]$script:Claves.Add([pscustomobject]@{ Ambito = $Ambito; Ruta = $Ruta })
}

function Construir-Politicas {
    param($Cfg, [string[]]$Dominios)
    $script:Entradas.Clear()
    $script:Claves.Clear()

    $exp = 'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'
    $sys = 'Software\Microsoft\Windows\CurrentVersion\Policies\System'

    # 1) Panel de control (y Configuración)
    if ($Cfg.bloquearPanelDeControl) {
        Nueva-Entrada 'U' $exp 'NoControlPanel' 1
    }

    # 2) Propiedades de la barra de tareas
    if ($Cfg.bloquearBarraDeTareas) {
        Nueva-Entrada 'U' $exp 'LockTaskbar' 1
        Nueva-Entrada 'U' $exp 'NoSetTaskbar' 1
    }

    # 3) Colores y temas
    if ($Cfg.bloquearColoresYTemas) {
        Nueva-Entrada 'U' $exp 'NoThemesTab' 1
        Nueva-Entrada 'U' $sys 'NoDispAppearancePage' 1
        Nueva-Entrada 'U' $sys 'NoDispBackgroundPage' 1
        Nueva-Entrada 'U' 'Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop' 'NoChangingWallPaper' 1
    }

    # 4) Memorias USB
    if ($Cfg.bloquearUSB) {
        if ($Cfg.usbModo -in 'usuario', 'ambos') {
            Nueva-Entrada 'U' 'Software\Policies\Microsoft\Windows\RemovableStorageDevices' 'Deny_All' 1
        }
        if ($Cfg.usbModo -in 'equipo', 'ambos') {
            Nueva-Entrada 'E' 'SYSTEM\CurrentControlSet\Services\USBSTOR' 'Start' 4 'REG_DWORD' 3
        }
    }

    # 5) Administrador de dispositivos y herramientas administrativas
    if ($Cfg.bloquearHerramientasAdministrativas) {
        Nueva-Entrada 'U' 'Software\Policies\Microsoft\MMC' 'RestrictToPermittedSnapins' 1
        Nueva-Entrada 'U' 'Software\Policies\Microsoft\MMC' 'RestrictAuthorMode' 1
        $lista = @($Cfg.ejecutablesBloqueados | Where-Object { $_ })
        if ($lista.Count -gt 0) {
            Nueva-Entrada 'U' $exp 'DisallowRun' 1
            Nueva-ClavePropia 'U' "$exp\DisallowRun"
            $i = 1
            foreach ($e in $lista) { Nueva-Entrada 'U' "$exp\DisallowRun" "$i" $e 'REG_SZ'; $i++ }
        }
    }

    # Evita que el usuario deshaga las políticas editando su propio registro
    if ($Cfg.bloquearRegistro) {
        Nueva-Entrada 'U' $sys 'DisableRegistryTools' 1
    }

    # 6) Bloqueo por navegador (Edge y Chrome), refuerza al archivo hosts
    if ($Cfg.bloquearSitiosNavegador) {
        foreach ($r in @('SOFTWARE\Policies\Microsoft\Edge\URLBlocklist', 'SOFTWARE\Policies\Google\Chrome\URLBlocklist')) {
            Nueva-ClavePropia 'E' $r
            $i = 1
            foreach ($d in $Dominios) { Nueva-Entrada 'E' $r "$i" $d 'REG_SZ'; $i++ }
        }
    }

    # 7) Sin DNS sobre HTTPS, para que hosts no se salte
    if ($Cfg.desactivarDoH) {
        Nueva-Entrada 'E' 'SOFTWARE\Policies\Microsoft\Edge' 'DnsOverHttpsMode' 'off' 'REG_SZ'
        Nueva-Entrada 'E' 'SOFTWARE\Policies\Google\Chrome' 'DnsOverHttpsMode' 'off' 'REG_SZ'
        Nueva-Entrada 'E' 'SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS' 'Enabled' 0
        Nueva-Entrada 'E' 'SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS' 'Locked' 1
    }
}

function Raiz-De {
    param($Ambito, $RaizUsuario)
    if ($Ambito -eq 'E') { 'HKLM' } else { $RaizUsuario }
}

# ----------------------------------------------------------------------------
# Usuarios locales
# ----------------------------------------------------------------------------
function Leer-Nombre {
    param([string]$Mensaje, [switch]$Opcional)
    while ($true) {
        $n = (Read-Host $Mensaje).Trim()
        if (-not $n -and $Opcional) { return $null }
        if ($n -match $RegexNombre) { return $n }
        Write-Host '  Nombre inválido: use de 1 a 20 caracteres (letras, números, punto, guion o guion bajo).' -ForegroundColor Yellow
    }
}

function Leer-Clave {
    while ($true) {
        $c1 = Read-Host 'Contraseña del administrador' -AsSecureString
        $c2 = Read-Host 'Repita la contraseña' -AsSecureString
        if ((ConvertTo-Plano $c1) -ne (ConvertTo-Plano $c2)) {
            Write-Host '  Las contraseñas no coinciden.' -ForegroundColor Yellow; continue
        }
        if ($c1.Length -lt 8) {
            Write-Host '  Use al menos 8 caracteres.' -ForegroundColor Yellow; continue
        }
        return $c1
    }
}

function Agregar-AGrupo {
    param([string]$Sid, [string]$Miembro)
    $g = Get-LocalGroup -SID $Sid
    try { Add-LocalGroupMember -Group $g.Name -Member $Miembro -ErrorAction Stop }
    catch [Microsoft.PowerShell.Commands.MemberExistsException] { }
}

function Es-Administrador {
    param([string]$Nombre)
    try {
        $g = Get-LocalGroup -SID $SID_ADMINS
        $m = Get-LocalGroupMember -Group $g.Name -ErrorAction Stop | Where-Object { $_.Name -like "*\$Nombre" }
        return [bool]$m
    }
    catch {
        Write-Log "No se pudo comprobar si '$Nombre' es administrador: $($_.Exception.Message)" 'AVISO'
        return $false
    }
}

function Crear-UsuarioAdministrador {
    $nombre = Leer-Nombre 'Nombre del nuevo usuario ADMINISTRADOR (Enter para omitir)' -Opcional
    if (-not $nombre) { Write-Log 'Se omite la creación del administrador.'; return $null }
    if ($Simular) { Write-Log "[SIMULACIÓN] Se crearía el administrador '$nombre' (contraseña digitada por usted)."; return $nombre }

    if (Get-LocalUser -Name $nombre -ErrorAction SilentlyContinue) {
        Write-Log "El usuario '$nombre' ya existe. Se confirma que sea administrador (su contraseña no se modifica)." 'AVISO'
        Agregar-AGrupo $SID_ADMINS $nombre
        return $nombre
    }
    for ($intento = 1; $intento -le 3; $intento++) {
        $clave = Leer-Clave
        try {
            New-LocalUser -Name $nombre -Password $clave -Description 'Administrador local (script de políticas)' `
                -PasswordNeverExpires -AccountNeverExpires -ErrorAction Stop | Out-Null
            Agregar-AGrupo $SID_ADMINS $nombre
            Write-Log "Administrador '$nombre' creado." 'OK'
            return $nombre
        }
        catch { Write-Log "No se pudo crear el administrador: $($_.Exception.Message)" 'ERROR' }
    }
    throw 'No se pudo crear el administrador tras 3 intentos.'
}

function Obtener-NombreEstandar {
    $n = $UsuarioEstandar
    if ($n) {
        if ($n -notmatch $RegexNombre) { throw "Nombre de usuario inválido: $n" }
        return $n
    }
    return (Leer-Nombre 'Nombre del usuario ESTÁNDAR')
}

function Crear-UsuarioEstandar {
    $nombre = Obtener-NombreEstandar
    if ($Simular) { Write-Log "[SIMULACIÓN] Se crearía el usuario estándar '$nombre' SIN contraseña."; return $nombre }

    if (Get-LocalUser -Name $nombre -ErrorAction SilentlyContinue) {
        if (Es-Administrador $nombre) { throw "El usuario '$nombre' es administrador; no se le aplicarán políticas de usuario estándar." }
        Write-Log "El usuario estándar '$nombre' ya existe; se reutiliza." 'AVISO'
    }
    else {
        New-LocalUser -Name $nombre -NoPassword -UserMayNotChangePassword -AccountNeverExpires `
            -Description 'Usuario estándar (script de políticas)' -ErrorAction Stop | Out-Null
        Write-Log "Usuario estándar '$nombre' creado sin contraseña." 'OK'
    }
    Agregar-AGrupo $SID_USERS $nombre
    return $nombre
}

function Obtener-UsuarioEstandarExistente {
    $n = Obtener-NombreEstandar
    if (-not $Simular) {
        if (-not (Get-LocalUser -Name $n -ErrorAction SilentlyContinue)) { throw "El usuario '$n' no existe." }
        if (Es-Administrador $n) { throw "El usuario '$n' es administrador." }
    }
    return $n
}

# ----------------------------------------------------------------------------
# Perfil del usuario estándar (para escribir su HKCU sin que haya iniciado sesión)
# ----------------------------------------------------------------------------
function Crear-Perfil {
    param([string]$Sid, [string]$Nombre)
    if (-not ('PolLocUserEnv' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class PolLocUserEnv {
    [DllImport("userenv.dll", CharSet = CharSet.Unicode)]
    public static extern int CreateProfile(string pszUserSid, string pszUserName, StringBuilder pszProfilePath, uint cchProfilePath);
}
'@
    }
    $sb = New-Object System.Text.StringBuilder 260
    $hr = [PolLocUserEnv]::CreateProfile($Sid, $Nombre, $sb, 260)
    if ($hr -ne 0 -and $hr -ne -2147024713) {
        throw ('No se pudo crear el perfil del usuario (HRESULT 0x{0:X8}). Inicie sesión una vez con ese usuario, ciérrela y vuelva a ejecutar con -OmitirCrearUsuarios.' -f $hr)
    }
    $ruta = $sb.ToString()
    if (-not $ruta) {
        $ruta = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$Sid" -ErrorAction SilentlyContinue).ProfileImagePath
    }
    Write-Log "Perfil creado en $ruta"
    return $ruta
}

function Abrir-HiveUsuario {
    param([string]$Nombre)
    $sid = (Get-LocalUser -Name $Nombre -ErrorAction Stop).SID.Value

    # Si el usuario tiene la sesión abierta, su hive ya está cargado
    if (Test-Path -LiteralPath "Registry::HKEY_USERS\$sid") {
        Write-Log "El usuario '$Nombre' tiene sesión abierta; los cambios aplicarán al volver a iniciar sesión." 'AVISO'
        return [pscustomobject]@{ Raiz = "HKU\$sid"; Cargado = $false }
    }

    $perfil = Get-CimInstance Win32_UserProfile | Where-Object { $_.SID -eq $sid } | Select-Object -First 1
    $ruta = if ($perfil) { $perfil.LocalPath } else { Crear-Perfil $sid $Nombre }
    $dat = Join-Path $ruta 'NTUSER.DAT'
    if (-not (Test-Path -LiteralPath $dat)) { throw "No se encontró $dat" }

    [void](Invoke-Reg @('unload', "HKU\$HiveTemporal"))   # por si quedó cargado de una corrida anterior
    $r = Invoke-Reg @('load', "HKU\$HiveTemporal", $dat)
    if ($r.Codigo -ne 0) { throw "No se pudo cargar el perfil de '$Nombre': $($r.Salida)" }
    return [pscustomobject]@{ Raiz = "HKU\$HiveTemporal"; Cargado = $true }
}

function Cerrar-HiveUsuario {
    param($Hive)
    if (-not $Hive -or -not $Hive.Cargado) { return }
    [gc]::Collect(); [gc]::WaitForPendingFinalizers()
    for ($i = 1; $i -le 5; $i++) {
        $r = Invoke-Reg @('unload', "HKU\$HiveTemporal")
        if ($r.Codigo -eq 0) { return }
        Start-Sleep -Milliseconds 500
    }
    Write-Log 'No se pudo descargar el perfil temporal; se liberará al reiniciar el equipo.' 'AVISO'
}

# ----------------------------------------------------------------------------
# Aplicar / revertir políticas del registro
# ----------------------------------------------------------------------------
function Procesar-Politicas {
    param([string]$Modo, [string]$Usuario)
    $hive = $null
    $raizU = $null
    try {
        if ($Usuario) {
            if ($Simular) { $raizU = "HKU\<$Usuario>" }
            else { $hive = Abrir-HiveUsuario $Usuario; $raizU = $hive.Raiz }
        }
        else {
            Write-Log 'Sin usuario estándar indicado: se omiten las políticas por usuario.' 'AVISO'
        }

        Write-Log "--- $Modo políticas del registro ---"
        foreach ($c in $script:Claves) {
            $raiz = Raiz-De $c.Ambito $raizU
            if ($raiz) { Quitar-Clave $raiz $c.Ruta }
        }
        foreach ($e in $script:Entradas) {
            $raiz = Raiz-De $e.Ambito $raizU
            if (-not $raiz) { continue }
            if ($Modo -eq 'Aplicar') { Set-Reg $raiz $e.Ruta $e.Nombre $e.Valor $e.Tipo }
            elseif ($null -ne $e.Restaurar) { Set-Reg $raiz $e.Ruta $e.Nombre $e.Restaurar $e.Tipo }
            else { Quitar-Valor $raiz $e.Ruta $e.Nombre }
        }
    }
    finally { Cerrar-HiveUsuario $hive }
}

# ----------------------------------------------------------------------------
# Archivo hosts
# ----------------------------------------------------------------------------
function Actualizar-Hosts {
    param([string[]]$Dominios, [bool]$Quitar)
    $ruta = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    $ini = '# >>> POLITICAS-LOCALES INICIO (no editar este bloque)'
    $fin = '# <<< POLITICAS-LOCALES FIN'

    Write-Log "--- Archivo hosts ($(if ($Quitar) { 'quitar bloque' } else { 'actualizar bloque' })) ---"
    $lineas = [IO.File]::ReadAllLines($ruta)

    $salida = New-Object System.Collections.Generic.List[string]
    $dentro = $false
    foreach ($l in $lineas) {
        if ($l.Trim() -eq $ini) { $dentro = $true; continue }
        if ($l.Trim() -eq $fin) { $dentro = $false; continue }
        if (-not $dentro) { $salida.Add($l) }
    }
    while ($salida.Count -gt 0 -and [string]::IsNullOrWhiteSpace($salida[$salida.Count - 1])) {
        $salida.RemoveAt($salida.Count - 1)
    }

    $agregados = 0
    if (-not $Quitar -and $Dominios.Count -gt 0) {
        # Dominios que ya estaban en el hosts (fuera del bloque): no se duplican
        $existentes = @{}
        foreach ($l in $salida) {
            $t = $l.Trim()
            if (-not $t -or $t.StartsWith('#')) { continue }
            $partes = $t -split '\s+'
            for ($i = 1; $i -lt $partes.Count; $i++) {
                if ($partes[$i].StartsWith('#')) { break }
                $existentes[$partes[$i].ToLower()] = $true
            }
        }
        $bloque = New-Object System.Collections.Generic.List[string]
        foreach ($d in $Dominios) {
            $hosts = @($d)
            if (-not $d.StartsWith('www.')) { $hosts += "www.$d" }
            foreach ($h in $hosts) {
                if (-not $existentes.ContainsKey($h)) { $bloque.Add("0.0.0.0 $h"); $agregados++ }
            }
        }
        if ($bloque.Count -gt 0) {
            $salida.Add('')
            $salida.Add($ini)
            $salida.AddRange($bloque)
            $salida.Add($fin)
        }
    }

    Write-Log "  Entradas en el bloque: $agregados"
    if ($Simular) { return }

    $copia = Join-Path $DirDatos ('hosts.bak_{0}' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
    Copy-Item -LiteralPath $ruta -Destination $copia -Force
    Get-ChildItem -LiteralPath $DirDatos -Filter 'hosts.bak_*' | Sort-Object LastWriteTime -Descending |
        Select-Object -Skip 10 | Remove-Item -Force -ErrorAction SilentlyContinue
    Write-Log "  Copia de seguridad: $copia"

    try {
        $f = Get-Item -LiteralPath $ruta
        if ($f.IsReadOnly) { $f.IsReadOnly = $false }
        [IO.File]::WriteAllLines($ruta, $salida.ToArray(), (New-Object System.Text.UTF8Encoding($false)))
        ipconfig.exe /flushdns | Out-Null
        Write-Log '  hosts actualizado y caché DNS vaciada.' 'OK'
    }
    catch {
        Write-Log "  No se pudo escribir el hosts (¿antivirus o permisos?): $($_.Exception.Message)" 'ERROR'
        $script:Errores++
    }
}

# ----------------------------------------------------------------------------
# Programa principal
# ----------------------------------------------------------------------------
try {
    Write-Log "=== Inicio | Acción=$Accion | Simular=$($Simular.IsPresent) ==="
    Comprobar-Sistema
    $cfg = Cargar-Config
    $dominios = @(Leer-Sitios)
    Write-Log "Dominios cargados: $($dominios.Count)"

    # Al revertir se consideran TODAS las políticas, aunque config.json haya cambiado
    $cfgEfectiva = $cfg
    if ($Accion -eq 'Revertir') {
        $cfgEfectiva = [pscustomobject]@{
            bloquearPanelDeControl              = $true
            bloquearBarraDeTareas               = $true
            bloquearColoresYTemas               = $true
            bloquearUSB                         = $true
            usbModo                             = 'ambos'
            bloquearHerramientasAdministrativas = $true
            bloquearRegistro                    = $true
            ejecutablesBloqueados               = @($cfg.ejecutablesBloqueados)
            bloquearSitiosNavegador             = $true
            desactivarDoH                       = $true
        }
    }
    Construir-Politicas $cfgEfectiva $dominios

    if (-not $SinConfirmar -and -not $Simular) {
        Write-Host ''
        Write-Host "Acción: $Accion" -ForegroundColor Cyan
        foreach ($p in $cfgEfectiva.PSObject.Properties) {
            if ($p.Value -is [bool]) { Write-Host ('  [{0}] {1}' -f $(if ($p.Value) { 'X' } else { ' ' }), $p.Name) }
        }
        Write-Host ("  Modo USB: {0} | Dominios: {1}" -f $cfgEfectiva.usbModo, $dominios.Count)
        if ((Read-Host '¿Continuar? (S/N)') -notmatch '^[sSyY]') { Write-Log 'Cancelado por el usuario.'; return }
    }

    if ($Accion -eq 'Aplicar') {
        if ($OmitirCrearUsuarios) {
            $usuario = Obtener-UsuarioEstandarExistente
        }
        else {
            [void](Crear-UsuarioAdministrador)
            $usuario = Crear-UsuarioEstandar
        }
        Procesar-Politicas 'Aplicar' $usuario
        if ($cfg.bloquearSitiosHosts) { Actualizar-Hosts $dominios $false }
    }
    else {
        $usuario = $UsuarioEstandar
        if (-not $usuario) { $usuario = Leer-Nombre 'Usuario estándar al que se le quitan las políticas (Enter para omitir)' -Opcional }
        if ($usuario -and -not $Simular -and -not (Get-LocalUser -Name $usuario -ErrorAction SilentlyContinue)) {
            throw "El usuario '$usuario' no existe."
        }
        Procesar-Politicas 'Revertir' $usuario
        Actualizar-Hosts $dominios $true
    }

    Write-Host ''
    if ($script:Errores -gt 0) { Write-Log "Terminado con $($script:Errores) error(es). Revise el log: $ArchivoLog" 'ERROR' }
    else { Write-Log "Proceso terminado sin errores. Log: $ArchivoLog" 'OK' }
    if (-not $Simular) {
        Write-Log 'El usuario estándar debe cerrar sesión y volver a entrar; los navegadores deben reiniciarse (edge://policy para verificar).' 'AVISO'
    }
}
catch {
    Write-Log $_.Exception.Message 'ERROR'
    exit 1
}
