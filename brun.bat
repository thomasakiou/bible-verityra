@echo off
cd /d "%~dp0backend"
echo Starting Verityra Bible FastAPI backend on http://0.0.0.0:8001 ...
python -m uvicorn app.main:app --host 0.0.0.0 --port 8001 --reload
