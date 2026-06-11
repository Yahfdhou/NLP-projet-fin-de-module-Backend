# Start a single API server on port 8000 (kills duplicates first).
$ErrorActionPreference = "SilentlyContinue"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Port = 8000

Write-Host "Stopping old servers on port $Port..."
Get-NetTCPConnection -LocalPort $Port -State Listen | ForEach-Object {
    Stop-Process -Id $_.OwningProcess -Force
}

Start-Sleep -Seconds 1

$stillListening = Get-NetTCPConnection -LocalPort $Port -State Listen
if ($stillListening) {
    Write-Host "WARNING: port $Port still in use. Close other terminals and retry." -ForegroundColor Yellow
    exit 1
}

Set-Location $ProjectRoot
$env:PYTHONPATH = "src"
Write-Host "Starting API server at http://127.0.0.1:$Port"
& "$ProjectRoot\.venv\Scripts\python.exe" -m uvicorn snort_rag.api.main:app --reload --host 127.0.0.1 --port $Port
