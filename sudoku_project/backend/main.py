import csv, os, random
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

app = FastAPI()
class SudokuData(BaseModel):
    difficulty: str
    grid: str
    solution: str

FILE_PATH = "/app/data/pool.csv"

def init_csv():
    if not os.path.exists(FILE_PATH):
        os.makedirs(os.path.dirname(FILE_PATH), exist_ok=True)
        with open(FILE_PATH, "w", newline="") as f:
            writer = csv.writer(f, delimiter=";")
            writer.writerow(["id", "difficulty", "grid", "solution"])

@app.post("/add-sudoku")
async def add_to_csv(data: SudokuData):
    init_csv()
    with open(FILE_PATH, "r") as f:
        next_id = sum(1 for _ in f)
    with open(FILE_PATH, "a", newline="") as f:
        writer = csv.writer(f, delimiter=";")
        writer.writerow([next_id, data.difficulty, data.grid, data.solution])
    return {"status": "ok"}

@app.get("/get-sudoku/{diff}")
async def get_sudoku(diff: str):
    init_csv()
    matches = []
    with open(FILE_PATH, mode='r') as f:
        reader = csv.DictReader(f, delimiter=';')
        for row in reader:
            if row['difficulty'] == diff:
                matches.append(row)
    if matches: return random.choice(matches)
    raise HTTPException(status_code=404, detail="Not Found")