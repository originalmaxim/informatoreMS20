<#
.SYNOPSIS
    Backup del database Supabase con pg_dump (formato custom, compresso).

.DESCRIPTION
    Legge SUPABASE_DB_URL dal parametro, dall'ambiente o da .env (in quest'ordine),
    trova pg_dump nel PATH, in C:\tools\pgsql\bin o nelle installazioni standard di
    PostgreSQL, e scrive un file .dump con timestamp.

    Serve solo il client: va bene quello incluso in pgAdmin 4
    (C:\Program Files\pgAdmin 4\runtime\pg_dump.exe) oppure l'archivio portatile
    «PostgreSQL Binaries» (zip, nessuna installazione, nessun servizio). Non usa
    la chiave anon: si connette al database con la connection string del Session
    pooler (porta 5432).

.PARAMETER Output
    Percorso del file .dump. Default: scripts/supabase/backups/backup_<timestamp>.dump
    (cartella creata se manca, ignorata da git). Se la cartella del percorso
    esplicito non esiste lo script si ferma; un file già esistente non viene mai
    sovrascritto.

.PARAMETER DatabaseUrl
    Connection string Postgres. Se omessa vale SUPABASE_DB_URL dall'ambiente o da
    .env. Non viene mai stampata.

.PARAMETER PgDump
    Percorso o nome di pg_dump. Default: ricerca nel PATH e nei percorsi comuni.

.PARAMETER Schema
    Schema da esportare. Default: public.

.EXAMPLE
    .\backup_pg_dump.ps1

.EXAMPLE
    .\backup_pg_dump.ps1 -Output D:\backup\aquavis_20261211.dump

.EXAMPLE
    .\backup_pg_dump.ps1 -PgDump C:\tools\pgsql\bin\pg_dump.exe
#>
[CmdletBinding()]
param(
    [string]$Output,
    [string]$DatabaseUrl,
    [string]$PgDump,
    [string]$Schema = 'public'
)

$ErrorActionPreference = 'Stop'

function Get-DatabaseUrl {
    param([string]$Explicit)

    if ($Explicit) { return $Explicit.Trim() }
    if ($env:SUPABASE_DB_URL) { return $env:SUPABASE_DB_URL.Trim() }

    $envFile = Join-Path $PSScriptRoot '.env'
    if (-not (Test-Path -LiteralPath $envFile)) {
        throw "Nessuna SUPABASE_DB_URL: manca $envFile (copia .env.example in .env)."
    }

    $line = Get-Content -LiteralPath $envFile |
        Where-Object { $_ -match '^\s*SUPABASE_DB_URL\s*=' } |
        Select-Object -First 1
    if (-not $line) {
        throw "SUPABASE_DB_URL non trovata in $envFile."
    }

    $value = ($line -replace '^\s*SUPABASE_DB_URL\s*=\s*', '').Trim()
    if ($value -match '^"(?<v>.*)"$' -or $value -match "^'(?<v>.*)'$") {
        $value = $Matches['v']
    }
    # Commento inline solo se preceduto da spazio, come fa python-dotenv.
    $value = ($value -split '\s+#', 2)[0].Trim()
    if (-not $value) {
        throw "SUPABASE_DB_URL vuota in $envFile."
    }
    return $value
}

function Resolve-PgDumpPath {
    param([string]$Explicit)

    if ($Explicit) {
        if (Test-Path -LiteralPath $Explicit) {
            return (Resolve-Path -LiteralPath $Explicit).Path
        }
        $comando = Get-Command $Explicit -ErrorAction SilentlyContinue
        if ($comando) { return $comando.Source }
        throw "pg_dump non trovato in '$Explicit'."
    }

    $comando = Get-Command pg_dump -ErrorAction SilentlyContinue
    if ($comando) { return $comando.Source }

    $candidati = @()
    if ($env:PG_BIN) {
        $candidati += (Join-Path $env:PG_BIN 'pg_dump.exe')
    }
    # pgAdmin 4 include i binari client: è il caso più comune su Windows.
    if ($env:ProgramFiles) {
        $candidati += (Join-Path $env:ProgramFiles 'pgAdmin 4\runtime\pg_dump.exe')
    }
    # Archivio portatile scompattato nella posizione suggerita dal README.
    $candidati += 'C:\tools\pgsql\bin\pg_dump.exe'
    # Installazioni standard di PostgreSQL (versione più recente per prima).
    $radice = Join-Path $env:ProgramFiles 'PostgreSQL'
    if (Test-Path -LiteralPath $radice) {
        $candidati += Get-ChildItem -LiteralPath $radice -Directory -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending |
            ForEach-Object { Join-Path $_.FullName 'bin\pg_dump.exe' }
    }
    foreach ($percorso in $candidati) {
        if (Test-Path -LiteralPath $percorso) {
            return (Resolve-Path -LiteralPath $percorso).Path
        }
    }

    throw @"
pg_dump non trovato.

Scarica l'archivio portatile «PostgreSQL Binaries» (Windows x86-64):
  https://www.enterprisedb.com/download-postgresql-binaries

Scompattalo (es. C:\tools\pgsql) e rilancia con:
  .\backup_pg_dump.ps1 -PgDump C:\tools\pgsql\bin\pg_dump.exe

Oppure aggiungi la cartella bin al PATH. Non serve installare il server.
"@
}

function Get-HostSenzaPassword {
    param([string]$Url)
    try {
        $uri = [Uri]$Url
        if ($uri.Host) {
            $porta = if ($uri.Port -gt 0) { $uri.Port } else { 5432 }
            return "$($uri.Host):$porta"
        }
    } catch {
        # La stringa non è un URI valido: non stamparla comunque (password).
    }
    return '(host non leggibile)'
}

$dbUrl = Get-DatabaseUrl -Explicit $DatabaseUrl
$pgDumpPath = Resolve-PgDumpPath -Explicit $PgDump

if (-not $Output) {
    # Stessa cartella dei backup di backup_db.py, già ignorata da git.
    $backupDir = Join-Path $PSScriptRoot 'backups'
    if (-not (Test-Path -LiteralPath $backupDir)) {
        New-Item -ItemType Directory -Path $backupDir | Out-Null
    }
    $Output = Join-Path $backupDir "backup_$(Get-Date -Format 'yyyyMMdd_HHmmss').dump"
} elseif (-not [IO.Path]::GetExtension($Output)) {
    $Output = "$Output.dump"
}

$outputPath = [IO.Path]::GetFullPath($Output)
$outputDir = Split-Path -Parent $outputPath
if ($outputDir -and -not (Test-Path -LiteralPath $outputDir)) {
    throw "La cartella di destinazione non esiste: $outputDir"
}
if (Test-Path -LiteralPath $outputPath) {
    throw "Il file esiste già: $outputPath. Il backup non sovrascrive file esistenti."
}

$versione = (& $pgDumpPath --version) -join ' '
Write-Host "pg_dump : $versione"
Write-Host "Database: $(Get-HostSenzaPassword $dbUrl) · schema $Schema"
Write-Host "File    : $outputPath"
Write-Host ''

$argomenti = @(
    $dbUrl
    "--schema=$Schema"
    '--no-owner'
    '--no-privileges'
    '-Fc'
    "--file=$outputPath"
)

& $pgDumpPath @argomenti
$codice = $LASTEXITCODE

if ($codice -ne 0) {
    $nota = if (Test-Path -LiteralPath $outputPath) {
        "Il file $outputPath potrebbe essere incompleto: non usarlo per un ripristino."
    } else {
        'Nessun file creato.'
    }
    Write-Error "pg_dump è terminato con codice $codice. $nota"
    exit $codice
}

$file = Get-Item -LiteralPath $outputPath
$megabyte = [math]::Round($file.Length / 1MB, 2)
Write-Host ''
Write-Host "Backup creato: $($file.FullName) ($megabyte MB)"

# pg_restore sta accanto a pg_dump (pgAdmin o binari portatili): stamparlo per
# intero evita di doverlo cercare o aggiungere al PATH.
$pgRestorePath = Join-Path (Split-Path -Parent $pgDumpPath) 'pg_restore.exe'
$pgRestore = if (Test-Path -LiteralPath $pgRestorePath) {
    $pgRestorePath
} else {
    'pg_restore'
}

Write-Host ''
Write-Host 'Ripristino (sostituisce gli oggetti dello schema public):'
$rigaRipristino = '  "{0}" --clean --if-exists --no-owner --no-privileges -d $env:SUPABASE_DB_URL "{1}"' -f $pgRestore, $file.Name
Write-Host $rigaRipristino
