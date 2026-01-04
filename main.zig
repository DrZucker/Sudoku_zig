const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;

pub fn main() !void {
    // 1. GeneralPurposeAllocator für die Speicherüberwachung
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // 2. Sudoku initialisieren
    var mySudoku = Sudoku.init(allocator);
    defer mySudoku.deinit();

    std.debug.print("--- Sudoku Generator Test ---\n\n", .{});

    // 3. Rätsel generieren (z.B. 40 Felder entfernen)
    const difficulty: u8 = 40;
    try mySudoku.generate(difficulty);

    std.debug.print("Generiertes Raetsel ({d} leere Felder):\n", .{difficulty});
    mySudoku.print();

    // 4. Den Solver drüberlaufen lassen
    std.debug.print("\nLoese Sudoku...\n", .{});
    const solved = try mySudoku.solve();

    if (solved) {
        std.debug.print("\nLoesung gefunden:\n", .{});
        mySudoku.print();

        // 5. Vergleich mit der internen Lösung (Golden Solution)
        // Wir können hier direkt auf mySudoku.solution zugreifen
        var match = true;
        for (0..9) |r| {
            for (0..9) |c| {
                if (mySudoku.cells[r][c] != mySudoku.solution[r][c]) {
                    match = false;
                }
            }
        }

        if (match) {
            std.debug.print("\nERFOLG: Die Loesung stimmt mit der Goldenen Loesung ueberein!\n", .{});
        } else {
            std.debug.print("\nFEHLER: Die Loesung weicht von der Goldenen Loesung ab!\n", .{});
        }

        // 6. Test der History-Länge
        std.debug.print("Anzahl der Rechenschritte (History): {d}\n", .{mySudoku.history.items.len});
    } else {
        std.debug.print("\nKonnte keine Loesung finden. (Sollte bei korrektem Generator nicht passieren!)\n", .{});
    }
}
