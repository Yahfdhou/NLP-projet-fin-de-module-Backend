@echo off
setlocal
cd /d "%~dp0.."

echo ============================================
echo  Install Ollama + modeles LLM
echo  Espace requis: environ 5 Go sur C:
echo ============================================
echo.

for /f "usebackq delims=" %%F in (`powershell -NoProfile -Command "[math]::Round((Get-CimInstance Win32_LogicalDisk -Filter \"DeviceID='C:'\").FreeSpace/1GB,2)"`) do set FREEGB=%%F
if defined FREEGB (
    echo Espace libre sur C: %FREEGB% Go
    echo.
    powershell -NoProfile -Command "if ([double]'%FREEGB%' -lt 5) { exit 1 }"
    if errorlevel 1 (
        echo ERREUR: Il faut au moins 5 Go libres sur C:
        echo Libere de l'espace avec cleanmgr puis relance ce script.
        pause
        exit /b 1
    )
)

where ollama >nul 2>&1
if %ERRORLEVEL%==0 goto pull

echo [1/2] Installation Ollama...
winget install --id Ollama.Ollama -e --accept-source-agreements --accept-package-agreements
if %ERRORLEVEL% neq 0 (
    echo.
    echo Echec. Installe manuellement:
    echo   https://ollama.com/download/windows
    pause
    exit /b 1
)

echo Attente demarrage Ollama...
timeout /t 20 /nobreak >nul

:pull
echo.
echo [2/2] Telechargement des modeles...
ollama pull llama3.2
ollama pull mistral
ollama pull qwen2.5

echo.
echo Termine. Verifie:
echo   http://127.0.0.1:8000/api/llm/status
ollama list
pause
