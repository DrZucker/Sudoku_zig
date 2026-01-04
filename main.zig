const std = @import("std");
const sudoku = @import("sudoku.zig").Sudoku;

pub fn main() !void {
    //Speicherverwltung initialisieren
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    //Sudoku erstellen
    var mySudoku = sudoku.init(allocator);

    //Werte setzen
    mySudoku.setCell(0, 0, 5);
    mySudoku.setCell(4, 4, 9);

    // 4. Test-Ausgabe
    std.debug.print("Dein erstes Zig-Sudoku:\n", .{});
    mySudoku.print();
}
