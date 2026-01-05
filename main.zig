const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const ray = @import("raylib");

pub fn main() !void {
    const screenWidth = 600;
    const screenHeight = 600;
    const cellSize = 60;
    const offset = (screenWidth - (cellSize * 9)) / 2;

    ray.initWindow(screenWidth, screenHeight, "Zig Sudoku");
    defer ray.closeWindow();
    ray.setTargetFPS(60);

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var game = Sudoku.init(allocator);
    defer game.deinit();
    try game.generate(30);

    var selectedRow: usize = 0;
    var selectedCol: usize = 0;

    while (!ray.windowShouldClose()) {
        // --- INPUT: Navigation ---
        if (ray.isKeyPressed(.right)) selectedCol = if (selectedCol < 8) selectedCol + 1 else 8;
        if (ray.isKeyPressed(.left)) selectedCol = if (selectedCol > 0) selectedCol - 1 else 0;
        if (ray.isKeyPressed(.down)) selectedRow = if (selectedRow < 8) selectedRow + 1 else 8;
        if (ray.isKeyPressed(.up)) selectedRow = if (selectedRow > 0) selectedRow - 1 else 0;

        const key = ray.getKeyPressed();

        // Zahlen-Input (1-9)
        if (@intFromEnum(key) >= @intFromEnum(ray.KeyboardKey.one) and @intFromEnum(key) <= @intFromEnum(ray.KeyboardKey.nine)) {
            const val = @as(u8, @intCast(@intFromEnum(key) - @intFromEnum(ray.KeyboardKey.one) + 1));
            game.setCell(selectedRow, selectedCol, val);
        }

        if (ray.isKeyPressed(.backspace) or ray.isKeyPressed(.zero)) {
            game.setCell(selectedRow, selectedCol, 0);
        }

        // --- DRAWING ---
        ray.beginDrawing();
        ray.clearBackground(ray.Color.ray_white);

        // Gitter zeichnen
        for (0..10) |i| {
            const thickness: f32 = if (i % 3 == 0) 3.0 else 1.0;
            const pos = @as(f32, @floatFromInt(offset + i * cellSize));

            ray.drawLineEx(.{ .x = pos, .y = @as(f32, @floatFromInt(offset)) }, .{ .x = pos, .y = @as(f32, @floatFromInt(offset + 9 * cellSize)) }, thickness, ray.Color.black);
            ray.drawLineEx(.{ .x = @as(f32, @floatFromInt(offset)), .y = pos }, .{ .x = @as(f32, @floatFromInt(offset + 9 * cellSize)), .y = pos }, thickness, ray.Color.black);
        }

        // Auswahl-Rechteck
        const selX = @as(f32, @floatFromInt(offset + selectedCol * cellSize));
        const selY = @as(f32, @floatFromInt(offset + selectedRow * cellSize));
        ray.drawRectangleLinesEx(.{ .x = selX, .y = selY, .width = cellSize, .height = cellSize }, 3, ray.Color.blue);

        // Zahlen zeichnen
        for (0..9) |r| {
            for (0..9) |c| {
                const val = game.cells[r][c];
                if (val != 0) {
                    // KORREKTUR HIER: Argumente in .{} einbetten
                    const text = ray.textFormat("%d", .{val});

                    const fontSize = 32;
                    const textWidth = ray.measureText(text, fontSize);

                    const posX = @as(i32, @intCast(offset + c * cellSize)) + @divTrunc(cellSize - textWidth, 2);
                    const posY = @as(i32, @intCast(offset + r * cellSize)) + @divTrunc(cellSize - fontSize, 2);

                    const color = if (game.solution[r][c] == val) ray.Color.dark_gray else ray.Color.maroon;
                    ray.drawText(text, posX, posY, fontSize, color);
                }
            }
        }

        ray.endDrawing();
    }
}
