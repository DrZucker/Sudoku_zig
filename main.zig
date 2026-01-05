const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const ray = @import("raylib");

const GameState = enum { Menu, DifficultySelect, Playing, Settings };

pub fn main() !void {
    const screenWidth = 600;
    const screenHeight = 750;
    ray.initWindow(screenWidth, screenHeight, "Zig Sudoku Pro");
    defer ray.closeWindow();
    ray.setTargetFPS(60);

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var game = Sudoku.init(allocator);
    defer game.deinit();

    // Zustands-Variablen
    var currentState = GameState.Menu;
    var noteMode = false;
    var highlightScope = true;
    var highlightSameNumbers = true;
    var selectedRow: usize = 0;
    var selectedCol: usize = 0;

    while (!ray.windowShouldClose()) {
        const mousePos = ray.getMousePosition();
        const clicked = ray.isMouseButtonPressed(.left);

        ray.beginDrawing();
        ray.clearBackground(ray.Color.ray_white);

        switch (currentState) {
            // --- HAUPTMENÜ ---
            .Menu => {
                ray.drawText("SUDOKU", 180, 100, 60, ray.Color.black);
                if (drawButton("Neues Spiel", 200, 250, 200, 50, mousePos, clicked)) currentState = .DifficultySelect;
                if (drawButton("Einstellungen", 200, 320, 200, 50, mousePos, clicked)) currentState = .Settings;
            },

            // --- SCHWIERIGKEIT ---
            .DifficultySelect => {
                ray.drawText("Schwierigkeit", 180, 80, 35, ray.Color.black);
                const diffs = [_][:0]const u8{ "Beginner", "Leicht", "Medium", "Schwer", "Experte" };
                const holes = [_]u8{ 20, 35, 45, 50, 55 };

                for (diffs, holes, 0..) |name, h, i| {
                    if (drawButton(name, 200, 180 + @as(i32, @intCast(i)) * 65, 200, 45, mousePos, clicked)) {
                        try game.generate(h);
                        currentState = .Playing;
                    }
                }
                if (drawButton("Zurück", 200, 550, 200, 45, mousePos, clicked)) currentState = .Menu;
            },

            // --- EINSTELLUNGEN ---
            .Settings => {
                ray.drawText("Einstellungen", 180, 80, 40, ray.Color.black);

                const l1 = if (highlightScope) "Fadenkreuz: AN" else "Fadenkreuz: AUS";
                if (drawButton(l1, 150, 200, 300, 50, mousePos, clicked)) highlightScope = !highlightScope;

                const l2 = if (highlightSameNumbers) "Gleiche Zahlen: AN" else "Gleiche Zahlen: AUS";
                if (drawButton(l2, 150, 280, 300, 50, mousePos, clicked)) highlightSameNumbers = !highlightSameNumbers;

                if (drawButton("Zurück", 200, 500, 200, 50, mousePos, clicked)) currentState = .Menu;
            },

            // --- SPIELFELD ---
            .Playing => {
                const cellSize = 60;
                const offset = (screenWidth - (cellSize * 9)) / 2;

                // Status-Texte
                ray.drawText(if (noteMode) "MODUS: NOTIZEN" else "MODUS: ZAHLEN", 210, 680, 20, if (noteMode) ray.Color.orange else ray.Color.dark_blue);
                ray.drawText("[Leertaste] Modus wechseln", 195, 710, 15, ray.Color.gray);

                // Inputs
                if (ray.isKeyPressed(.space)) noteMode = !noteMode;
                if (ray.isKeyPressed(.right)) selectedCol = if (selectedCol < 8) selectedCol + 1 else 8;
                if (ray.isKeyPressed(.left)) selectedCol = if (selectedCol > 0) selectedCol - 1 else 0;
                if (ray.isKeyPressed(.down)) selectedRow = if (selectedRow < 8) selectedRow + 1 else 8;
                if (ray.isKeyPressed(.up)) selectedRow = if (selectedRow > 0) selectedRow - 1 else 0;

                const key = ray.getKeyPressed();
                const key_val = @intFromEnum(key);
                if (game.initial_cells[selectedRow][selectedCol] == 0) {
                    if (key_val >= @intFromEnum(ray.KeyboardKey.one) and key_val <= @intFromEnum(ray.KeyboardKey.nine)) {
                        const val = @as(u8, @intCast(key_val - @intFromEnum(ray.KeyboardKey.one) + 1));
                        if (noteMode) {
                            game.notes[selectedRow][selectedCol][val] = !game.notes[selectedRow][selectedCol][val];
                        } else {
                            game.setCell(selectedRow, selectedCol, val);
                            clearRelatedNotes(&game, selectedRow, selectedCol, val);
                        }
                    }
                    if (ray.isKeyPressed(.backspace)) {
                        game.setCell(selectedRow, selectedCol, 0);
                        for (1..10) |i| game.notes[selectedRow][selectedCol][i] = false;
                    }
                }

                // Zeichnen
                drawBackgroundEffects(&game, offset, cellSize, selectedRow, selectedCol, highlightScope, highlightSameNumbers);
                drawGrid(offset, cellSize);
                drawNumbersAndNotes(&game, offset, cellSize, selectedRow, selectedCol);

                // Blauer Auswahlrahmen
                const selX = @as(f32, @floatFromInt(offset + @as(i32, @intCast(selectedCol)) * cellSize));
                const selY = @as(f32, @floatFromInt(offset + @as(i32, @intCast(selectedRow)) * cellSize));
                ray.drawRectangleLinesEx(.{ .x = selX, .y = selY, .width = cellSize, .height = cellSize }, 3, ray.Color.blue);

                // Buttons
                if (drawButton("Hilfe", 225, 620, 150, 40, mousePos, clicked)) {
                    const sol = game.solution[selectedRow][selectedCol];
                    game.setCell(selectedRow, selectedCol, sol);
                    clearRelatedNotes(&game, selectedRow, selectedCol, sol);
                }
                if (drawButton("Menü", 10, 10, 80, 30, mousePos, clicked)) currentState = .Menu;
            },
        }
        ray.endDrawing();
    }
}

// --- HILFSFUNKTIONEN ---

fn drawButton(text: [:0]const u8, x: i32, y: i32, w: i32, h: i32, mouse: ray.Vector2, clicked: bool) bool {
    const rect = ray.Rectangle{ .x = @as(f32, @floatFromInt(x)), .y = @as(f32, @floatFromInt(y)), .width = @as(f32, @floatFromInt(w)), .height = @as(f32, @floatFromInt(h)) };
    const hover = ray.checkCollisionPointRec(mouse, rect);
    const color = if (hover) ray.getColor(0xCCCCCCFF) else ray.getColor(0xEEEEEEFF);
    ray.drawRectangleRec(rect, color);
    ray.drawRectangleLinesEx(rect, 2, ray.Color.gray);
    const textLen = ray.measureText(text, 20);
    ray.drawText(text, x + @divTrunc(w - textLen, 2), y + @divTrunc(h - 20, 2), 20, ray.Color.black);
    return hover and clicked;
}

fn drawGrid(offset: i32, cellSize: i32) void {
    for (0..10) |i| {
        const thickness: f32 = if (i % 3 == 0) 3.0 else 1.0;
        const i_i32: i32 = @intCast(i);
        const pos = @as(f32, @floatFromInt(offset + i_i32 * cellSize));
        ray.drawLineEx(.{ .x = pos, .y = @as(f32, @floatFromInt(offset)) }, .{ .x = pos, .y = @as(f32, @floatFromInt(offset + 9 * cellSize)) }, thickness, ray.Color.black);
        ray.drawLineEx(.{ .x = @as(f32, @floatFromInt(offset)), .y = pos }, .{ .x = @as(f32, @floatFromInt(offset + 9 * cellSize)), .y = pos }, thickness, ray.Color.black);
    }
}

fn drawBackgroundEffects(game: *Sudoku, offset: i32, cellSize: i32, selectedRow: usize, selectedCol: usize, highlightScope: bool, highlightSameNumbers: bool) void {
    const currentNum = game.cells[selectedRow][selectedCol];
    for (0..9) |r| {
        for (0..9) |c| {
            const cellX = @as(f32, @floatFromInt(offset + @as(i32, @intCast(c)) * cellSize));
            const cellY = @as(f32, @floatFromInt(offset + @as(i32, @intCast(r)) * cellSize));

            if (highlightScope and (r == selectedRow or c == selectedCol)) {
                ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = 60, .height = 60 }, ray.getColor(0xDCDCDCFF));
            }
            if (highlightSameNumbers and currentNum != 0 and game.cells[r][c] == currentNum) {
                ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = 60, .height = 60 }, ray.getColor(0xBFBFBFFF));
            }
        }
    }
}

fn drawNumbersAndNotes(game: *Sudoku, offset: i32, cellSize: i32, selectedRow: usize, selectedCol: usize) void {
    const currentSelectedNum = game.cells[selectedRow][selectedCol];
    for (0..9) |r| {
        for (0..9) |c| {
            const val = game.cells[r][c];
            const x = offset + @as(i32, @intCast(c)) * cellSize;
            const y = offset + @as(i32, @intCast(r)) * cellSize;

            if (val != 0) {
                const is_fixed = (game.initial_cells[r][c] != 0);
                const col = if (is_fixed) ray.Color.black else if (game.checkInput(r, c, val)) ray.Color.dark_blue else ray.Color.red;
                ray.drawText(ray.textFormat("%d", .{val}), x + 22, y + 15, 32, col);
            } else {
                for (1..10) |n| {
                    if (game.notes[r][c][n]) {
                        const nx = x + 7 + @as(i32, @intCast((n - 1) % 3)) * 18;
                        const ny = y + 5 + @as(i32, @intCast((n - 1) / 3)) * 18;
                        const noteColor = if (currentSelectedNum != 0 and n == currentSelectedNum) ray.Color.black else ray.Color.gray;
                        ray.drawText(ray.textFormat("%d", .{n}), nx, ny, 12, noteColor);
                    }
                }
            }
        }
    }
}

fn clearRelatedNotes(game: *Sudoku, row: usize, col: usize, val: u8) void {
    for (0..9) |i| {
        game.notes[row][i][val] = false;
        game.notes[i][col][val] = false;
    }
    const startRow = (row / 3) * 3;
    const startCol = (col / 3) * 3;
    for (0..3) |r| {
        for (0..3) |c| game.notes[startRow + r][startCol + c][val] = false;
    }
}
