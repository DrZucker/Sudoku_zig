import csv
import os
import random
import uvicorn
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from fastapi.middleware.cors import CORSMiddleware

app = FastAPI()

# --- CORS KONFIGURATION ---
# Erlaubt der Vue.js Webseite (z.B. auf Port 8080) auf dieses Backend zuzugreifen
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],      # Erlaubt Anfragen von allen Quellen (auch localhost:8080)
    allow_credentials=True,
    allow_methods=["*"],      # Erlaubt GET, POST, etc.
    allow_headers=["*"],      # Erlaubt alle Header
)

# --- DATENMODELLE ---

# Modell für den Sudoku-Pool (Zig -> Backend)
class SudokuData(BaseModel):
    difficulty: str
    grid: str
    solution: str

# Modell für die Hilfe-Anfrage (Zig -> Backend -> Web)
class HelpRequest(BaseModel):
    username: str
    password: str
    current_grid: str  # Dein aktueller Spielstand mit deinen Änderungen
    solution: str      # Die komplette Lösung für den Algorithmus

# --- DATENBANK & SPEICHER ---

FILE_PATH = "/app/data/pool.csv"
# Einfache Benutzerdatenbank
users = {"admin": "123", "user1": "passwort"}
# Speicher für aktive Hilfe-Sitzungen (wird nicht in CSV gespeichert)
active_sessions = {}

def init_csv():
    """Erstellt die Datei mit Header, falls sie nicht existiert oder leer ist."""
    if not os.path.exists(FILE_PATH) or os.path.getsize(FILE_PATH) == 0:
        os.makedirs(os.path.dirname(FILE_PATH), exist_ok=True)
        with open(FILE_PATH, "w", newline="", encoding="utf-8") as f:
            writer = csv.writer(f, delimiter=";", lineterminator="")
            writer.writerow(["id", "difficulty", "grid", "solution"])

# --- ENDPUNKTE FÜR ZIG (POOL & GENERIERUNG) ---

@app.post("/add-sudoku")
async def add_to_csv(data: SudokuData):
    init_csv()
    with open(FILE_PATH, "r", encoding="utf-8") as f:
        lines = [l for l in f.readlines() if l.strip()]
        next_id = len(lines)

    with open(FILE_PATH, "a", newline="", encoding="utf-8") as f:
        f.write("\n")
        writer = csv.writer(f, delimiter=";", lineterminator="")
        writer.writerow([next_id, data.difficulty, data.grid, data.solution])
    return {"status": "ok", "id": next_id}

@app.get("/get-sudoku/{diff}")
async def get_sudoku(diff: str):
    init_csv()
    matches = []
    with open(FILE_PATH, mode='r', encoding="utf-8") as f:
        reader = csv.DictReader(f, delimiter=';')
        for row in reader:
            if not row or 'difficulty' not in row or not row['difficulty']:
                continue
            if row['difficulty'] == diff:
                matches.append(row)
    
    if matches:
        return random.choice(matches)
    raise HTTPException(status_code=404, detail=f"Kein Sudoku für '{diff}' im Pool.")

# --- ENDPUNKTE FÜR DIE HILFE-FUNKTION (ZIG & WEB) ---

@app.post("/share-sudoku")
async def share_sudoku(data: HelpRequest):
    """
    Wird von Zig aufgerufen, wenn der 'Hilfe'-Button gedrückt wird.
    Prüft User/Passwort und speichert den aktuellen Stand.
    """
    if data.username in users and users[data.username] == data.password:
        active_sessions[data.username] = {
            "grid": data.current_grid,
            "solution": data.solution
        }
        print(f"Hilfe-Session für {data.username} erstellt.")
        return {"status": "success", "message": "Daten übertragen"}
    
    raise HTTPException(status_code=401, detail="Authentifizierung fehlgeschlagen")

@app.get("/get-session/{username}")
async def get_session(username: str):
    """
    Wird von der Vue.js Webseite aufgerufen, um den Spielstand zu laden.
    """
    if username in active_sessions:
        return active_sessions[username]
    
    raise HTTPException(status_code=404, detail="Keine aktive Hilfe-Session gefunden.")

# --- SERVER START ---

if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=8000)