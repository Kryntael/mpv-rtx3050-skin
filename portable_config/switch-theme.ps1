param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("glass-cinema-dark", "nord-minimal", "rtx-emerald")]
    [string]$Theme
)

$ErrorActionPreference = "Stop"
$ConfigDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$UoscConf  = Join-Path $ConfigDir "script-opts\uosc.conf"
$ThemeFile = Join-Path $ConfigDir "themes\$Theme.conf"

if (-not (Test-Path $ThemeFile)) {
    Write-Error "Theme file not found: $ThemeFile"
}

$themeLines = Get-Content $ThemeFile | Where-Object { $_ -match "^(border_radius|text_border|color|opacity)=" }
$themeMap = @{}
foreach ($line in $themeLines) {
    $parts = $line -split "=", 2
    $themeMap[$parts[0]] = $line
}

$uoscContent = Get-Content $UoscConf
$updated = $uoscContent | ForEach-Object {
    $key = ($_ -split "=", 2)[0]
    if ($themeMap.ContainsKey($key)) {
        $themeMap[$key]
    } else {
        $_
    }
}

Set-Content -Path $UoscConf -Value $updated -Encoding UTF8
Write-Host "Applied uosc theme: $Theme" -ForegroundColor Green
Write-Host "Restart mpv to see the updated skin." -ForegroundColor Gray
