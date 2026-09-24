param(
    [ValidateSet("memory", "postgres")]
    [string]$Storage = "memory",
    [string]$DatabaseUrl = "postgres://postgres:postgres@localhost:5432/aam?sslmode=disable",
    [string]$Port = "8000"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$BackendDir = Join-Path $Root "backend"
$FrontendDir = Join-Path $Root "frontend"

Write-Host "=== AAM (Automatic Attendance Manager) - Modo Dev ($Storage) ===" -ForegroundColor Cyan

$env:AAM_STORAGE = $Storage
$env:AAM_DATABASE_URL = $DatabaseUrl
$env:AAM_PORT = $Port
$env:AAM_AUTO_MIGRATE = "true"
$env:AAM_SEED_DEMO = "true"

Write-Host "[1/2] Iniciando backend Go en http://localhost:$Port ..." -ForegroundColor Green
$backendProc = Start-Process -FilePath "go" -ArgumentList "run", "./cmd/aam-server" -WorkingDirectory $BackendDir -PassThru -NoNewWindow

try {
    Start-Sleep -Seconds 2
    Write-Host "[2/2] Lanzando Flutter Web en Chrome conectado a http://localhost:$Port ..." -ForegroundColor Green
    Push-Location $FrontendDir
    flutter run -d chrome --dart-define="AAM_API_URL=http://localhost:$Port"
} finally {
    Pop-Location -ErrorAction SilentlyContinue
    if ($backendProc -and -not $backendProc.HasExited) {
        Write-Host "Deteniendo backend..." -ForegroundColor Yellow
        Stop-Process -Id $backendProc.Id -Force
    }
}
