import csv
import os
import random
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

app = FastAPI()

# Datenmodell für die Kommunikation mit Zig
class SudokuData(BaseModel):
    difficulty: str
    grid: str
    solution: str

FILE_PATH = "/app/data/pool.csv"

def init_csv():
    """Erstellt die Datei mit Header, falls sie nicht existiert oder leer ist."""
    if not os.path.exists(FILE_PATH) or os.path.getsize(FILE_PATH) == 0:
        os.makedirs(os.path.dirname(FILE_PATH), exist_ok=True)
        with open(FILE_PATH, "w", newline="", encoding="utf-8") as f:
            # Hier schreiben wir den Header ohne extra Newline am Ende, 
            # da wir das Newline beim ersten Datensatz am Anfang setzen.
            writer = csv.writer(f, delimiter=";", lineterminator="")
            writer.writerow(["id", "difficulty", "grid", "solution"])

@app.post("/add-sudoku")
async def add_to_csv(data: SudokuData):
    init_csv()
    
    # Aktuelle ID ermitteln (Anzahl der Zeilen, die Text enthalten)
    with open(FILE_PATH, "r", encoding="utf-8") as f:
        lines = [l for l in f.readlines() if l.strip()]
        next_id = len(lines)

    # Daten anhängen
    with open(FILE_PATH, "a", newline="", encoding="utf-8") as f:
        # 1. ZUERST die neue Zeile schreiben
        f.write("\n")
        
        # 2. Dann die Daten schreiben OHNE automatisches Newline am Ende
        writer = csv.writer(f, delimiter=";", lineterminator="")
        writer.writerow([next_id, data.difficulty, data.grid, data.solution])
        
    return {"status": "ok", "id": next_id}

@app.get("/get-sudoku/{diff}")
async def get_sudoku(diff: str):
    init_csv()
    matches = []
    
    with open(FILE_PATH, mode='r', encoding="utf-8") as f:
        # DictReader verarbeitet die CSV-Struktur
        reader = csv.DictReader(f, delimiter=';')
        for row in reader:
            # Sicherstellen, dass die Zeile nicht leer ist (z.B. durch manuelle Edits)
            if not row or 'difficulty' not in row or not row['difficulty']:
                continue
                
            if row['difficulty'] == diff:
                matches.append(row)
    
    if matches:
        return random.choice(matches)
    
    # 404 Fehler, damit Zig weiß: "Nichts da, ich muss selbst generieren"
    raise HTTPException(status_code=404, detail=f"Kein Sudoku für '{diff}' im Pool.")

if __name__ == "__main__":
    import uvicorn
    # Startet den Server auf Port 8000
    uvicorn.run(app, host="0.0.0.0", port=8000)