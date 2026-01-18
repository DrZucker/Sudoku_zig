import sqlite3
import os
import uvicorn
import hashlib
import secrets
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from fastapi.middleware.cors import CORSMiddleware
from typing import Optional

app = FastAPI()

# --- GLOBALER TOKEN-SPEICHER (RAM) ---
# In einer finalen Version sollten diese in der DB stehen,
# damit Logins einen Server-Neustart überleben.
active_tokens = {} 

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
    return hashlib.sha256(password.encode()).hexdigest()

# --- DATENMODELLE ---
class UserAuth(BaseModel):
    username: str
    password: str

class TokenRequest(BaseModel):
    token: str

class SudokuData(BaseModel):
    difficulty: str
    grid: str
    solution: str

class HelpRequest(BaseModel):
    user_id: int
    username: str
    grid: str
    solution: str

class ProgressUpdate(BaseModel):
    user_id: int
    sudoku_id: int

class SaveStateRequest(BaseModel):
    user_id: int
    sudoku_id: int
    current_state: str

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
    cursor.execute('''CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT UNIQUE NOT NULL,
        password TEXT NOT NULL,
        last_sudoku_id INTEGER DEFAULT NULL,
        current_state TEXT DEFAULT NULL
    )''')
    cursor.execute('''CREATE TABLE IF NOT EXISTS sudokus (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        grid TEXT NOT NULL,
        solution TEXT NOT NULL,
        difficulty TEXT NOT NULL
    )''')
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
    
    cursor.execute("SELECT id, username, last_sudoku_id, current_state FROM users WHERE username = ? AND password = ?", 
                   (data.username, hashed))
    user = cursor.fetchone()
    db.close()

    if user:
        token = secrets.token_hex(16)
        # Wir speichern ID und Name im Token-Speicher
        active_tokens[token] = {
            "id": user["id"],
            "username": user["username"]
        }
        return {
            "status": "success",
            "user_id": user["id"],
            "token": token,
            "username": user["username"],
            "last_sudoku_id": user["last_sudoku_id"],
            "current_state": user["current_state"]
        }
    
    raise HTTPException(status_code=401, detail="Falsche Logindaten")

@app.post("/token-login")
async def token_login(data: TokenRequest):
    if data.token in active_tokens:
        session = active_tokens[data.token]
        user_id = session["id"]
        
        # Aktuelle Daten aus der DB holen (falls sich der Progress geändert hat)
        db = get_db_connection()
        cursor = db.cursor()
        cursor.execute("SELECT username, last_sudoku_id, current_state FROM users WHERE id = ?", (user_id,))
        user = cursor.fetchone()
        db.close()
        
        if user:
            return {
                "status": "success",
                "user_id": user_id,
                "username": user["username"],
                "last_sudoku_id": user["last_sudoku_id"],
                "current_state": user["current_state"]
            }
            
    raise HTTPException(status_code=401, detail="Token ungültig oder abgelaufen")

@app.post("/add-sudoku")
async def add_sudoku(data: SudokuData):
    db = get_db_connection()
    cursor = db.cursor()
    try:
        cursor.execute(
            "INSERT INTO sudokus (grid, solution, difficulty) VALUES (?, ?, ?)",
            (data.grid, data.solution, data.difficulty)
        )
        new_id = cursor.lastrowid
        db.commit()
        return {"status": "ok", "id": new_id}
    except Exception as e:
        db.rollback()
        raise HTTPException(status_code=500, detail=str(e))
    finally:
        db.close()

@app.get("/get-sudoku/{diff}")
async def get_sudoku(diff: str, user_id: int = None):
    db = get_db_connection()
    cursor = db.cursor()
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
    raise HTTPException(status_code=404, detail="Kein Sudoku gefunden.")

@app.post("/save-state")
async def save_state(data: SaveStateRequest):
    db = get_db_connection()
    cursor = db.cursor()
    try:
        cursor.execute(
            "UPDATE users SET current_state = ?, last_sudoku_id = ? WHERE id = ?",
            (data.current_state, data.sudoku_id, data.user_id)
        )
        db.commit()
        return {"status": "saved"}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))
    finally:
        db.close()

@app.get("/get-sudoku-by-id/{sid}")
async def get_sudoku_by_id(sid: int):
    db = get_db_connection()
    cursor = db.cursor()
    cursor.execute("SELECT id, grid, solution, difficulty FROM sudokus WHERE id = ?", (sid,))
    row = cursor.fetchone()
    db.close()
    if row:
        return dict(row)
    raise HTTPException(status_code=404, detail="Sudoku nicht gefunden")

@app.post("/complete-sudoku")
async def complete_sudoku(data: ProgressUpdate):
    db = get_db_connection()
    cursor = db.cursor()
    try:
        cursor.execute("INSERT OR IGNORE INTO user_progress (user_id, sudoku_id) VALUES (?, ?)", 
                       (data.user_id, data.sudoku_id))
        cursor.execute("UPDATE users SET current_state = NULL, last_sudoku_id = NULL WHERE id = ?", (data.user_id,))
        db.commit()
        return {"status": "completed"}
    finally:
        db.close()

# --- HILFE-LOGIK (RAM) ---
active_help_sessions = {}

@app.post("/share-help") 
async def share_help(data: HelpRequest):
    active_help_sessions[data.username] = {
        "user_id": data.user_id,
        "grid": data.grid,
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
        if req.username in active_help_sessions:
            return active_help_sessions[req.username]
        raise HTTPException(status_code=404, detail="Keine Hilfe-Session aktiv.")
    raise HTTPException(status_code=401, detail="Login fehlgeschlagen.")

# --- START ---
init_sqlite()

if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=8000)