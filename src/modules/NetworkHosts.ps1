# Módulo: NetworkHosts.ps1
# Bloqueo de sitios: archivo hosts (bloque idempotente), lista de bloqueo de
# navegador (Edge/Chrome URLBlocklist) y desactivación de DNS-over-HTTPS.
# Depende de: AuditAndBackup.ps1, LocalPolicies.ps1.

function Import-ImeBlocklist {
    param([hashtable]$Context, [string]$Path)
    $res = New-Object System.Collections.Generic.List[string]
    if (-not (Test-Path -LiteralPath $Path)) {
        Write-ImeLog $Context "No se encontró $Path; no habrá dominios que bloquear." 'AVISO'
        return @()
    }
    foreach ($line in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
        $d = ($line -split '#')[0].Trim().ToLower()
        if (-not $d) { continue }
        $d = $d -replace '^[a-z]+://', ''
        $d = ($d -split '[/:?]')[0]
        if ($d -notmatch '^([a-z0-9-]+\.)+[a-z]{2,}$') {
            Write-ImeLog $Context "Dominio inválido omitido: $line" 'AVISO'
            continue
        }
        if (-not $res.Contains($d)) { $res.Add($d) }
    }
    return $res.ToArray()
}

function Resolve-ImeBlocklistPath {
    param([hashtable]$Context, [string]$Requested, [string]$ConfigDir, [switch]$Unattended)
    # 1. Parámetro explícito (-BlocklistPath)
    if ($Requested) { return $Requested }
    # 2. Archivo definido por el perfil (blocklistFile)
    $profFile = $Context.Profile.blocklistFile
    if ($profFile) {
        if ([IO.Path]::IsPathRooted($profFile)) { return $profFile }
        return (Join-Path $ConfigDir $profFile)
    }
    # 3. Archivo por defecto (defaults.blocklistFile o sites-blocklist.txt)
    $defFile = $Context.Config.defaults.blocklistFile
    $defPath = if ($defFile) { Join-Path $ConfigDir $defFile } else { Join-Path $ConfigDir 'sites-blocklist.txt' }
    # 4. Pregunta interactiva
    if (-not $Unattended) {
        Write-Host ''
        Write-Host 'Lista de sitios a bloquear:' -ForegroundColor Cyan
        $ans = (Read-Host "  Ruta del archivo .txt (Enter = ejemplo del repo; N = sin bloqueo)").Trim()
        if ($ans -eq '') { return $defPath }
        if ($ans -match '^[nN]$') { return $null }
        return $ans
    }
    return $defPath
}

function Update-ImeHostsBlock {
    param([hashtable]$Context, [string[]]$Domains, [switch]$Remove)
    $path = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    $ini = '# BEGIN HARDENING-BLOCKLIST'
    $fin = '# END HARDENING-BLOCKLIST'

    Write-ImeLog $Context ("--- Archivo hosts ($(if ($Remove) { 'quitar bloque' } else { 'actualizar bloque' })) ---")
    if (-not (Test-Path -LiteralPath $path)) { throw "No se encontró $path" }
    $lineas = [IO.File]::ReadAllLines($path)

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
    if (-not $Remove -and @($Domains).Count -gt 0) {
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
        foreach ($d in $Domains) {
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

    Write-ImeLog $Context "  Entradas en el bloque: $agregados"
    if ($Context.Simulate) { return }

    Backup-ImeFile $Context $path 'hosts'
    try {
        $f = Get-Item -LiteralPath $path
        if ($f.IsReadOnly) { $f.IsReadOnly = $false }
        [IO.File]::WriteAllLines($path, $salida.ToArray(), (New-Object System.Text.UTF8Encoding($false)))
        $null = & ipconfig.exe /flushdns
        Write-ImeLog $Context '  hosts actualizado y caché DNS vaciada.' 'OK'
    }
    catch {
        Write-ImeLog $Context "  No se pudo escribir el hosts (¿antivirus o permisos?): $($_.Exception.Message)" 'ERROR'
    }
}

function Set-ImeBrowserBlocklist {
    param([hashtable]$Context, [string[]]$Domains)
    foreach ($r in @('SOFTWARE\Policies\Microsoft\Edge\URLBlocklist', 'SOFTWARE\Policies\Google\Chrome\URLBlocklist')) {
        Remove-ImeRegKey $Context 'HKLM' $r
        $i = 1
        foreach ($d in $Domains) {
            Set-ImeRegValue $Context 'HKLM' $r "$i" $d 'REG_SZ'
            $i++
        }
    }
    # Desactivar DNS-over-HTTPS para que el archivo hosts no se pueda saltar.
    Set-ImeRegValue $Context 'HKLM' 'SOFTWARE\Policies\Microsoft\Edge' 'DnsOverHttpsMode' 'off' 'REG_SZ'
    Set-ImeRegValue $Context 'HKLM' 'SOFTWARE\Policies\Google\Chrome' 'DnsOverHttpsMode' 'off' 'REG_SZ'
    Set-ImeRegValue $Context 'HKLM' 'SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS' 'Enabled' 0
    Set-ImeRegValue $Context 'HKLM' 'SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS' 'Locked' 1
}

function Apply-ImeNetworkRestrictions {
    param([hashtable]$Context)
    $p = $Context.Profile.policies
    if (-not $p.applyHostsBlocklist) {
        Write-ImeLog $Context 'Bloqueo de sitios desactivado en este perfil.'
        return
    }
    Write-ImeLog $Context '--- Bloqueo de sitios (hosts + navegador) ---'
    Update-ImeHostsBlock $Context $Context.Blocklist
    Set-ImeBrowserBlocklist $Context $Context.Blocklist
}

function Revert-ImeNetworkRestrictions {
    param([hashtable]$Context)
    Write-ImeLog $Context '--- Revertir bloqueo de sitios ---'
    Update-ImeHostsBlock $Context $Context.Blocklist -Remove
    foreach ($r in @('SOFTWARE\Policies\Microsoft\Edge\URLBlocklist', 'SOFTWARE\Policies\Google\Chrome\URLBlocklist')) {
        Remove-ImeRegKey $Context 'HKLM' $r
    }
    Remove-ImeRegValue $Context 'HKLM' 'SOFTWARE\Policies\Microsoft\Edge' 'DnsOverHttpsMode'
    Remove-ImeRegValue $Context 'HKLM' 'SOFTWARE\Policies\Google\Chrome' 'DnsOverHttpsMode'
    Remove-ImeRegValue $Context 'HKLM' 'SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS' 'Enabled'
    Remove-ImeRegValue $Context 'HKLM' 'SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS' 'Locked'
}
