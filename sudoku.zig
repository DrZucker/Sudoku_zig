const std = @import("std");

pub const Sudoku = struct {
    //Spielfeld
    cells: [9][9]u8,

    //Alocater falls dynamisches Speichern gebraucht wird
    allocater: std.mem.Allocator,

    //Konstruktor
    pub fn init(allocator: std.mem.Allocator) Sudoku {
        return .{
            .cells = [_][9]u8{[_]u8{0} ** 9} ** 9,
            .allocater = allocator,
        };
    }

    //Methode zum setzen einer Zelle
    // self = this für zig
    //usize = unsigned und Bit Anzahl egal
    pub fn setCell(self: *Sudoku, row: usize, col: usize, value: u8) void {
        if (row < 9 and col < 9 and value <= 9) {
            self.cells[row][col] = value;
        }
    }

    //Validierung
    pub fn isValid(slef: *const Sudoku, row: usize, col: usize, num: u8) bool {
        //Spalten prüfen
        for (0..9) |i| {
            if (slef.cells[i][col] == num) return false;
        }

        //Zeilen prüfen
        for (0..9) |i| {
            if (slef.cells[row][i] == num) return false;
        }

        //3x3 Grid prüfen
        const startRow = (row / 3) * 3;
        const startCol = (col / 3) * 3;

        for (0..3) |i| {
            for (0..3) |j| {
                if (slef.cells[startRow + i][startCol + j] == num) return false;
            }
        }

        return true; // Alles ist valide
    }

    //Backtracking-Algorithmus
    pub fn solve(self: *Sudoku) bool {
        for (0..9) |row| {
            for (0..9) |col| {
                //lehres Feld wird gesucht
                if (self.cells[row][col] == 0) {
                    for (1..10) |num| { //Probiert Zahlen 1 bis 9 aus
                        const val: u8 = @intCast(num);
                        if (self.isValid(row, col, val)) {
                            self.cells[row][col] = val;

                            //Rekursion
                            if (self.solve()) return true;

                            //Backtracking
                            self.cells[row][col] = 0;
                        }
                    }
                    return false; //Keine Lösung gefunden
                }
            }
        }
        return true; //Alle Felder sind belegt
    }

    //Ausgabe für den Anfang
    pub fn print(self: *Sudoku) void {
        for (self.cells) |row| {
            for (row) |cell| {
                std.debug.print("{d} ", .{cell}); // d ist ein Platzhalter für Double
            }
            std.debug.print("\n", .{});
        }
    }
};
