const std = @import("std");

pub const Move = struct {
    row: usize,
    col: usize,
    value: u8,
};

pub const Sudoku = struct {
    // Spielfeld (aktueller Stand)
    cells: [9][9]u8,

    // Das Rätsel am Anfang (für Schreibschutz & Farbe)
    initial_cells: [9][9]u8,

    // Die fertige Lösung
    solution: [9][9]u8,

    // Alocator falls dynamisches Speichern gebraucht wird
    allocator: std.mem.Allocator,

    history: std.ArrayList(Move),

    prng: std.Random.DefaultPrng,

    // Konstruktor
    pub fn init(allocator: std.mem.Allocator) Sudoku {
        const seed = @as(u64, @intCast(std.time.timestamp())); // Aktuelle Zeit als Seed für Zufallsgenerator
        return .{
            .cells = [_][9]u8{[_]u8{0} ** 9} ** 9,
            .initial_cells = [_][9]u8{[_]u8{0} ** 9} ** 9,
            .solution = [_][9]u8{[_]u8{0} ** 9} ** 9,
            .allocator = allocator,
            .history = std.ArrayList(Move).init(allocator),
            .prng = std.Random.DefaultPrng.init(seed),
        };
    }

    // Methode zum setzen einer Zelle
    // self = this für zig
    // usize = unsigned und Bit Anzahl egal
    pub fn setCell(self: *Sudoku, row: usize, col: usize, value: u8) void {
        if (row < 9 and col < 9 and value <= 9) {
            self.cells[row][col] = value;
        }
    }

    // Validierung
    pub fn isValid(self: *const Sudoku, row: usize, col: usize, num: u8) bool {
        // Spalten prüfen
        for (0..9) |i| {
            if (self.cells[i][col] == num) return false;
        }

        // Zeilen prüfen
        for (0..9) |i| {
            if (self.cells[row][i] == num) return false;
        }

        // 3x3 Grid prüfen
        const startRow = (row / 3) * 3;
        const startCol = (col / 3) * 3;

        for (0..3) |i| {
            for (0..3) |j| {
                if (self.cells[startRow + i][startCol + j] == num) return false;
            }
        }

        return true; // Alles ist valide
    }

    // Backtracking-Algorithmus
    pub fn solve(self: *Sudoku) !bool {
        for (0..9) |row| {
            for (0..9) |col| {
                // lehres Feld wird gesucht
                if (self.cells[row][col] == 0) {
                    for (1..10) |num| { // Probiert Zahlen 1 bis 9 aus
                        const val: u8 = @intCast(num);
                        if (self.isValid(row, col, val)) {
                            self.cells[row][col] = val;

                            // Zug Speichern (Korrektur: self.allocator entfernt)
                            try self.history.append(.{ .row = row, .col = col, .value = val });

                            // Rekursion
                            if (try self.solve()) return true;

                            // Backtracking
                            self.cells[row][col] = 0;
                            // Zug Speichern (Korrektur: self.allocator entfernt)
                            try self.history.append(.{ .row = row, .col = col, .value = 0 });
                        }
                    }
                    return false; // Keine Lösung gefunden
                }
            }
        }
        return true; // Alle Felder sind belegt
    }

    // Hilfsmethode für Zufallsbefüllung
    pub fn fillRandom(self: *Sudoku) !bool {
        for (0..9) |row| {
            for (0..9) |col| {
                if (self.cells[row][col] == 0) {
                    var nums = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9 };
                    // Mische die Zahlen zufällig
                    self.prng.random().shuffle(u8, &nums);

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

    // Spielfeld generieren
    pub fn generate(self: *Sudoku, difficulty: u8) !void {
        var valid_generator = false;
        while (!valid_generator) {

            // Feld leeren
            self.cells = [_][9]u8{[_]u8{0} ** 9} ** 9;

            // Gitter füllen
            _ = try self.fillRandom();

            // Vollständige Lösung speichern
            self.solution = self.cells;
            const copy = self.solution;

            // Felder entfernen
            var removed: u8 = 0;
            while (removed < difficulty) {
                const row = self.prng.random().intRangeLessThan(usize, 0, 9);
                const col = self.prng.random().intRangeLessThan(usize, 0, 9);

                if (self.cells[row][col] != 0) {
                    self.cells[row][col] = 0;
                    removed += 1;
                }
            }

            // Testen ob der Algorithmus die selbe Lösung bekommt
            var test_sudoku = Sudoku.init(self.allocator);
            defer test_sudoku.deinit();
            test_sudoku.cells = self.cells;

            if (try test_sudoku.solve()) {
                if (isGridEqual(test_sudoku.cells, copy)) {
                    valid_generator = true;
                    // Zustand als Rätsel-Startpunkt speichern (für Schreibschutz)
                    self.initial_cells = self.cells;
                }
            }
        }
    }

    // Eingabe gegen Lösung prüfen
    pub fn checkInput(self: *Sudoku, row: usize, col: usize, input: u8) bool {
        return self.solution[row][col] == input;
    }

    // Ausgabe für den Anfang
    pub fn print(self: *Sudoku) void {
        for (self.cells) |row| {
            for (row) |cell| {
                std.debug.print("{d} ", .{cell}); // d ist ein Platzhalter für Double
            }
            std.debug.print("\n", .{});
        }
    }

    // Ressourcen freigeben
    pub fn deinit(self: *Sudoku) void {
        // Korrektur: Klammern leer lassen!
        self.history.deinit();
    }
};

// Hilfsfunktion zum Vergleichen zweier Gitter
fn isGridEqual(grid1: [9][9]u8, grid2: [9][9]u8) bool {
    for (0..9) |row| {
        for (0..9) |col| {
            if (grid1[row][col] != grid2[row][col]) {
                return false;
            }
        }
    }
    return true;
}
