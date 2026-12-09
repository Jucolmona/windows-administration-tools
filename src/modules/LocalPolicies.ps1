# Módulo: LocalPolicies.ps1
# Directivas de seguridad local (secedit) y políticas de usuario estándar vía
# registro (HKCU cargado desde NTUSER.DAT), con aplicación y reversión idempotente.
# Depende de: AuditAndBackup.ps1, Accounts.ps1.

# --- Primitivas de escritura en el registro (reg.exe) ---

function Invoke-ImeReg {
    param([string[]]$Arguments)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $out = & reg.exe @Arguments 2>&1 | Out-String }
    finally { $ErrorActionPreference = $prev }
    return [pscustomobject]@{ Code = $LASTEXITCODE; Output = $out.Trim() }
}

function Set-ImeRegValue {
    param([hashtable]$Context, [string]$Root, [string]$Path, [string]$Name, [string]$Value, [string]$Type = 'REG_DWORD')
    Write-ImeLog $Context ("  + {0}\{1}  {2} = {3}" -f $Root, $Path, $Name, $Value)
    if ($Context.Simulate) { return }
    $r = Invoke-ImeReg @('add', "$Root\$Path", '/v', $Name, '/t', $Type, '/d', $Value, '/f')
    if ($r.Code -ne 0) { Write-ImeLog $Context "    Falló: $($r.Output)" 'ERROR' }
}

function Remove-ImeRegValue {
    param([hashtable]$Context, [string]$Root, [string]$Path, [string]$Name)
    Write-ImeLog $Context ("  - {0}\{1}  {2}" -f $Root, $Path, $Name)
    if ($Context.Simulate) { return }
    $null = Invoke-ImeReg @('delete', "$Root\$Path", '/v', $Name, '/f')
}

function Remove-ImeRegKey {
    param([hashtable]$Context, [string]$Root, [string]$Path)
    Write-ImeLog $Context ("  - clave {0}\{1}" -f $Root, $Path)
    if ($Context.Simulate) { return }
    $null = Invoke-ImeReg @('delete', "$Root\$Path", '/f')
}

# --- Construcción declarativa del conjunto de políticas de usuario ---

function Build-ImeUserPolicySet {
    param([hashtable]$Context)
    $p = $Context.Profile.policies
    $entries = @()
    $keys = @()

    $exp = 'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'
    $sys = 'Software\Microsoft\Windows\CurrentVersion\Policies\System'

    if ($p.blockControlPanel) {
        $entries += [pscustomobject]@{ Path = $exp; Name = 'NoControlPanel'; Value = '1'; Type = 'REG_DWORD' }
    }
    if ($p.blockThemesAndWallpaper) {
        $entries += [pscustomobject]@{ Path = $exp; Name = 'NoThemesTab'; Value = '1'; Type = 'REG_DWORD' }
        $entries += [pscustomobject]@{ Path = $sys; Name = 'NoDispAppearancePage'; Value = '1'; Type = 'REG_DWORD' }
        $entries += [pscustomobject]@{ Path = $sys; Name = 'NoDispBackgroundPage'; Value = '1'; Type = 'REG_DWORD' }
        $entries += [pscustomobject]@{ Path = 'Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop'; Name = 'NoChangingWallPaper'; Value = '1'; Type = 'REG_DWORD' }
    }
    if ($p.blockRegistryTools) {
        $entries += [pscustomobject]@{ Path = $sys; Name = 'DisableRegistryTools'; Value = '1'; Type = 'REG_DWORD' }
    }
    if ($p.blockCmdAndPowerShell) {
        $entries += [pscustomobject]@{ Path = $sys; Name = 'DisableCMD'; Value = '2'; Type = 'REG_DWORD' }
    }
    if ($p.blockAdminTools) {
        $entries += [pscustomobject]@{ Path = 'Software\Policies\Microsoft\MMC'; Name = 'RestrictToPermittedSnapins'; Value = '1'; Type = 'REG_DWORD' }
        $entries += [pscustomobject]@{ Path = 'Software\Policies\Microsoft\MMC'; Name = 'RestrictAuthorMode'; Value = '1'; Type = 'REG_DWORD' }
    }

    # DisallowRun: lista de ejecutables bloqueados (herramientas admin + cmd/PowerShell)
    $blocked = @()
    if ($p.blockAdminTools) { $blocked += @($Context.Config.defaults.blockedExecutables) }
    if ($p.blockCmdAndPowerShell) { $blocked += @('cmd.exe', 'powershell.exe', 'powershell_ise.exe', 'pwsh.exe') }
    $blocked = @($blocked | Where-Object { $_ } | Select-Object -Unique)
    if ($blocked.Count -gt 0) {
        $entries += [pscustomobject]@{ Path = $exp; Name = 'DisallowRun'; Value = '1'; Type = 'REG_DWORD' }
        $keys += "$exp\DisallowRun"
        $i = 1
        foreach ($e in $blocked) {
            $entries += [pscustomobject]@{ Path = "$exp\DisallowRun"; Name = "$i"; Value = $e; Type = 'REG_SZ' }
            $i++
        }
    }

    return [pscustomobject]@{ Entries = $entries; Keys = $keys }
}

# --- Aplicación / reversión sobre el hive del usuario estándar ---

function Apply-ImeUserRegistryPolicies {
    param([hashtable]$Context, [string]$StandardUser, [string]$Mode)
    $set = Build-ImeUserPolicySet $Context
    if (-not $StandardUser) {
        Write-ImeLog $Context 'Sin usuario estándar indicado: se omiten las políticas por usuario.' 'AVISO'
        return
    }
    $hive = $null
    try {
        if ($Context.Simulate) { $root = "HKU\<$StandardUser>" }
        else {
            $hive = Mount-ImeUserHive $Context $StandardUser
            $root = $hive.Root
        }
        Write-ImeLog $Context ("--- $Mode políticas de usuario ($StandardUser) ---")
        foreach ($k in $set.Keys) { Remove-ImeRegKey $Context $root $k }
        foreach ($e in $set.Entries) {
            if ($Mode -eq 'Aplicar') { Set-ImeRegValue $Context $root $e.Path $e.Name $e.Value $e.Type }
            else { Remove-ImeRegValue $Context $root $e.Path $e.Name }
        }
    }
    finally {
        if ($hive) { Dismount-ImeUserHive $hive }
    }
}

# --- Directivas de seguridad local (secedit) ---

function Set-ImeSecurityPolicy {
    param([hashtable]$Context)
    $sec = $Context.Config.defaults.security
    if (-not $sec -or -not $sec.enabled) { return }

    Write-ImeLog $Context 'Aplicando directivas de seguridad local (secedit)...'
    $curInf = Join-Path $Context.BackupDir 'security-current.inf'
    if (-not $Context.Simulate) {
        $null = & secedit.exe /export /cfg $curInf /areas SECURITYPOLICY 2>&1
    }

    $lines = @(
        '[Unicode]',
        'Unicode=yes',
        '[Version]',
        'signature="$CHICAGO$"',
        'Revision=1',
        '[System Access]'
    )
    if ($sec.minimumPasswordLength) { $lines += "MinimumPasswordLength = $($sec.minimumPasswordLength)" }
    if ($sec.passwordComplexity) { $lines += 'PasswordComplexity = 1' }
    if ($sec.lockoutThreshold) { $lines += "LockoutBadCount = $($sec.lockoutThreshold)" }
    if ($sec.lockoutDuration) { $lines += "LockoutDuration = $($sec.lockoutDuration)" }
    if ($sec.lockoutDuration) { $lines += "ResetLockoutCount = $($sec.lockoutDuration)" }
    if ($sec.disableGuest) { $lines += 'EnableGuestAccount = 0' }

    $inf = Join-Path $Context.BackupDir 'security-hardening.inf'
    Set-Content -LiteralPath $inf -Value $lines -Encoding Unicode

    if ($Context.Simulate) {
        Write-ImeLog $Context "[SIMULACIÓN] Se aplicaría secedit con $inf"
        return
    }
    $db = Join-Path $Context.BackupDir 'secedit.sdb'
    $out = & secedit.exe /configure /db $db /cfg $inf /areas SECURITYPOLICY 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { Write-ImeLog $Context "secedit: $out" 'ERROR' }
    else { Write-ImeLog $Context 'Directivas de seguridad local aplicadas.' 'OK' }
}

function Invoke-ImeGpUpdate {
    param([hashtable]$Context)
    Write-ImeLog $Context 'Actualizando políticas de grupo (gpupdate /force)...'
    if ($Context.Simulate) { return }
    $null = & gpupdate.exe /force 2>&1 | Out-String
}

# --- Puntos de entrada del módulo ---

function Apply-ImeLocalPolicies {
    param([hashtable]$Context, [string]$StandardUser)
    Backup-ImeRegistryKey $Context 'HKLM' 'SOFTWARE\Policies\Microsoft' 'policies-machine'
    Apply-ImeUserRegistryPolicies $Context $StandardUser 'Aplicar'
    Set-ImeSecurityPolicy $Context
    Invoke-ImeGpUpdate $Context
}

function Revert-ImeLocalPolicies {
    param([hashtable]$Context, [string]$StandardUser)
    Apply-ImeUserRegistryPolicies $Context $StandardUser 'Revertir'
    Invoke-ImeGpUpdate $Context
}
