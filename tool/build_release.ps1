# D-064: build de release firmada y ofuscada.
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path (Join-Path $raiz 'android\key.properties'))) {
    Write-Error 'Falta android/key.properties. Ver README.md.'
}
if (-not (Test-Path (Join-Path $raiz 'android\app\google-services.json'))) {
    Write-Error 'Falta android/app/google-services.json. Ver README.md.'
}
Push-Location $raiz
try {
    flutter build apk --release --obfuscate --split-debug-info=build/simbolos
} finally {
    Pop-Location
}
