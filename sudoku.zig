const std = @import("std");

pub const Move = struct {
    row: usize,
    col: usize,
    value: u8,
};

pub const Sudoku = struct {
    cells: [9][9]u8,
    initial_cells: [9][9]u8,
    solution: [9][9]u8,

    // Notizen-Speicher: [Reihe][Spalte][Zahl 1-9]
    // Wir nutzen ein Array der Größe 10, damit wir den Index 1-9 direkt nutzen können
    notes: [9][9][10]bool,

    allocator: std.mem.Allocator,
    history: std.ArrayList(Move),
    prng: std.Random.DefaultPrng,

    pub fn init(allocator: std.mem.Allocator) Sudoku {
        const seed = @as(u64, @intCast(std.time.timestamp()));
        return .{
            .cells = [_][9]u8{[_]u8{0} ** 9} ** 9,
            .initial_cells = [_][9]u8{[_]u8{0} ** 9} ** 9,
            .solution = [_][9]u8{[_]u8{0} ** 9} ** 9,
            .notes = [_][9][10]bool{[_][10]bool{[_]bool{false} ** 10} ** 9} ** 9,
            .allocator = allocator,
            .history = std.ArrayList(Move).init(allocator),
            .prng = std.Random.DefaultPrng.init(seed),
        };
    }

    pub fn setCell(self: *Sudoku, row: usize, col: usize, value: u8) void {
        if (row < 9 and col < 9 and value <= 9) {
            self.cells[row][col] = value;
        }
    }

    pub fn isValid(self: *const Sudoku, row: usize, col: usize, num: u8) bool {
        for (0..9) |i| {
            if (self.cells[i][col] == num) return false;
            if (self.cells[row][i] == num) return false;
        }
        const startRow = (row / 3) * 3;
        const startCol = (col / 3) * 3;
        for (0..3) |i| {
            for (0..3) |j| {
                if (self.cells[startRow + i][startCol + j] == num) return false;
            }
        }
        return true;
    }

    pub fn solve(self: *Sudoku) !bool {
        for (0..9) |row| {
            for (0..9) |col| {
                if (self.cells[row][col] == 0) {
                    for (1..10) |num| {
                        const val: u8 = @intCast(num);
                        if (self.isValid(row, col, val)) {
                            self.cells[row][col] = val;
                            if (try self.solve()) return true;
                            self.cells[row][col] = 0;
                        }
                    }
                    return false;
                }
            }
        }
        return true;
    }

    pub fn fillRandom(self: *Sudoku) !bool {
        for (0..9) |row| {
            for (0..9) |col| {
                if (self.cells[row][col] == 0) {
                    var nums = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9 };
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

    pub fn generate(self: *Sudoku, difficulty: u8) !void {
        // Reset
        self.cells = [_][9]u8{[_]u8{0} ** 9} ** 9;
        self.notes = [_][9][10]bool{[_][10]bool{[_]bool{false} ** 10} ** 9} ** 9;

        _ = try self.fillRandom();
        self.solution = self.cells;
        const copy = self.solution;

        var removed: u8 = 0;
        var attempts: u32 = 0;
        const max_attempts: u32 = 200; // Verhindert Endlosschleife bei Experten

        while (removed < difficulty and attempts < max_attempts) {
            const row = self.prng.random().intRangeLessThan(usize, 0, 9);
            const col = self.prng.random().intRangeLessThan(usize, 0, 9);

            if (self.cells[row][col] != 0) {
                const backup = self.cells[row][col];
                self.cells[row][col] = 0;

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
                self.cells[row][col] = backup;
                attempts += 1;
            }
        }
        self.initial_cells = self.cells;
    }

    pub fn checkInput(self: *Sudoku, row: usize, col: usize, input: u8) bool {
        return self.solution[row][col] == input;
    }

    pub fn deinit(self: *Sudoku) void {
        self.history.deinit();
    }

    pub fn isFinished(self: *const Sudoku) bool {
        for (0..9) |r| {
            for (0..9) |c| {
                // Das Spiel ist fertig, wenn kein Feld mehr 0 ist
                // UND alle Felder mit der Lösung übereinstimmen
                if (self.cells[r][c] == 0 or self.cells[r][c] != self.solution[r][c]) {
                    return false;
                }
            }
        }
        return true;
    }

    // Wandelt das Start-Gitter in einen 81-stelligen String um
    pub fn getInitialGridString(self: *const Sudoku) [81]u8 {
        var str: [81]u8 = undefined;
        for (0..9) |r| {
            for (0..9) |c| {
                str[r * 9 + c] = self.initial_cells[r][c] + '0';
            }
        }
        return str;
    }

    // Wandelt die Lösung in einen 81-stelligen String um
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

fn isGridEqual(grid1: [9][9]u8, grid2: [9][9]u8) bool {
    for (0..9) |row| {
        for (0..9) |col| {
            if (grid1[row][col] != grid2[row][col]) return false;
        }
    }
    return true;
}
