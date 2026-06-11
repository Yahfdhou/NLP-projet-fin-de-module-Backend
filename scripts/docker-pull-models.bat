@echo off
setlocal
cd /d "%~dp0.."

echo Telechargement des modeles Ollama dans le conteneur...
docker compose --profile llm exec ollama ollama pull llama3.2
docker compose --profile llm exec ollama ollama pull mistral
docker compose --profile llm exec ollama ollama pull qwen2.5
docker compose --profile llm exec ollama ollama list
echo.
echo Verifiez: http://127.0.0.1:8000/api/llm/status
pause
