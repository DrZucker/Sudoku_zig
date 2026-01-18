import sqlite3
import os
import uvicorn
import hashlib
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from fastapi.middleware.cors import CORSMiddleware

app = FastAPI()

# --- CORS KONFIGURATION ---
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Pfad zur Datenbank
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
SQLITE_PATH = os.path.join(BASE_DIR, "sudoku.db")

# --- HASHING FUNKTION ---
def hash_password(password: str):
    """Erzeugt einen SHA-256 Hash. Sicher und ohne externe Abhängigkeiten."""
    return hashlib.sha256(password.encode()).hexdigest()

# --- DATENMODELLE ---
class UserAuth(BaseModel):
    username: str
    password: str

class SudokuData(BaseModel):
    difficulty: str
    grid: str
    solution: str

class HelpRequest(BaseModel):
    user_id: int
    username: str
    current_grid: str
    solution: str

class ProgressUpdate(BaseModel):
    user_id: int
    sudoku_id: int

class WebLoginRequest(BaseModel):
    username: str
    password: str

# --- DATENBANK FUNKTIONEN ---
def get_db_connection():
    conn = sqlite3.connect(SQLITE_PATH)
    conn.row_factory = sqlite3.Row
    return conn

def init_sqlite():
    db = get_db_connection()
    cursor = db.cursor()
    # User Tabelle
    cursor.execute('''CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT UNIQUE NOT NULL,
        password TEXT NOT NULL
    )''')
    # Sudoku Pool
    cursor.execute('''CREATE TABLE IF NOT EXISTS sudokus (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        grid TEXT NOT NULL,
        solution TEXT NOT NULL,
        difficulty TEXT NOT NULL
    )''')
    # Fortschritts-Tabelle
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
    print("SQLite Datenbank bereit und initialisiert.")

# --- API ENDPUNKTE ---

@app.post("/register")
async def register(data: UserAuth):
    db = get_db_connection()
    cursor = db.cursor()
    hashed = hash_password(data.password)
    try:
        cursor.execute("INSERT INTO users (username, password) VALUES (?, ?)", (data.username, hashed))
        db.commit()
        return {"status": "success", "message": "User registriert"}
    except sqlite3.IntegrityError:
        raise HTTPException(status_code=400, detail="Name bereits vergeben")
    finally:
        db.close()

@app.post("/login")
async def login(data: UserAuth):
    db = get_db_connection()
    cursor = db.cursor()
    hashed = hash_password(data.password)
    cursor.execute("SELECT id FROM users WHERE username = ? AND password = ?", (data.username, hashed))
    user = cursor.fetchone()
    db.close()
    
    if user:
        return {"status": "success", "user_id": user["id"]}
    raise HTTPException(status_code=401, detail="Falsche Logindaten")

# ... (dein restlicher Code wie Hashing und Modelle bleibt gleich)

@app.post("/add-sudoku")
async def add_sudoku(data: SudokuData):
    db = get_db_connection()
    cursor = db.cursor()
    try:
        cursor.execute(
            "INSERT INTO sudokus (grid, solution, difficulty) VALUES (?, ?, ?)",
            (data.grid, data.solution, data.difficulty)
        )
        new_id = cursor.lastrowid # Die ID des gerade gespeicherten Sudokus
        db.commit()
        return {"status": "ok", "id": new_id} # ID zurückgeben!
    except Exception as e:
        db.rollback()
        raise HTTPException(status_code=500, detail=str(e))
    finally:
        db.close()

@app.get("/get-sudoku/{diff}")
async def get_sudoku(diff: str, user_id: int = None):
    db = get_db_connection()
    cursor = db.cursor()
    
    # Suche ein zufälliges Sudoku, das der User noch nicht gelöst hat
    query = """
        SELECT id, grid, solution, difficulty FROM sudokus 
        WHERE difficulty = ? 
        AND id NOT IN (SELECT sudoku_id FROM user_progress WHERE user_id = ?)
        ORDER BY RANDOM() LIMIT 1
    """
    cursor.execute(query, (diff, user_id))
    row = cursor.fetchone()
    db.close()

    if row:
        return dict(row)
    
    # Wenn kein Sudoku gefunden wurde, senden wir 404
    # Dein Zig-Code muss diesen 404 abfangen und dann die Generierung starten!
    raise HTTPException(status_code=404, detail="Kein Sudoku in dieser Schwierigkeit vorhanden.")

@app.post("/complete-sudoku")
async def complete_sudoku(data: ProgressUpdate):
    db = get_db_connection()
    cursor = db.cursor()
    try:
        cursor.execute("INSERT OR IGNORE INTO user_progress (user_id, sudoku_id) VALUES (?, ?)", 
                       (data.user_id, data.sudoku_id))
        db.commit()
        return {"status": "progress saved"}
    finally:
        db.close()

# --- HILFE-LOGIK (RAM) ---
active_sessions = {}

@app.post("/share-sudoku")
async def share_sudoku(data: HelpRequest):
    active_sessions[data.username] = {
        "user_id": data.user_id,
        "grid": data.current_grid,
        "solution": data.solution
    }
    return {"status": "success"}

@app.post("/get-session")
async def get_session(req: WebLoginRequest):
    db = get_db_connection()
    cursor = db.cursor()
    hashed = hash_password(req.password)
    cursor.execute("SELECT id FROM users WHERE username = ? AND password = ?", (req.username, hashed))
    user = cursor.fetchone()
    db.close()

    if user:
        if req.username in active_sessions:
            return active_sessions[req.username]
        raise HTTPException(status_code=404, detail="Keine Hilfe-Session aktiv. Drücke im Spiel auf 'Hilfe'.")
    raise HTTPException(status_code=401, detail="Login fehlgeschlagen. Passwort prüfen!")

# --- START ---
init_sqlite()

if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=8000)