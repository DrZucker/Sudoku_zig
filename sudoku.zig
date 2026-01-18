const std = @import("std");

// Struktur für einen einzelnen Spielzug (wichtig für die History/Undo)
pub const Move = struct {
    row: usize,
    col: usize,
    value: u8,
};

pub const Sudoku = struct {
    // ID für das Datenbank-Matching
    id: i32 = -1,
    cells: [9][9]u8, // Das aktuelle Spielfeld
    initial_cells: [9][9]u8, // Die festen Zahlen am Anfang
    solution: [9][9]u8, // Die fertige Lösung

    // Notizen-Speicher
    notes: [9][9][10]bool,

    allocator: std.mem.Allocator,
    history: std.ArrayList(Move), // Liste aller gemachten Züge
    prng: std.Random.DefaultPrng, // Zufallszahlengenerator

    // Erstellt ein leeres Sudoku-Objekt
    pub fn init(allocator: std.mem.Allocator) Sudoku {
        const seed = @as(u64, @intCast(std.time.timestamp()));
        return .{
            .id = -1,
            .cells = [_][9]u8{[_]u8{0} ** 9} ** 9,
            .initial_cells = [_][9]u8{[_]u8{0} ** 9} ** 9,
            .solution = [_][9]u8{[_]u8{0} ** 9} ** 9,
            .notes = [_][9][10]bool{[_][10]bool{[_]bool{false} ** 10} ** 9} ** 9,
            .allocator = allocator,
            .history = std.ArrayList(Move).init(allocator),
            .prng = std.Random.DefaultPrng.init(seed),
        };
    }

    // Setzt eine Zahl in eine Zelle
    pub fn setCell(self: *Sudoku, row: usize, col: usize, value: u8) void {
        if (row < 9 and col < 9 and value <= 9) {
            self.cells[row][col] = value;
        }
    }

    // Prüft, ob eine Zahl nach den Sudoku-Regeln platziert werden darf
    pub fn isValid(self: *const Sudoku, row: usize, col: usize, num: u8) bool {
        for (0..9) |i| {
            if (self.cells[i][col] == num) return false; // Checkt Spalte
            if (self.cells[row][i] == num) return false; // Checkt Reihe
        }
        // Checkt den 3x3 Block
        const startRow = (row / 3) * 3;
        const startCol = (col / 3) * 3;
        for (0..3) |i| {
            for (0..3) |j| {
                if (self.cells[startRow + i][startCol + j] == num) return false;
            }
        }
        return true;
    }

    // Backtracking-Algorithmus: Versucht das Sudoku logisch zu lösen
    pub fn solve(self: *Sudoku) !bool {
        for (0..9) |row| {
            for (0..9) |col| {
                if (self.cells[row][col] == 0) {
                    for (1..10) |num| {
                        const val: u8 = @intCast(num);
                        if (self.isValid(row, col, val)) {
                            self.cells[row][col] = val;
                            if (try self.solve()) return true; // Rekursion
                            self.cells[row][col] = 0; // Backtrack
                        }
                    }
                    return false;
                }
            }
        }
        return true;
    }

    // Füllt das Board zufällig
    pub fn fillRandom(self: *Sudoku) !bool {
        for (0..9) |row| {
            for (0..9) |col| {
                if (self.cells[row][col] == 0) {
                    var nums = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9 };
                    self.prng.random().shuffle(u8, &nums); // Zahlen mischen
                    for (nums) |num| {
                        if (self.isValid(row, col, num)) {
                            self.cells[row][col] = num;
                            if (try self.fillRandom()) return true;
                            self.cells[row][col] = 0;
                        }
                    }
                    return false;
                }
            }
        }
        return true;
    }

    // Erzeugt ein neues Rätsel durch Entfernen von Zahlen
    pub fn generate(self: *Sudoku, difficulty: u8) !void {
        self.cells = [_][9]u8{[_]u8{0} ** 9} ** 9;
        self.notes = [_][9][10]bool{[_][10]bool{[_]bool{false} ** 10} ** 9} ** 9;

        _ = try self.fillRandom(); // Erst voll machen
        self.solution = self.cells; // Lösung speichern
        const copy = self.solution;

        var removed: u8 = 0;
        var attempts: u32 = 0;
        const max_attempts: u32 = 200;

        // Entferne so viele Zahlen, wie der Schwierigkeitsgrad vorgibt
        while (removed < difficulty and attempts < max_attempts) {
            const row = self.prng.random().intRangeLessThan(usize, 0, 9);
            const col = self.prng.random().intRangeLessThan(usize, 0, 9);

            if (self.cells[row][col] != 0) {
                const backup = self.cells[row][col];
                self.cells[row][col] = 0;

                // Testen, ob das Sudoku immer noch eindeutig lösbar ist
                var test_sudoku = Sudoku.init(self.allocator);
                defer test_sudoku.deinit();
                test_sudoku.cells = self.cells;

                if (try test_sudoku.solve()) {
                    if (isGridEqual(test_sudoku.cells, copy)) {
                        removed += 1;
                        attempts = 0;
                        continue;
                    }
                }
                self.cells[row][col] = backup; // Wenn nicht eindeutig, Zahl zurücksetzen
                attempts += 1;
            }
        }
        self.initial_cells = self.cells; // Start-Zustand merken
    }

    // Hilfsfunktion: Ist die Eingabe des Nutzers korrekt?
    pub fn checkInput(self: *const Sudoku, row: usize, col: usize, input: u8) bool {
        return self.solution[row][col] == input;
    }

    // Speicher wieder freigeben
    pub fn deinit(self: *Sudoku) void {
        self.history.deinit();
    }

    // Prüft, ob alle Zellen korrekt ausgefüllt sind
    pub fn isFinished(self: *const Sudoku) bool {
        for (0..9) |r| {
            for (0..9) |c| {
                if (self.cells[r][c] == 0 or self.cells[r][c] != self.solution[r][c]) {
                    return false;
                }
            }
        }
        return true;
    }

    // Wandelt das Startgitter in einen langen String um
    pub fn getInitialGridString(self: *const Sudoku) [81]u8 {
        var str: [81]u8 = undefined;
        for (0..9) |r| {
            for (0..9) |c| {
                str[r * 9 + c] = self.initial_cells[r][c] + '0';
            }
        }
        return str;
    }

    // Wandelt die Lösung in einen langen String um
    pub fn getSolutionString(self: *const Sudoku) [81]u8 {
        var str: [81]u8 = undefined;
        for (0..9) |r| {
            for (0..9) |c| {
                str[r * 9 + c] = self.solution[r][c] + '0';
            }
        }
        return str;
    }
};

// Vergleicht zwei 9x9 Gitter miteinander
fn isGridEqual(grid1: [9][9]u8, grid2: [9][9]u8) bool {
    for (0..9) |row| {
        for (0..9) |col| {
            if (grid1[row][col] != grid2[row][col]) return false;
        }
    }
    return true;
}
