# Módulo: DeviceAndDriverLock.ps1
# Bloqueo de almacenamiento removible/USB, restricción de instalación de
# dispositivos y controladores (drivers) a nivel de equipo (HKLM), con
# excepciones para HID e impresoras. Depende de: AuditAndBackup.ps1, LocalPolicies.ps1.

function Set-ImeUsbStorageLock {
    param([hashtable]$Context)
    $rm = 'SOFTWARE\Policies\Microsoft\Windows\RemovableStorageDevices'
    # Bloqueo a nivel de equipo (afecta a todos los usuarios, incluido el admin;
    # se documenta en el runbook cómo revertirlo cuando soporte necesite USB).
    Set-ImeRegValue $Context 'HKLM' $rm 'Deny_All' 1
    Set-ImeRegValue $Context 'HKLM' $rm 'Deny_Read' 1
    Set-ImeRegValue $Context 'HKLM' $rm 'Deny_Write' 1

    if ($Context.Config.defaults.disableUsbStorDriver) {
        Set-ImeRegValue $Context 'HKLM' 'SYSTEM\CurrentControlSet\Services\USBSTOR' 'Start' 4 'REG_DWORD'
    }
}

function Set-ImeDriverInstallLock {
    param([hashtable]$Context)
    $di = 'SOFTWARE\Policies\Microsoft\Windows\DeviceInstall\Restrictions'
    Set-ImeRegValue $Context 'HKLM' $di 'DenyUnspecified' 1
    Set-ImeRegValue $Context 'HKLM' $di 'PreventDeviceMetadataFromNetwork' 1
    Set-ImeRegValue $Context 'HKLM' $di 'ApplyLayeredOrderEvaluation' 1

    # Excepciones: conservar teclados/ratones (HID) e impresoras.
    $hid = '{745a17a0-74d3-11d0-b6fe-00a0c90f57da}'
    $prn = '{4d36e979-e325-11ce-bfc1-08002be10318}'
    Set-ImeRegValue $Context 'HKLM' "$di\AllowDeviceClasses" '1' $hid 'REG_SZ'
    Set-ImeRegValue $Context 'HKLM' "$di\AllowDeviceClasses" '2' $prn 'REG_SZ'
}

function Apply-ImeDeviceAndDriverLock {
    param([hashtable]$Context)
    $p = $Context.Profile.policies
    Write-ImeLog $Context '--- Dispositivos, USB y controladores ---'
    if ($p.blockUsbStorage) { Set-ImeUsbStorageLock $Context }
    if ($p.blockDriverInstall) { Set-ImeDriverInstallLock $Context }
    if (-not $p.blockUsbStorage -and -not $p.blockDriverInstall) {
        Write-ImeLog $Context 'Sin restricciones de dispositivos en este perfil.'
    }
}

function Revert-ImeDeviceAndDriverLock {
    param([hashtable]$Context)
    Write-ImeLog $Context '--- Revertir dispositivos, USB y controladores ---'
    $rm = 'SOFTWARE\Policies\Microsoft\Windows\RemovableStorageDevices'
    Remove-ImeRegValue $Context 'HKLM' $rm 'Deny_All'
    Remove-ImeRegValue $Context 'HKLM' $rm 'Deny_Read'
    Remove-ImeRegValue $Context 'HKLM' $rm 'Deny_Write'

    $di = 'SOFTWARE\Policies\Microsoft\Windows\DeviceInstall\Restrictions'
    Remove-ImeRegValue $Context 'HKLM' $di 'DenyUnspecified'
    Remove-ImeRegValue $Context 'HKLM' $di 'PreventDeviceMetadataFromNetwork'
    Remove-ImeRegValue $Context 'HKLM' $di 'ApplyLayeredOrderEvaluation'
    Remove-ImeRegKey $Context 'HKLM' "$di\AllowDeviceClasses"

    # Restaurar el controlador USBSTOR a arranque manual (3) si se deshabilitó.
    $start = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\USBSTOR' -Name Start -ErrorAction SilentlyContinue).Start
    if ($start -eq 4) {
        Set-ImeRegValue $Context 'HKLM' 'SYSTEM\CurrentControlSet\Services\USBSTOR' 'Start' 3 'REG_DWORD'
    }
}
