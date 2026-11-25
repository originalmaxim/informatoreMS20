# Avvia l'app con la configurazione Supabase di env.json.
#
#   .\run.ps1                  # dispositivo predefinito
#   .\run.ps1 -d windows       # desktop Windows
#   .\run.ps1 -d chrome        # web
#   .\run.ps1 -d <device-id>   # altro (flutter devices per l'elenco)
#
# Costruire l'apk con la stessa configurazione:
#   flutter build apk --dart-define-from-file=env.json
param(
    [string]$d = ""
)

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$envFile = Join-Path $root "env.json"

if (-not (Test-Path $envFile)) {
    Write-Host "Manca $envFile" -ForegroundColor Red
    Write-Host "Copia env.example.json in env.json e incolla la chiave pubblica Supabase." -ForegroundColor Yellow
    exit 1
}

$flutterArgs = @("run", "--dart-define-from-file=env.json")
if ($d -ne "") { $flutterArgs += @("-d", $d) }

Push-Location $root
try {
    & flutter @flutterArgs
} finally {
    Pop-Location
}