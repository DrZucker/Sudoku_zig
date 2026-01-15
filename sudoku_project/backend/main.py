import sqlite3
import os
import uvicorn
import random
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from fastapi.middleware.cors import CORSMiddleware
from typing import Optional

app = FastAPI()

# --- CORS KONFIGURATION ---
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Pfad zur Datenbank im aktuellen Verzeichnis
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
SQLITE_PATH = os.path.join(BASE_DIR, "sudoku.db")

# --- DATENMODELLE ---

class UserAuth(BaseModel):
    username: str
    password: str

class SudokuData(BaseModel):
    difficulty: str
    grid: str
    solution: str

class HelpRequest(BaseModel):
    user_id: int        # Hinzugefügt
    username: str
    current_grid: str
    solution: str

# --- DATENBANK FUNKTIONEN ---

def get_db_connection():
    conn = sqlite3.connect(SQLITE_PATH)
    conn.row_factory = sqlite3.Row # Ermöglicht Zugriff via Spaltenname
    return conn

def init_sqlite():
    db = get_db_connection()
    cursor = db.cursor()
    
    # 1. User Tabelle
    cursor.execute('''CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT UNIQUE NOT NULL,
        password TEXT NOT NULL
    )''')

    # 2. Sudoku Pool (Die "Master"-Liste der Rätsel)
    cursor.execute('''CREATE TABLE IF NOT EXISTS sudokus (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        grid TEXT NOT NULL,
        solution TEXT NOT NULL,
        difficulty TEXT NOT NULL
    )''')

    # 3. Fortschritt (Wer hat was gelöst)
    cursor.execute('''CREATE TABLE IF NOT EXISTS user_progress (
        user_id INTEGER,
        sudoku_id INTEGER,
        completed_at DATETIME DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (user_id, sudoku_id),
        FOREIGN KEY (user_id) REFERENCES users (id),
        FOREIGN KEY (sudoku_id) REFERENCES sudokus (id)
    )''')
    
    db.commit()
    db.close()
    print("SQLite Datenbank initialisiert.")

# --- ENDPUNKTE ---

# 1. Registrierung
@app.post("/register")
async def register(data: UserAuth):
    db = get_db_connection()
    cursor = db.cursor()
    try:
        cursor.execute("INSERT INTO users (username, password) VALUES (?, ?)", (data.username, data.password))
        db.commit()
        return {"status": "success", "message": "User registriert"}
    except sqlite3.IntegrityError:
        raise HTTPException(status_code=400, detail="Name bereits vergeben")
    finally:
        db.close()

# 2. Login
@app.post("/login")
async def login(data: UserAuth):
    db = get_db_connection()
    cursor = db.cursor()
    cursor.execute("SELECT id FROM users WHERE username = ? AND password = ?", (data.username, data.password))
    user = cursor.fetchone()
    db.close()
    
    if user:
        return {"status": "success", "user_id": user["id"]}
    else:
        raise HTTPException(status_code=401, detail="Falsche Logindaten")

# 3. Sudoku zum Pool hinzufügen (von Zig)
@app.post("/add-sudoku")
async def add_sudoku(data: SudokuData):
    db = get_db_connection()
    cursor = db.cursor()
    cursor.execute(
        "INSERT INTO sudokus (grid, solution, difficulty) VALUES (?, ?, ?)",
        (data.grid, data.solution, data.difficulty)
    )
    new_id = cursor.lastrowid
    db.commit()
    db.close()
    return {"status": "ok", "id": new_id}

# 4. Ein Sudoku holen (Zufällig nach Schwierigkeit)
@app.get("/get-sudoku/{diff}")
async def get_sudoku(diff: str, user_id: int = None):
    db = get_db_connection()
    cursor = db.cursor()
    
    if user_id:
        # Finde ein Sudoku, das NICHT in user_progress für diesen User steht
        query = """
            SELECT * FROM sudokus 
            WHERE difficulty = ? 
            AND id NOT IN (SELECT sudoku_id FROM user_progress WHERE user_id = ?)
            ORDER BY RANDOM() LIMIT 1
        """
        cursor.execute(query, (diff, user_id))
    else:
        cursor.execute("SELECT * FROM sudokus WHERE difficulty = ? ORDER BY RANDOM() LIMIT 1", (diff,))
    
    row = cursor.fetchone()
    db.close()
    
    if row:
        return dict(row)
    raise HTTPException(status_code=404, detail="Keine neuen Rätsel verfügbar.")

# 5. Hilfe-Session (Teilen für Web)
# Wir nutzen hier weiterhin eine einfache Liste im Speicher für die aktuelle Hilfe,
# da diese Daten oft flüchtig sind.
active_sessions = {}

@app.post("/share-sudoku")
async def share_sudoku(data: HelpRequest):
    # WICHTIG: Hier keinen Datenbank-Check mehr mit Passwort machen, 
    # da wir das Passwort aus dem HelpRequest Modell entfernt haben!
    
    # Wir speichern die Session einfach direkt für den User
    active_sessions[data.username] = {
        "user_id": data.user_id,
        "grid": data.current_grid,
        "solution": data.solution
    }
    
    print(f"ERFOLG: Hilfe-Session für {data.username} (ID: {data.user_id}) im Speicher hinterlegt.")
    return {"status": "success"}

@app.get("/get-session/{username}")
async def get_session(username: str):
    if username in active_sessions:
        return active_sessions[username]
    raise HTTPException(status_code=404, detail="Keine Session")



# Neues Modell für die Abschluss-Meldung
class ProgressUpdate(BaseModel):
    user_id: int
    sudoku_id: int

@app.post("/complete-sudoku")
async def complete_sudoku(data: ProgressUpdate):
    db = get_db_connection()
    cursor = db.cursor()
    try:
        # INSERT OR IGNORE verhindert Fehler, falls man ein Level doppelt löst
        cursor.execute(
            "INSERT OR IGNORE INTO user_progress (user_id, sudoku_id) VALUES (?, ?)",
            (data.user_id, data.sudoku_id)
        )
        db.commit()
        print(f"User {data.user_id} hat Sudoku {data.sudoku_id} gelöst!")
        return {"status": "progress saved"}
    except Exception as e:
        print(f"Fehler beim Speichern des Fortschritts: {e}")
        raise HTTPException(status_code=500, detail="SQL Fehler")
    finally:
        db.close()

# --- START ---

init_sqlite()

if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=8000)