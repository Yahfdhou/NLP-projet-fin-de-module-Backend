@echo off
setlocal
cd /d "%~dp0.."

echo Stopping old servers on port 8000...
for /f "tokens=5" %%a in ('netstat -ano ^| findstr ":8000" ^| findstr "LISTENING"') do (
    taskkill /F /PID %%a >nul 2>&1
)

timeout /t 1 /nobreak >nul

set PYTHONPATH=src
set VENV_PY=%CD%\.venv\Scripts\python.exe

if not exist "%VENV_PY%" (
    echo ERROR: Virtual env not found. Run: python -m venv .venv
    exit /b 1
)

echo Starting API server at http://127.0.0.1:8000
"%VENV_PY%" -m uvicorn snort_rag.api.main:app --reload --host 127.0.0.1 --port 8000
