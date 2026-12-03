# Compila l'APK Android con la configurazione Supabase di env.json.
#
#   .\build-apk.ps1              # APK release universale (tutte le architetture)
#   .\build-apk.ps1 -Split       # un APK per architettura, molto più leggeri
#   .\build-apk.ps1 -Debug       # build di debug, per una prova rapida
#   .\build-apk.ps1 -Bundle      # .aab per il Play Store (ignora -Split)
#
# La chiave pubblica Supabase non è nel repo: senza --dart-define-from-file
# l'APK si compila ma non si connette al backend. Per questo il flag è
# obbligatorio e lo script si ferma se env.json manca.
#
# Nota: la firma release usa ancora le chiavi di debug
# (android/app/build.gradle.kts), quindi l'APK si installa sui dispositivi
# ma non è pubblicabile sul Play Store.
param(
    [switch]$Split,
    [switch]$Debug,
    [switch]$Bundle
)

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$envFile = Join-Path $root "env.json"

if (-not (Test-Path $envFile)) {
    Write-Host "Manca $envFile" -ForegroundColor Red
    Write-Host "Copia env.example.json in env.json e incolla la chiave pubblica Supabase." -ForegroundColor Yellow
    exit 1
}

$flutterArgs = @("build")
if ($Bundle) {
    $flutterArgs += "appbundle"
} else {
    $flutterArgs += "apk"
    # --split-per-abi non esiste per appbundle: vale solo per l'APK.
    if ($Split) { $flutterArgs += "--split-per-abi" }
}
if ($Debug) { $flutterArgs += "--debug" }
$flutterArgs += "--dart-define-from-file=env.json"

Push-Location $root
try {
    & flutter @flutterArgs
    $esito = $LASTEXITCODE
} finally {
    Pop-Location
}

if ($esito -ne 0) {
    Write-Host "Compilazione fallita (codice $esito)." -ForegroundColor Red
    exit $esito
}

$output = if ($Bundle) {
    "build\app\outputs\bundle\release\app-release.aab"
} elseif ($Split) {
    "build\app\outputs\flutter-apk\   (un .apk per architettura: per un telefono moderno serve arm64-v8a)"
} elseif ($Debug) {
    "build\app\outputs\flutter-apk\app-debug.apk"
} else {
    "build\app\outputs\flutter-apk\app-release.apk"
}

Write-Host "Compilazione completata." -ForegroundColor Green
Write-Host "Output: $output" -ForegroundColor Green
Write-Host "Per installarlo: adb install <percorso apk>   (oppure: flutter install)" -ForegroundColor Gray
