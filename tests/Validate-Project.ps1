<#
.SYNOPSIS
    Valida la sintaxis de los scripts PowerShell (AST), la codificación de los
    .ps1 gestionados y la estructura de los archivos JSON del repositorio.
    No requiere privilegios ni modifica nada.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\tests\Validate-Project.ps1
#>
[CmdletBinding()]
param(
    [string]$Root
)

if (-not $Root) { $Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }
else { $Root = (Resolve-Path $Root).Path }

$errors = 0
$total = 0

Write-Host "Validando proyecto en $Root" -ForegroundColor Cyan
Write-Host ''

# --- Scripts PowerShell: sintaxis (AST) ---
$psFiles = Get-ChildItem -Path $Root -Recurse -Filter *.ps1 -File |
    Where-Object { $_.FullName -notmatch '\\legacy\\' }

foreach ($f in $psFiles) {
    $total++
    $tokens = $null
    $parseErrors = $null
    [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$parseErrors) | Out-Null
    if ($parseErrors -and $parseErrors.Count -gt 0) {
        Write-Host "ERROR  $($f.FullName)" -ForegroundColor Red
        foreach ($e in $parseErrors) {
            Write-Host ("       {0} (línea {1}, columna {2})" -f $e.Message, $e.Extent.StartLineNumber, $e.Extent.StartColumnNumber) -ForegroundColor Red
        }
        $errors++
    }
    else {
        Write-Host "OK     $($f.FullName)" -ForegroundColor Green
    }
}

# --- Codificación: los .ps1 gestionados (src/ y tests/) deben ser ASCII o UTF-8 con BOM ---
foreach ($f in $psFiles) {
    $rel = $f.FullName.Substring($Root.Length).TrimStart('\')
    if ($rel -notlike 'src\*' -and $rel -notlike 'tests\*') { continue }
    $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $hasNonAscii = $false
    foreach ($b in $bytes) { if ($b -gt 0x7F) { $hasNonAscii = $true; break } }
    if ($hasNonAscii -and -not $hasBom) {
        Write-Host "ERROR  $($f.FullName): caracteres no ASCII sin BOM UTF-8 (riesgo de lectura incorrecta en PowerShell 5.1)." -ForegroundColor Red
        $errors++
    }
}

# --- Archivos JSON: estructura ---
$jsonFiles = Get-ChildItem -Path $Root -Recurse -Include *.json -File |
    Where-Object { $_.FullName -notmatch '\\node_modules\\' }

foreach ($f in $jsonFiles) {
    $total++
    try {
        Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json | Out-Null
        Write-Host "OK     $($f.FullName)" -ForegroundColor Green
    }
    catch {
        Write-Host "ERROR  $($f.FullName): $($_.Exception.Message)" -ForegroundColor Red
        $errors++
    }
}

Write-Host ''
if ($errors -gt 0) {
    Write-Host "Resultado: $errors archivo(s) con problemas (de $total)." -ForegroundColor Red
    exit 1
}
Write-Host "Resultado: validación completada sin errores ($total archivos)." -ForegroundColor Green
exit 0
