const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const ray = @import("raylib");
const CsvStorage = @import("csv_storage.zig").CsvStorage;
const Storage = @import("storage.zig").Storage;

const GameState = enum { Menu, DifficultySelect, Playing, Settings, Win, GameOver };

pub fn main() !void {
    const screenWidth = 800;
    const screenHeight = 900;
    ray.initWindow(screenWidth, screenHeight, "Zig Sudoku Pro - XXL Edition");
    defer ray.closeWindow();
    ray.setTargetFPS(60);

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // WICHTIG: 127.0.0.1 ist oft zuverlässiger als localhost
    var csv_store = CsvStorage.init(allocator, "http://127.0.0.1:8000");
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

        const cellSize = 80;
        const gridWidth = cellSize * 9;
        const offsetX = (screenWidth - gridWidth) / 2;
        const offsetY = 110; 

        switch (currentState) {
            .Menu => {
                const title = "SUDOKU";
                ray.drawText(title, @divTrunc(screenWidth - ray.measureText(title, 100), 2), 150, 100, ray.Color.black);
                if (drawButton("Neues Spiel", 250, 400, 300, 75, mousePos, clicked)) currentState = .DifficultySelect;
                if (drawButton("Einstellungen", 250, 500, 300, 75, mousePos, clicked)) currentState = .Settings;
            },

            .DifficultySelect => {
                const title = "Schwierigkeit";
                ray.drawText(title, @divTrunc(screenWidth - ray.measureText(title, 50), 2), 70, 50, ray.Color.black);
                const diffs = [_][:0]const u8{ "Beginner", "Leicht", "Medium", "Schwer", "Experte" };
                const internal_names = [_][]const u8{ "beginner", "easy", "medium", "hard", "expert" };
                const holes = [_]u8{ 20, 35, 45, 50, 55 };

                for (diffs, holes, internal_names, 0..) |name, h, internal_id, i| {
                    if (drawButton(name, 250, 180 + @as(i32, @intCast(i)) * 90, 300, 70, mousePos, clicked)) {
                        if (csv_store.fetchSudoku(internal_id)) |maybe_sudoku| {
                            if (maybe_sudoku) |s| {
                                game.deinit();
                                game = s;
                            } else {
                                try game.generate(h);
                                const storage_api = csv_store.storage();
                                try storage_api.save(&game);
                            }
                        } else |_| {
                            try game.generate(h);
                        }
                        currentLives = if (maxLives == 0) 999 else maxLives;
                        currentState = .Playing;
                    }
                }
                if (drawButton("Zurück", 250, 730, 300, 70, mousePos, clicked)) currentState = .Menu;
            },

            .Settings => {
                const sTitle = "Einstellungen";
                ray.drawText(sTitle, @divTrunc(screenWidth - ray.measureText(sTitle, 55), 2), 80, 55, ray.Color.black);

                if (drawButton(if (highlightScope) "Fadenkreuz: AN" else "Fadenkreuz: AUS", 200, 250, 400, 70, mousePos, clicked)) highlightScope = !highlightScope;
                if (drawButton(if (highlightSameNumbers) "Zahlen Highlight: AN" else "Zahlen Highlight: AUS", 200, 340, 400, 70, mousePos, clicked)) highlightSameNumbers = !highlightSameNumbers;

                const livesLabel = if (maxLives == 0) "Leben: Unendlich" else ray.textFormat("Leben: %d", .{maxLives});
                ray.drawText(livesLabel, @divTrunc(screenWidth - ray.measureText(livesLabel, 40), 2), 485, 40, ray.Color.black);

                if (drawButton("-", 150, 475, 65, 65, mousePos, clicked)) maxLives = if (maxLives > 0) maxLives - 1 else 9;
                if (drawButton("+", 585, 475, 65, 65, mousePos, clicked)) maxLives = if (maxLives < 9) maxLives + 1 else 0;

                if (drawButton("Hauptmenü", 250, 650, 300, 75, mousePos, clicked)) currentState = .Menu;
            },

            .Playing => {
                if (drawButton("Menü", 20, 20, 130, 55, mousePos, clicked)) currentState = .Menu;

                const lText = if (maxLives == 0) "Leben: Unendlich" else ray.textFormat("Leben: %d", .{currentLives});
                ray.drawText(lText, screenWidth - ray.measureText(lText, 35) - 30, 35, 35, if (currentLives <= 1 and maxLives != 0) ray.Color.red else ray.Color.black);

                const mText = if (noteMode) "MODUS: NOTIZEN" else "MODUS: ZAHLEN";
                const mColor = if (noteMode) ray.Color.orange else ray.Color.blue;
                ray.drawText(mText, @divTrunc(screenWidth - ray.measureText(mText, 30), 2), 70, 30, mColor);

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
                ray.drawRectangleLinesEx(.{ .x = selX, .y = selY, .width = cellSize, .height = cellSize }, 5, ray.Color.blue);

                // --- HILFE BUTTON LOGIK ---
                if (drawButton("Hilfe", @divTrunc(screenWidth - 180, 2), 845, 180, 45, mousePos, clicked)) {
                    var current_buf: [81]u8 = undefined;
                    var sol_buf: [81]u8 = undefined;
                    
                    for (0..9) |r| {
                        for (0..9) |c| {
                            current_buf[r * 9 + c] = if (game.cells[r][c] == 0) '0' else game.cells[r][c] + '0';
                            sol_buf[r * 9 + c] = game.solution[r][c] + '0';
                        }
                    }

                    // Senden mit Fehler-Ausgabe
                    csv_store.shareSession("admin", "123", &current_buf, &sol_buf) catch |err| {
                        std.debug.print("\n[ZIG FEHLER] shareSession schlug fehl: {any}\n", .{err});
                    };

                    const argv = [_][]const u8{ "cmd", "/c", "start", "http://localhost:8080" };
                    var child = std.process.Child.init(&argv, allocator);
                    _ = child.spawn() catch |err| {
                        std.debug.print("Browser Fehler: {any}\n", .{err});
                    };
                }
            },

            .Win => {
                ray.drawText("GEWONNEN!", @divTrunc(screenWidth - ray.measureText("GEWONNEN!", 70), 2), 350, 70, ray.Color.green);
                if (drawButton("Hauptmenü", 250, 500, 300, 70, mousePos, clicked)) currentState = .Menu;
            },

            .GameOver => {
                ray.drawText("GAME OVER", @divTrunc(screenWidth - ray.measureText("GAME OVER", 70), 2), 350, 70, ray.Color.red);
                if (drawButton("Hauptmenü", 250, 500, 300, 70, mousePos, clicked)) currentState = .Menu;
            },
        }
        ray.endDrawing();
    }
}

fn drawGrid(offX: i32, offY: i32, cellSize: i32) void {
    for (0..10) |i| {
        const thickness: f32 = if (i % 3 == 0) 5.0 else 2.0;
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
            const fSize = @as(f32, @floatFromInt(cellSize));
            if (highlightScope and (r == selectedRow or c == selectedCol)) ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = fSize, .height = fSize }, ray.getColor(0xF0F0F0FF));
            if (highlightSameNumbers and currentNum != 0 and game.cells[r][c] == currentNum) ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = fSize, .height = fSize }, ray.getColor(0xD6D6D6FF));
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
                const fontSize = 50;
                const textWidth = ray.measureText(ray.textFormat("%d", .{val}), fontSize);
                ray.drawText(ray.textFormat("%d", .{val}), x + @divTrunc(cellSize - textWidth, 2), y + @divTrunc(cellSize - fontSize, 2) + 2, fontSize, col);
            } else {
                for (1..10) |n| {
                    if (game.notes[r][c][n]) {
                        const nx = x + 12 + @as(i32, @intCast((n - 1) % 3)) * 23;
                        const ny = y + 8 + @as(i32, @intCast((n - 1) / 3)) * 23;
                        const noteColor = if (currentSelectedNum != 0 and n == currentSelectedNum) ray.Color.black else ray.Color.gray;
                        ray.drawText(ray.textFormat("%d", .{n}), nx, ny, 20, noteColor);
                    }
                }
            }
        }
    }
}

fn drawButton(text: [:0]const u8, x: i32, y: i32, w: i32, h: i32, mouse: ray.Vector2, clicked: bool) bool {
    const rect = ray.Rectangle{ .x = @as(f32, @floatFromInt(x)), .y = @as(f32, @floatFromInt(y)), .width = @as(f32, @floatFromInt(w)), .height = @as(f32, @floatFromInt(h)) };
    const hover = ray.checkCollisionPointRec(mouse, rect);
    const color = if (hover) ray.getColor(0xC0C0C0FF) else ray.getColor(0xE8E8E8FF);
    ray.drawRectangleRec(rect, color);
    ray.drawRectangleLinesEx(rect, 3, ray.Color.dark_gray);
    const fontSize = 30;
    const textLen = ray.measureText(text, fontSize);
    ray.drawText(text, x + @divTrunc(w - textLen, 2), y + @divTrunc(h - fontSize, 2), fontSize, ray.Color.black);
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