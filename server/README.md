# AI server (Mohamad)

FastAPI server following `docs/api-contract.md`.
Current version: FAKE answers (step 2). Real AI comes in step 4.

## Run it
    cd server
    .venv\Scripts\Activate.ps1
    uvicorn main:app --reload --host 0.0.0.0 --port 8000

Test page: http://localhost:8000/docs

## First time only
    python -m venv .venv
    .venv\Scripts\Activate.ps1
    pip install -r requirements.txt