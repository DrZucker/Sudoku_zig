from fastapi import FastAPI
import json
import csv
import os

app = FastAPI()
DATA_DIR = "/app/data"

# --- JSON: User Management ---
@app.get("/users")
def get_users():
    with open(f"{DATA_DIR}/users.json", "r") as f:
        return json.load(f)

# --- CSV: Sudoku Pool ---
@app.get("/get-sudoku/{difficulty}")
def get_sudoku(difficulty: str):
    # Wir lesen die CSV-Datenbank
    with open(f"{DATA_DIR}/pool.csv", mode='r') as f:
        reader = csv.DictReader(f, delimiter=';')
        # Wir suchen ein Sudoku mit der passenden Schwierigkeit
        for row in reader:
            if row['difficulty'] == difficulty:
                return row
    return {"error": "Kein Sudoku gefunden"}

# --- Hilfe-Funktion (Vorbereitung) ---
@app.post("/help-session")
def create_help(board_state: list):
    # Hier speichern wir später den Zustand für die Webseite
    session_id = "123" # Platzhalter
    return {"session_url": f"http://localhost:8000/solve/{session_id}"}