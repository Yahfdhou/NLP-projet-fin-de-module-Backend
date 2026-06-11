@echo off
setlocal
cd /d "%~dp0.."

echo ============================================
echo  Snort RAG - Docker
echo ============================================
echo.
echo [1] API seule (mock LLM)
echo [2] API + Ollama (LLM reel)
echo [3] API + Gradio + Ollama
echo.
set /p CHOICE="Choix (1/2/3) [1]: "
if "%CHOICE%"=="" set CHOICE=1

if "%CHOICE%"=="1" (
    docker compose up --build api
    goto end
)
if "%CHOICE%"=="2" (
    set OLLAMA_HOST=http://ollama:11434
    docker compose --profile llm up --build
    goto end
)
if "%CHOICE%"=="3" (
    set OLLAMA_HOST=http://ollama:11434
    docker compose --profile llm --profile ui up --build
    goto end
)

echo Choix invalide.
exit /b 1

:end
endlocal
