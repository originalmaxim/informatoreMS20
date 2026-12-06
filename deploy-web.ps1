# Compila l'app per il web e la pubblica su Firebase Hosting.
#
#   .\deploy-web.ps1                     # build release + deploy
#   .\deploy-web.ps1 -Message "..."      # con un messaggio di release
#   .\deploy-web.ps1 -SkipBuild          # pubblica il build/web esistente, senza ricompilare
#
# Non chiede conferma: dopo la build pubblica e basta. Prima di pubblicare
# stampa l'indirizzo su cui sta andando (utile per accorgersi subito se il
# progetto letto da .firebaserc non e' quello che ci si aspettava). -Yes resta
# accettato solo per compatibilita': non fa piu' niente.
#
# La chiave pubblica Supabase non e' nel repo: senza --dart-define-from-file il
# sito si compila ma non si connette al backend. Per questo il flag e' sempre
# passato e lo script si ferma se env.json manca.
#
# La chiave finisce DENTRO main.dart.js, quindi viene pubblicata col sito: e'
# pubblica per design (la sicurezza sta nelle policy RLS della tabella), ma
# vale la pena ricordarlo.
#
# Il progetto di destinazione e' letto da .firebaserc e passato esplicitamente a
# `firebase deploy`: la CLI tiene il progetto attivo anche in una config globale
# (~/.config/configstore/firebase-tools.json) che ha la precedenza su
# .firebaserc, quindi senza --project si rischia di pubblicare altrove.
param(
    [string]$Message = "",
    [switch]$SkipBuild,
    [switch]$Yes  # accettato per retrocompatibilita', non piu' usato
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$envFile = Join-Path $root "env.json"

if (-not (Test-Path $envFile)) {
    Write-Host "Manca $envFile" -ForegroundColor Red
    Write-Host "Copia env.example.json in env.json e incolla la chiave pubblica Supabase." -ForegroundColor Yellow
    exit 1
}

foreach ($cmd in @("flutter", "firebase")) {
    if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) {
        Write-Host "Comando '$cmd' non trovato nel PATH." -ForegroundColor Red
        exit 1
    }
}

# Progetto di destinazione: quello di default in .firebaserc.
$progetto = $null
$firebaserc = Join-Path $root ".firebaserc"
if (Test-Path $firebaserc) {
    try {
        $progetto = (Get-Content $firebaserc -Raw | ConvertFrom-Json).projects.default
    } catch {
        Write-Host "Impossibile leggere $firebaserc : $_" -ForegroundColor Red
        exit 1
    }
}
if ([string]::IsNullOrWhiteSpace($progetto)) {
    Write-Host "Nessun progetto di default in .firebaserc." -ForegroundColor Red
    Write-Host "Aggiungilo, oppure esegui 'firebase use <projectId>'." -ForegroundColor Yellow
    exit 1
}
$sito = "https://$progetto.web.app"

Push-Location $root
try {
    if ($SkipBuild) {
        Write-Host "Build saltata (-SkipBuild): pubblico build\web cosi' com'e'." -ForegroundColor Yellow
    } else {
        Write-Host "Compilo per il web (release)..." -ForegroundColor Cyan
        # Build standard: nessuna opzione PWA. Il service worker generato da
        # Flutter e' uno stub deprecato che si autodisinstalla, e va lasciato
        # com'e': non serve a rendere il sito installabile (vedi la nota in
        # CLAUDE.md), e sostituirlo con un worker proprio e' stato provato e
        # poi annullato, perche' partiva da una diagnosi sbagliata.
        & flutter build web --release --dart-define-from-file=env.json
        if ($LASTEXITCODE -ne 0) {
            Write-Host "Compilazione fallita (codice $LASTEXITCODE)." -ForegroundColor Red
            exit $LASTEXITCODE
        }
    }

    if (-not (Test-Path (Join-Path $root "build\web\index.html"))) {
        Write-Host "build\web\index.html non trovato: niente da pubblicare." -ForegroundColor Red
        exit 1
    }

    Write-Host ""
    Write-Host "Pubblicazione in corso su $sito ..." -ForegroundColor Cyan
    Write-Host "Progetto Firebase: $progetto" -ForegroundColor Cyan
    $deployArgs = @("deploy", "--only", "hosting", "--project", $progetto)
    if (-not [string]::IsNullOrWhiteSpace($Message)) {
        $deployArgs += @("-m", $Message)
    }
    & firebase @deployArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Deploy fallito (codice $LASTEXITCODE)." -ForegroundColor Red
        Write-Host "Se e' un problema di autenticazione: firebase login" -ForegroundColor Yellow
        exit $LASTEXITCODE
    }
} finally {
    Pop-Location
}

Write-Host ""
Write-Host "Deploy completato." -ForegroundColor Green
Write-Host "Sito: $sito" -ForegroundColor Green

# version.json e' marcato no-cache in firebase.json, quindi questa lettura
# arriva dalla rete e conferma che la build nuova e' davvero online.
try {
    $version = (Invoke-WebRequest -Uri "$sito/version.json" -UseBasicParsing -TimeoutSec 15).Content
    Write-Host "version.json online: $version" -ForegroundColor Green
} catch {
    Write-Host "Non sono riuscito a leggere $sito/version.json (il deploy e' comunque andato)." -ForegroundColor Gray
}
