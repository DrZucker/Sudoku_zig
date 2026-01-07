const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const ray = @import("raylib");
const CsvStorage = @import("csv_storage.zig").CsvStorage;
const Storage = @import("storage.zig").Storage;

const GameState = enum { Menu, DifficultySelect, Playing, Settings, Win, GameOver };

pub fn main() !void {
    const screenWidth = 600;
    const screenHeight = 800;
    ray.initWindow(screenWidth, screenHeight, "Zig Sudoku Pro");
    defer ray.closeWindow();
    ray.setTargetFPS(60);

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // --- STORAGE SETUP ---
    var csv_store = CsvStorage.init(allocator, "http://localhost:8000");

    var game = Sudoku.init(allocator);
    defer game.deinit();

    var currentState = GameState.Menu;
    var noteMode = false;
    var highlightScope = true;
    var highlightSameNumbers = true;
    var selectedRow: usize = 0;
    var selectedCol: usize = 0;

    var maxLives: i32 = 3;
    var currentLives: i32 = 3;

    while (!ray.windowShouldClose()) {
        const mousePos = ray.getMousePosition();
        const clicked = ray.isMouseButtonPressed(.left);

        ray.beginDrawing();
        ray.clearBackground(ray.Color.ray_white);

        // --- ZENTRIERUNGS-LOGIK ---
        const cellSize = 60;
        const gridWidth = cellSize * 9;
        const offsetX = (screenWidth - gridWidth) / 2; // Horizontal zentrieren
        const offsetY = 120; // Genug Platz für HUD oben

        switch (currentState) {
            .Menu => {
                ray.drawText("SUDOKU", 180, 100, 60, ray.Color.black);
                if (drawButton("Neues Spiel", 200, 250, 200, 50, mousePos, clicked)) {
                    currentState = .DifficultySelect;
                }
                if (drawButton("Einstellungen", 200, 320, 200, 50, mousePos, clicked)) currentState = .Settings;
            },

            .DifficultySelect => {
                ray.drawText("Schwierigkeit", 180, 80, 35, ray.Color.black);
                const diffs = [_][:0]const u8{ "Beginner", "Leicht", "Medium", "Schwer", "Experte" };
                const internal_names = [_][]const u8{ "beginner", "easy", "medium", "hard", "expert" };
                const holes = [_]u8{ 20, 35, 45, 50, 55 };

                for (diffs, holes, internal_names, 0..) |name, h, internal_id, i| {
                    if (drawButton(name, 200, 180 + @as(i32, @intCast(i)) * 65, 200, 45, mousePos, clicked)) {

                        // Erst versuchen vom Server zu laden
                        if (csv_store.fetchSudoku(internal_id)) |maybe_sudoku| {
                            if (maybe_sudoku) |s| {
                                game.deinit();
                                game = s;
                            } else {
                                // Nicht auf Server -> generieren & speichern
                                try game.generate(h);
                                const storage_api = csv_store.storage();
                                try storage_api.save(&game);
                            }
                        } else |err| {
                            std.debug.print("Server-Laden fehlgeschlagen: {}. Generiere lokal...\n", .{err});
                            try game.generate(h);
                        }

                        currentLives = if (maxLives == 0) 999 else maxLives;
                        currentState = .Playing;
                    }
                }
                if (drawButton("Zurück", 200, 550, 200, 45, mousePos, clicked)) currentState = .Menu;
            },

            .Settings => {
                ray.drawText("Einstellungen", 180, 80, 40, ray.Color.black);
                if (drawButton(if (highlightScope) "Fadenkreuz: AN" else "Fadenkreuz: AUS", 150, 180, 300, 45, mousePos, clicked)) highlightScope = !highlightScope;
                if (drawButton(if (highlightSameNumbers) "Zahlen Highlight: AN" else "Zahlen Highlight: AUS", 150, 240, 300, 45, mousePos, clicked)) highlightSameNumbers = !highlightSameNumbers;

                const livesText = if (maxLives == 0) "Leben: Unendlich" else ray.textFormat("Leben: %d", .{maxLives});
                const textWidth = ray.measureText(livesText, 25);
                ray.drawText(livesText, @divTrunc(screenWidth - textWidth, 2), 320, 25, ray.Color.black);

                if (drawButton("-", 100, 315, 40, 40, mousePos, clicked)) maxLives = if (maxLives > 0) maxLives - 1 else 9;
                if (drawButton("+", 460, 315, 40, 40, mousePos, clicked)) maxLives = if (maxLives < 9) maxLives + 1 else 0;

                if (drawButton("Hauptmenü", 200, 500, 200, 50, mousePos, clicked)) currentState = .Menu;
            },

            .Playing => {
                if (drawButton("Menü", 15, 15, 80, 35, mousePos, clicked)) currentState = .Menu;

                const lText = if (maxLives == 0) "Leben: Unendlich" else ray.textFormat("Leben: %d", .{currentLives});
                const lWidth = ray.measureText(lText, 20);
                ray.drawText(lText, screenWidth - lWidth - 20, 25, 20, if (currentLives <= 1 and maxLives != 0) ray.Color.red else ray.Color.black);

                const mText = if (noteMode) "MODUS: NOTIZEN" else "MODUS: ZAHLEN";
                const mColor = if (noteMode) ray.Color.orange else ray.Color.blue;
                ray.drawText(mText, @divTrunc(screenWidth - ray.measureText(mText, 20), 2), 80, 20, mColor);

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
                            if (game.cells[selectedRow][selectedCol] != val) {
                                if (!game.checkInput(selectedRow, selectedCol, val)) {
                                    if (maxLives > 0) currentLives -= 1;
                                    if (currentLives <= 0 and maxLives > 0) currentState = .GameOver;
                                }
                                game.setCell(selectedRow, selectedCol, val);
                                clearRelatedNotes(&game, selectedRow, selectedCol, val);
                                if (game.isFinished()) currentState = .Win;
                            }
                        }
                    }
                    if (ray.isKeyPressed(.backspace)) game.setCell(selectedRow, selectedCol, 0);
                }

                drawBackgroundEffects(&game, offsetX, offsetY, cellSize, selectedRow, selectedCol, highlightScope, highlightSameNumbers);
                drawGrid(offsetX, offsetY, cellSize);
                drawNumbersAndNotes(&game, offsetX, offsetY, cellSize, selectedRow, selectedCol);

                const selX = @as(f32, @floatFromInt(offsetX + @as(i32, @intCast(selectedCol)) * cellSize));
                const selY = @as(f32, @floatFromInt(offsetY + @as(i32, @intCast(selectedRow)) * cellSize));
                ray.drawRectangleLinesEx(.{ .x = selX, .y = selY, .width = cellSize, .height = cellSize }, 3, ray.Color.blue);

                if (drawButton("Hilfe", 225, 710, 150, 40, mousePos, clicked)) {
                    const sol = game.solution[selectedRow][selectedCol];
                    game.setCell(selectedRow, selectedCol, sol);
                    clearRelatedNotes(&game, selectedRow, selectedCol, sol);
                    if (game.isFinished()) currentState = .Win;
                }
            },

            .Win => {
                ray.drawText("GEWONNEN!", 140, 250, 60, ray.Color.green);
                if (drawButton("Hauptmenü", 200, 450, 200, 50, mousePos, clicked)) currentState = .Menu;
            },

            .GameOver => {
                ray.drawText("GAME OVER", 140, 250, 60, ray.Color.red);
                if (drawButton("Hauptmenü", 200, 450, 200, 50, mousePos, clicked)) currentState = .Menu;
            },
        }
        ray.endDrawing();
    }
}

// --- Hilfsfunktionen für Zeichnung ---

fn drawGrid(offX: i32, offY: i32, cellSize: i32) void {
    for (0..10) |i| {
        const thickness: f32 = if (i % 3 == 0) 3.0 else 1.0;
        const posI = @as(i32, @intCast(i)) * cellSize;
        ray.drawLineEx(.{ .x = @as(f32, @floatFromInt(offX + posI)), .y = @as(f32, @floatFromInt(offY)) }, .{ .x = @as(f32, @floatFromInt(offX + posI)), .y = @as(f32, @floatFromInt(offY + 9 * cellSize)) }, thickness, ray.Color.black);
        ray.drawLineEx(.{ .x = @as(f32, @floatFromInt(offX)), .y = @as(f32, @floatFromInt(offY + posI)) }, .{ .x = @as(f32, @floatFromInt(offX + 9 * cellSize)), .y = @as(f32, @floatFromInt(offY + posI)) }, thickness, ray.Color.black);
    }
}

fn drawBackgroundEffects(game: *Sudoku, offX: i32, offY: i32, cellSize: i32, selectedRow: usize, selectedCol: usize, highlightScope: bool, highlightSameNumbers: bool) void {
    const currentNum = game.cells[selectedRow][selectedCol];
    for (0..9) |r| {
        for (0..9) |c| {
            const cellX = @as(f32, @floatFromInt(offX + @as(i32, @intCast(c)) * cellSize));
            const cellY = @as(f32, @floatFromInt(offY + @as(i32, @intCast(r)) * cellSize));
            if (highlightScope and (r == selectedRow or c == selectedCol)) ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = 60, .height = 60 }, ray.getColor(0xDCDCDCFF));
            if (highlightSameNumbers and currentNum != 0 and game.cells[r][c] == currentNum) ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = 60, .height = 60 }, ray.getColor(0xBFBFBFFF));
        }
    }
}

fn drawNumbersAndNotes(game: *Sudoku, offX: i32, offY: i32, cellSize: i32, selectedRow: usize, selectedCol: usize) void {
    const currentSelectedNum = game.cells[selectedRow][selectedCol];
    for (0..9) |r| {
        for (0..9) |c| {
            const val = game.cells[r][c];
            const x = offX + @as(i32, @intCast(c)) * cellSize;
            const y = offY + @as(i32, @intCast(r)) * cellSize;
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
