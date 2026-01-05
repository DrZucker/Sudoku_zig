const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const ray = @import("raylib");

pub fn main() !void {
    // Fenster und Grid-Konstanten
    const screenWidth = 600;
    const screenHeight = 600;
    const cellSize = 60;
    const offset = (screenWidth - (cellSize * 9)) / 2;

    // Raylib Fenster öffnen
    ray.initWindow(screenWidth, screenHeight, "Zig Sudoku");
    defer ray.closeWindow();
    ray.setTargetFPS(60);

    // Speicherverwaltung
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Spiel initialisieren und Rätsel erstellen
    var game = Sudoku.init(allocator);
    defer game.deinit();
    try game.generate(30);

    var selectedRow: usize = 0;
    var selectedCol: usize = 0;

    // Hauptschleife
    while (!ray.windowShouldClose()) {

        // Steuerung der Auswahl (Cursor)
        if (ray.isKeyPressed(.right)) selectedCol = if (selectedCol < 8) selectedCol + 1 else 8;
        if (ray.isKeyPressed(.left)) selectedCol = if (selectedCol > 0) selectedCol - 1 else 0;
        if (ray.isKeyPressed(.down)) selectedRow = if (selectedRow < 8) selectedRow + 1 else 8;
        if (ray.isKeyPressed(.up)) selectedRow = if (selectedRow > 0) selectedRow - 1 else 0;

        // Tastatureingaben
        const key = ray.getKeyPressed();
        const key_val = @intFromEnum(key);
        const one_val = @intFromEnum(ray.KeyboardKey.one);
        const nine_val = @intFromEnum(ray.KeyboardKey.nine);

        // Schreibschutz prüfen
        if (game.initial_cells[selectedRow][selectedCol] == 0) {
            if (key_val >= one_val and key_val <= nine_val) {
                const val = @as(u8, @intCast(key_val - one_val + 1));
                game.setCell(selectedRow, selectedCol, val);
            }
            if (ray.isKeyPressed(.backspace) or ray.isKeyPressed(.zero)) {
                game.setCell(selectedRow, selectedCol, 0);
            }
        }

        ray.beginDrawing();
        ray.clearBackground(ray.Color.ray_white);

        // --- HIGHLIGHTING LOGIK ---
        const currentNum = game.cells[selectedRow][selectedCol];

        for (0..9) |r| {
            for (0..9) |c| {
                const cellX = @as(f32, @floatFromInt(offset + c * cellSize));
                const cellY = @as(f32, @floatFromInt(offset + r * cellSize));

                // 1. Highlight: Ganze Zeile und Spalte des Cursors
                if (r == selectedRow or c == selectedCol) {
                    ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = cellSize, .height = cellSize }, ray.getColor(0xE0E0E0FF)); // Hellgrau
                }

                // 2. Highlight: Alle Felder mit der gleichen Zahl
                if (currentNum != 0 and game.cells[r][c] == currentNum) {
                    ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = cellSize, .height = cellSize }, ray.getColor(0xC0C0C0FF)); // Etwas dunkleres Grau
                }
            }
        }

        // Sudoku-Gitter zeichnen
        for (0..10) |i| {
            const thickness: f32 = if (i % 3 == 0) 3.0 else 1.0;
            const pos = @as(f32, @floatFromInt(offset + i * cellSize));
            ray.drawLineEx(.{ .x = pos, .y = offset }, .{ .x = pos, .y = offset + 9 * cellSize }, thickness, ray.Color.black);
            ray.drawLineEx(.{ .x = offset, .y = pos }, .{ .x = offset + 9 * cellSize, .y = pos }, thickness, ray.Color.black);
        }

        // Blauer Auswahlrahmen (Cursor)
        const selX = @as(f32, @floatFromInt(offset + selectedCol * cellSize));
        const selY = @as(f32, @floatFromInt(offset + selectedRow * cellSize));
        ray.drawRectangleLinesEx(.{ .x = selX, .y = selY, .width = cellSize, .height = cellSize }, 3, ray.Color.blue);

        // Zahlen zeichnen
        for (0..9) |r| {
            for (0..9) |c| {
                const val = game.cells[r][c];
                if (val != 0) {
                    const text = ray.textFormat("%d", .{val});

                    var textColor = ray.Color.black;
                    if (game.initial_cells[r][c] != 0) {
                        textColor = ray.Color.black;
                    } else if (game.checkInput(r, c, val)) {
                        textColor = ray.Color.dark_blue;
                    } else {
                        textColor = ray.Color.red;
                    }

                    const fontSize = 32;
                    const textWidth = ray.measureText(text, fontSize);
                    const posX = @as(i32, @intCast(offset + c * cellSize)) + @divTrunc(cellSize - textWidth, 2);
                    const posY = @as(i32, @intCast(offset + r * cellSize)) + @divTrunc(cellSize - fontSize, 2);

                    ray.drawText(text, posX, posY, fontSize, textColor);
                }
            }
        }

        ray.endDrawing();
    }
}
