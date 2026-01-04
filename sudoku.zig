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
