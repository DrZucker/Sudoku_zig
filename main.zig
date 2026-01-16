const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const ray = @import("raylib");
const CsvStorage = @import("csv_storage.zig").CsvStorage;

const GameState = enum { Login, Menu, DifficultySelect, Playing, Settings, Win, GameOver };

pub fn main() !void {
    const screenWidth = 800;
    const screenHeight = 900;
    ray.initWindow(screenWidth, screenHeight, "Zig Sudoku Pro - SQL Edition");
    defer ray.closeWindow();
    ray.setTargetFPS(60);

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var csv_store = CsvStorage.init(allocator, "http://127.0.0.1:8000");
    var game = Sudoku.init(allocator);
    defer game.deinit();

    // --- ZUSTANDSVARIABLEN ---
    var currentState = GameState.Login;
    var loggedInUser: []const u8 = "";
    var loggedInUserId: i32 = -1;
    var loginError: ?[:0]const u8 = null;

    var noteMode = false;
    var highlightScope = true;
    var highlightSameNumbers = true;
    var selectedRow: usize = 0;
    var selectedCol: usize = 0;
    var maxLives: i32 = 3;
    var currentLives: i32 = 3;
    var currentSudokuId: i32 = -1;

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
            .Login => {
                const title = "SUDOKU LOGIN";
                ray.drawText(title, @divTrunc(screenWidth - ray.measureText(title, 50), 2), 150, 50, ray.Color.black);

                if (loginError) |err| {
                    ray.drawText(err, @divTrunc(screenWidth - ray.measureText(err, 20), 2), 220, 20, ray.Color.red);
                }

                if (drawButton("Als Alex einloggen", 250, 350, 300, 70, mousePos, clicked)) {
                    if (performLogin(allocator, "Alex", "123")) |id| {
                        loggedInUserId = id;
                        loggedInUser = "Alex";
                        currentState = .Menu;
                    } else |_| {
                        _ = performRegister(allocator, "Alex", "123") catch {};
                        loginError = "Account erstellt! Bitte erneut klicken.";
                    }
                }

                if (drawButton("Als Admin einloggen", 250, 450, 300, 70, mousePos, clicked)) {
                    if (performLogin(allocator, "admin", "123")) |id| {
                        loggedInUserId = id;
                        loggedInUser = "admin";
                        currentState = .Menu;
                    } else |_| {
                        loginError = "Login fehlgeschlagen.";
                    }
                }
            },

            .Menu => {
                const title = ray.textFormat("Hallo, %s!", .{loggedInUser.ptr});
                ray.drawText(title, @divTrunc(screenWidth - ray.measureText(title, 40), 2), 100, 40, ray.Color.dark_gray);
                
                if (drawButton("Neues Spiel", 250, 300, 300, 75, mousePos, clicked)) currentState = .DifficultySelect;
                if (drawButton("Einstellungen", 250, 400, 300, 75, mousePos, clicked)) currentState = .Settings;
                if (drawButton("Logout", 250, 550, 300, 75, mousePos, clicked)) {
                    loggedInUserId = -1;
                    loggedInUser = "";
                    currentState = .Login;
                }
            },

            .DifficultySelect => {
                const title = "Schwierigkeit";
                ray.drawText(title, @divTrunc(screenWidth - ray.measureText(title, 50), 2), 70, 50, ray.Color.black);
                const diffs = [_][:0]const u8{ "Beginner", "Leicht", "Medium", "Schwer", "Experte" };
                const internal_names = [_][]const u8{ "beginner", "easy", "medium", "hard", "expert" };
                const holes = [_]u8{ 20, 35, 45, 50, 55 };

                for (diffs, holes, internal_names, 0..) |name, h, i_name, i| {
                    if (drawButton(name, 250, 180 + @as(i32, @intCast(i)) * 90, 300, 70, mousePos, clicked)) {
                        // 1. Laden versuchen
                        if (csv_store.fetchSudoku(i_name, loggedInUserId)) |maybe_s| {
                            if (maybe_s) |s| {
                                game.deinit();
                                game = s;
                                currentSudokuId = s.id;
                            } else {
                                // 2. Generieren wenn 404 (Kein ungelöstes Sudoku in DB)
                                try game.generate(h);
                                // 3. Speichern über Interface
                                try csv_store.storage().save(&game); 
                                
                                // 4. Neu laden um die vom Server generierte ID zu erhalten
                                if (try csv_store.fetchSudoku(i_name, loggedInUserId)) |new_s| {
                                    game.deinit();
                                    game = new_s;
                                    currentSudokuId = new_s.id;
                                }
                            }
                        } else |err| {
                            std.debug.print("Fehler beim Laden: {}\n", .{err});
                            try game.generate(h);
                            currentSudokuId = -1;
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
                                game.setCell(selectedRow, selectedCol, val);
                                
                                if (!game.checkInput(selectedRow, selectedCol, val)) {
                                    if (maxLives > 0) currentLives -= 1;
                                    if (currentLives <= 0 and maxLives > 0) currentState = .GameOver;
                                }
                                
                                if (game.isFinished()) {
                                    if (currentSudokuId != -1) {
                                        csv_store.markAsComplete(loggedInUserId, currentSudokuId) catch {};
                                    }
                                    currentState = .Win;
                                }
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

                if (drawButton("Hilfe", @divTrunc(screenWidth - 180, 2), 845, 180, 45, mousePos, clicked)) {
                    var cb: [81]u8 = undefined;
                    var sb: [81]u8 = undefined;
                    for (0..9) |r| {
                        for (0..9) |c| {
                            cb[r * 9 + c] = if (game.cells[r][c] == 0) '0' else game.cells[r][c] + '0';
                            sb[r * 9 + c] = game.solution[r][c] + '0';
                        }
                    }
                    csv_store.shareSession(loggedInUserId, loggedInUser, &cb, &sb) catch {};
                    _ = std.process.Child.run(.{ .allocator = allocator, .argv = &[_][]const u8{ "cmd", "/c", "start", "http://localhost:8080" } }) catch {};
                }
            },

            .Win => {
                ray.drawText("GEWONNEN!", @divTrunc(screenWidth - ray.measureText("GEWONNEN!", 70), 2), 350, 70, ray.Color.green);
                if (drawButton("Hauptmenü", 250, 500, 300, 70, mousePos, clicked)) {
                    currentSudokuId = -1;
                    currentState = .Menu;
                }
            },

            .GameOver => {
                ray.drawText("GAME OVER", @divTrunc(screenWidth - ray.measureText("GAME OVER", 70), 2), 350, 70, ray.Color.red);
                if (drawButton("Hauptmenü", 250, 500, 300, 70, mousePos, clicked)) {
                    currentSudokuId = -1;
                    currentState = .Menu;
                }
            },
        }
        ray.endDrawing();
    }
}

// --- HILFSFUNKTIONEN ---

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
    const startRow = (selectedRow / 3) * 3;
    const startCol = (selectedCol / 3) * 3;

    for (0..9) |r| {
        for (0..9) |c| {
            const cellX = @as(f32, @floatFromInt(offX + @as(i32, @intCast(c)) * cellSize));
            const cellY = @as(f32, @floatFromInt(offY + @as(i32, @intCast(r)) * cellSize));
            const fSize = @as(f32, @floatFromInt(cellSize));

            if (highlightScope) {
                if (r == selectedRow or c == selectedCol or (r >= startRow and r < startRow + 3 and c >= startCol and c < startCol + 3)) {
                    ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = fSize, .height = fSize }, ray.getColor(0xE8E8E8FF));
                }
            }
            if (highlightSameNumbers and currentNum != 0 and game.cells[r][c] == currentNum) {
                ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = fSize, .height = fSize }, ray.getColor(0xC0C0C0FF));
            }
            if (r == selectedRow and c == selectedCol) {
                ray.drawRectangleRec(.{ .x = cellX, .y = cellY, .width = fSize, .height = fSize }, ray.Color.ray_white);
            }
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
                const text = ray.textFormat("%d", .{val});
                ray.drawText(text, x + @divTrunc(cellSize - ray.measureText(text, fontSize), 2), y + @divTrunc(cellSize - fontSize, 2), fontSize, col);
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
    ray.drawText(text, x + @divTrunc(w - ray.measureText(text, fontSize), 2), y + @divTrunc(h - fontSize, 2), fontSize, ray.Color.black);
    return hover and clicked;
}

fn performLogin(allocator: std.mem.Allocator, user: []const u8, pass: []const u8) !i32 {
    var client = std.http.Client{ .allocator = allocator };
    defer client.deinit();
    const uri = try std.Uri.parse("http://127.0.0.1:8000/login");
    const payload = try std.json.stringifyAlloc(allocator, .{ .username = user, .password = pass }, .{});
    defer allocator.free(payload);
    var server_header_buffer: [4096]u8 = undefined;
    var req = try client.open(.POST, uri, .{ .server_header_buffer = &server_header_buffer });
    defer req.deinit();
    req.transfer_encoding = .{ .content_length = payload.len };
    try req.send();
    try req.writeAll(payload);
    try req.finish();
    try req.wait();
    if (req.response.status != .ok) return error.LoginFailed;
    const body = try req.reader().readAllAlloc(allocator, 4096);
    defer allocator.free(body);
    const parsed = try std.json.parseFromSlice(struct { user_id: i32 }, allocator, body, .{ .ignore_unknown_fields = true });
    defer parsed.deinit();
    return parsed.value.user_id;
}

fn performRegister(allocator: std.mem.Allocator, user: []const u8, pass: []const u8) !void {
    var client = std.http.Client{ .allocator = allocator };
    defer client.deinit();
    const uri = try std.Uri.parse("http://127.0.0.1:8000/register");
    const payload = try std.json.stringifyAlloc(allocator, .{ .username = user, .password = pass }, .{});
    defer allocator.free(payload);
    var server_header_buffer: [4096]u8 = undefined;
    var req = try client.open(.POST, uri, .{ .server_header_buffer = &server_header_buffer });
    defer req.deinit();
    req.transfer_encoding = .{ .content_length = payload.len };
    try req.send();
    try req.writeAll(payload);
    try req.finish();
    try req.wait();
}