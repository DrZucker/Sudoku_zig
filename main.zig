const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const ray = @import("raylib");
const NetworkStorage = @import("network_storage.zig").NetworkStorage;

const GameState = enum { Login, Menu, DifficultySelect, Playing, Settings, Win, GameOver };
const AuthMode = enum { Login, Register };

fn openBrowser(url: []const u8) void {
    var child = std.process.Child.init(&[_][]const u8{ "cmd", "/c", "start", url }, std.heap.page_allocator);
    _ = child.spawn() catch {};
}

pub fn main() !void {
    const screenWidth = 800;
    const screenHeight = 1000;
    ray.initWindow(screenWidth, screenHeight, "Zig Sudoku Pro - Final Production");
    defer ray.closeWindow();
    ray.setTargetFPS(60);

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var networkStorage = NetworkStorage.init(allocator, "http://127.0.0.1:8000");
    var game = Sudoku.init(allocator);
    defer game.deinit();

    var currentState = GameState.Login;
    var currentAuthMode = AuthMode.Login;
    var usernameInput = [_:0]u8{0} ** 32;
    var usernameLen: usize = 0;
    var passwordInput = [_:0]u8{0} ** 32;
    var passwordLen: usize = 0;
    var activeField: u8 = 0;

    var loggedInUser: []u8 = try allocator.dupe(u8, "Gast");
    defer allocator.free(loggedInUser);

    var loggedInUserId: i32 = -1;
    var authMessage: ?[:0]const u8 = null;
    const messageColor: ray.Color = ray.Color.red;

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

        if (currentState == .Login) {
            var key = ray.getCharPressed();
            while (key > 0) {
                if (key >= 32 and key <= 125) {
                    if (activeField == 0 and usernameLen < 31) {
                        usernameInput[usernameLen] = @as(u8, @intCast(key));
                        usernameLen += 1;
                        usernameInput[usernameLen] = 0;
                    } else if (activeField == 1 and passwordLen < 31) {
                        passwordInput[passwordLen] = @as(u8, @intCast(key));
                        passwordLen += 1;
                        passwordInput[passwordLen] = 0;
                    }
                }
                key = ray.getCharPressed();
            }
            if (ray.isKeyPressed(.backspace)) {
                if (activeField == 0 and usernameLen > 0) {
                    usernameLen -= 1;
                    usernameInput[usernameLen] = 0;
                } else if (activeField == 1 and passwordLen > 0) {
                    passwordLen -= 1;
                    passwordInput[passwordLen] = 0;
                }
            }
            if (ray.isKeyPressed(.tab)) activeField = (activeField + 1) % 2;
        }

        ray.beginDrawing();
        ray.clearBackground(ray.Color.ray_white);

        switch (currentState) {
            .Login => {
                drawTextCentered(if (currentAuthMode == .Login) "ANMELDEN" else "REGISTRIEREN", 80, 50, ray.Color.black);
                if (authMessage) |msg| drawTextCentered(msg, 140, 25, messageColor);
                ray.drawText("Benutzername:", 250, 215, 20, ray.Color.dark_gray);
                const uCol = if (activeField == 0) ray.Color.blue else ray.Color.light_gray;
                ray.drawRectangleLinesEx(.{ .x = 250, .y = 240, .width = 300, .height = 50 }, 3, uCol);
                ray.drawText(&usernameInput, 260, 250, 30, ray.Color.black);
                ray.drawText("Passwort:", 250, 325, 20, ray.Color.dark_gray);
                const pCol = if (activeField == 1) ray.Color.blue else ray.Color.light_gray;
                ray.drawRectangleLinesEx(.{ .x = 250, .y = 350, .width = 300, .height = 50 }, 3, pCol);
                var stars = [_:0]u8{'*'} ** 32;
                stars[passwordLen] = 0;
                if (passwordLen > 0) ray.drawText(&stars, 260, 360, 30, ray.Color.black);
                if (drawButton("BESTÄTIGEN", 250, 460, 300, 70, mousePos, clicked) or ray.isKeyPressed(.enter)) {
                    const u = usernameInput[0..usernameLen];
                    const p = passwordInput[0..passwordLen];
                    if (currentAuthMode == .Login) {
                        if (performLogin(allocator, u, p)) |id| {
                            loggedInUserId = id;
                            allocator.free(loggedInUser);
                            loggedInUser = allocator.dupe(u8, u) catch try allocator.dupe(u8, "User");
                            currentState = .Menu;
                        } else |_| {
                            authMessage = "Login fehlgeschlagen!";
                        }
                    } else {
                        if (performRegister(allocator, u, p)) |_| {
                            authMessage = "Erfolgreich!";
                            currentAuthMode = .Login;
                        } else |_| {
                            authMessage = "Fehler!";
                        }
                    }
                }
                if (drawButton("MODUS WECHSELN", 250, 550, 300, 50, mousePos, clicked)) currentAuthMode = if (currentAuthMode == .Login) .Register else .Login;
            },
            .Menu => {
                drawTextCentered(ray.textFormat("Hallo, %s!", .{loggedInUser.ptr}), 100, 50, ray.Color.black);
                if (drawButton("START", 250, 300, 300, 80, mousePos, clicked)) currentState = .DifficultySelect;
                if (drawButton("OPTIONEN", 250, 410, 300, 80, mousePos, clicked)) currentState = .Settings;
                if (drawButton("LOGOUT", 250, 550, 300, 80, mousePos, clicked)) currentState = .Login;
            },
            .DifficultySelect => {
                drawTextCentered("SCHWIERIGKEIT WÄHLEN", 80, 45, ray.Color.black);
                const diff_names_api = [_][]const u8{ "beginner", "easy", "medium", "hard", "expert" };
                const diff_labels = [_][:0]const u8{ "Beginner", "Leicht", "Medium", "Schwer", "Experte" };
                const holes = [_]u8{ 20, 35, 45, 55, 57 };

                for (diff_labels, holes, 0..) |name, h, i| {
                    if (drawButton(name, 250, 180 + @as(i32, @intCast(i)) * 95, 300, 75, mousePos, clicked)) {
                        const api_name = diff_names_api[i];

                        // Versuche vom Server zu laden
                        if (networkStorage.fetchSudoku(api_name, loggedInUserId) catch null) |fetched| {
                            game.deinit();
                            game = fetched;
                        } else {
                            // Wenn leer, generiere und schicke an DB über Interface
                            game.generate(h) catch {};
                            var storage_interface = networkStorage.storage();
                            storage_interface.save(&game) catch |err| {
                                std.debug.print("Upload der Generierung fehlgeschlagen: {}\n", .{err});
                            };
                        }

                        currentLives = if (maxLives == 0) 999 else maxLives;
                        currentState = .Playing;
                    }
                }
            },
            .Settings => {
                drawTextCentered("EINSTELLUNGEN", 80, 60, ray.Color.black);
                if (drawButton(if (highlightScope) "HILFSLINIEN: AN" else "HILFSLINIEN: AUS", 150, 200, 500, 80, mousePos, clicked)) highlightScope = !highlightScope;
                if (drawButton(if (highlightSameNumbers) "ZAHLEN-HIGHLIGHT: AN" else "ZAHLEN-HIGHLIGHT: AUS", 150, 300, 500, 80, mousePos, clicked)) highlightSameNumbers = !highlightSameNumbers;
                const livesText = if (maxLives == 0) "Leben: INF" else ray.textFormat("Leben: %d", .{maxLives});
                if (drawButton("-", 150, 450, 80, 80, mousePos, clicked)) {
                    if (maxLives > 1) maxLives -= 1;
                }
                drawTextCentered(livesText, 475, 40, ray.Color.black);
                if (drawButton("+", 570, 450, 80, 80, mousePos, clicked)) {
                    if (maxLives < 9) maxLives += 1;
                }
                if (drawButton("UNENDLICH", 250, 560, 300, 60, mousePos, clicked)) {
                    maxLives = 0;
                }
                if (drawButton("ZURÜCK", 250, 720, 300, 80, mousePos, clicked)) currentState = .Menu;
            },
            .Playing => {
                if (drawButton("MENÜ", 20, 20, 120, 50, mousePos, clicked)) currentState = .Menu;
                const livesDisp = if (maxLives == 0) "Leben: INF" else ray.textFormat("Leben: %d", .{currentLives});
                ray.drawText(livesDisp, 600, 30, 35, if (currentLives <= 1 and maxLives != 0) ray.Color.red else ray.Color.black);

                if (ray.isKeyPressed(.space)) noteMode = !noteMode;
                if (ray.isKeyPressed(.right) and selectedCol < 8) selectedCol += 1;
                if (ray.isKeyPressed(.left) and selectedCol > 0) selectedCol -= 1;
                if (ray.isKeyPressed(.down) and selectedRow < 8) selectedRow += 1;
                if (ray.isKeyPressed(.up) and selectedRow > 0) selectedRow -= 1;

                const key = ray.getKeyPressed();
                const key_val = @intFromEnum(key);
                if (game.initial_cells[selectedRow][selectedCol] == 0) {
                    if (key_val >= @intFromEnum(ray.KeyboardKey.one) and key_val <= @intFromEnum(ray.KeyboardKey.nine)) {
                        const val = @as(u8, @intCast(key_val - @intFromEnum(ray.KeyboardKey.one) + 1));
                        if (noteMode) {
                            game.notes[selectedRow][selectedCol][val] = !game.notes[selectedRow][selectedCol][val];
                        } else {
                            game.setCell(selectedRow, selectedCol, val);

                            if (game.checkInput(selectedRow, selectedCol, val)) {
                                for (0..9) |i| {
                                    game.notes[selectedRow][i][val] = false;
                                    game.notes[i][selectedCol][val] = false;
                                }
                                const bR = (selectedRow / 3) * 3;
                                const bC = (selectedCol / 3) * 3;
                                for (0..3) |r| {
                                    for (0..3) |c| {
                                        game.notes[bR + r][bC + c][val] = false;
                                    }
                                }
                            } else {
                                if (maxLives > 0) currentLives -= 1;
                                if (currentLives <= 0) currentState = .GameOver;
                            }

                            if (game.isFinished()) {
                                // Markiere als erledigt
                                networkStorage.markAsComplete(loggedInUserId, game.id) catch {};
                                currentState = .Win;
                            }
                        }
                    }
                    if (ray.isKeyPressed(.backspace)) game.setCell(selectedRow, selectedCol, 0);
                }

                const gridY = 100;
                const cellSize = 80;
                drawBackgroundEffects(&game, 40, gridY, cellSize, selectedRow, selectedCol, highlightScope, highlightSameNumbers);
                drawGrid(40, gridY, cellSize);
                drawNumbersAndNotes(&game, 40, gridY, cellSize);

                const uiStartY = gridY + (9 * cellSize) + 40;
                const mLabel = if (noteMode) "MODUS: [NOTIZEN]" else "MODUS: [ZAHLEN]";
                drawTextCentered(mLabel, uiStartY, 35, if (noteMode) ray.Color.orange else ray.Color.blue);

                if (drawButton("HILFE", 250, uiStartY + 60, 300, 50, mousePos, clicked)) {
                    openBrowser("http://localhost:8080/");
                    var cb: [81]u8 = undefined;
                    var sb: [81]u8 = undefined;
                    for (0..9) |r| {
                        for (0..9) |c| {
                            cb[r * 9 + c] = if (game.cells[r][c] == 0) '0' else game.cells[r][c] + '0';
                            sb[r * 9 + c] = game.solution[r][c] + '0';
                        }
                    }
                    networkStorage.shareSession(loggedInUserId, loggedInUser, &cb, &sb) catch {};
                }
            },
            else => {
                drawTextCentered(if (currentState == .Win) "SIEG!" else "GAME OVER", 400, 70, if (currentState == .Win) ray.Color.green else ray.Color.red);
                if (drawButton("ZUM MENÜ", 250, 550, 300, 80, mousePos, clicked)) currentState = .Menu;
            },
        }
        ray.endDrawing();
    }
}

// --- HELFER FUNKTIONEN ---

fn drawGrid(offX: i32, offY: i32, cellSize: i32) void {
    for (0..10) |i| {
        const thickness: f32 = if (i % 3 == 0) 4.0 else 1.5;
        const pos = @as(f32, @floatFromInt(@as(i32, @intCast(i)) * cellSize));
        ray.drawLineEx(.{ .x = @as(f32, @floatFromInt(offX)) + pos, .y = @as(f32, @floatFromInt(offY)) }, .{ .x = @as(f32, @floatFromInt(offX)) + pos, .y = @as(f32, @floatFromInt(offY + 9 * cellSize)) }, thickness, ray.Color.black);
        ray.drawLineEx(.{ .x = @as(f32, @floatFromInt(offX)), .y = @as(f32, @floatFromInt(offY)) + pos }, .{ .x = @as(f32, @floatFromInt(offX + 9 * cellSize)), .y = @as(f32, @floatFromInt(offY)) + pos }, thickness, ray.Color.black);
    }
}

fn drawBackgroundEffects(game: *Sudoku, offX: i32, offY: i32, cellSize: i32, sR: usize, sC: usize, scope: bool, same: bool) void {
    const curVal = game.cells[sR][sC];
    const startRow = (sR / 3) * 3;
    const startCol = (sC / 3) * 3;
    for (0..9) |r| {
        for (0..9) |c| {
            const rect = ray.Rectangle{ .x = @floatFromInt(offX + @as(i32, @intCast(c)) * cellSize), .y = @floatFromInt(offY + @as(i32, @intCast(r)) * cellSize), .width = @floatFromInt(cellSize), .height = @floatFromInt(cellSize) };
            if (scope and (r == sR or c == sC or (r >= startRow and r < startRow + 3 and c >= startCol and c < startCol + 3))) {
                ray.drawRectangleRec(rect, ray.getColor(0xD0D0D0FF));
            }
            if (same and curVal != 0 and game.cells[r][c] == curVal) {
                ray.drawRectangleRec(rect, ray.getColor(0xA0A0A0FF));
            }
            if (r == sR and c == sC) {
                ray.drawRectangleLinesEx(rect, 4, ray.Color.blue);
            }
        }
    }
}

fn drawNumbersAndNotes(game: *Sudoku, offX: i32, offY: i32, cS: i32) void {
    for (0..9) |r| {
        for (0..9) |c| {
            const v = game.cells[r][c];
            const x = offX + @as(i32, @intCast(c)) * cS;
            const y = offY + @as(i32, @intCast(r)) * cS;
            if (v != 0) {
                var col = ray.Color.black;
                if (game.initial_cells[r][c] == 0) {
                    if (v == game.solution[r][c]) col = ray.Color.dark_blue else col = ray.Color.red;
                }
                ray.drawText(ray.textFormat("%d", .{v}), x + 25, y + 15, 55, col);
            } else {
                for (1..10) |n| {
                    if (game.notes[r][c][n]) {
                        const nx = x + 8 + @as(i32, @intCast((n - 1) % 3)) * 24;
                        const ny = y + 5 + @as(i32, @intCast((n - 1) / 3)) * 24;
                        ray.drawText(ray.textFormat("%d", .{n}), nx, ny, 20, ray.Color.dark_gray);
                    }
                }
            }
        }
    }
}

fn drawButton(text: [:0]const u8, x: i32, y: i32, w: i32, h: i32, mouse: ray.Vector2, clicked: bool) bool {
    const rect = ray.Rectangle{ .x = @floatFromInt(x), .y = @floatFromInt(y), .width = @floatFromInt(w), .height = @floatFromInt(h) };
    const hover = ray.checkCollisionPointRec(mouse, rect);
    ray.drawRectangleRec(rect, if (hover) ray.getColor(0xC0C0C0FF) else ray.getColor(0xE0E0E0FF));
    ray.drawRectangleLinesEx(rect, 2, ray.Color.black);
    const size = 25;
    const tw = ray.measureText(text, size);
    ray.drawText(text, x + @divTrunc(w - tw, 2), y + @divTrunc(h - size, 2), size, ray.Color.black);
    return hover and clicked;
}

fn drawTextCentered(text: [:0]const u8, y: i32, size: i32, col: ray.Color) void {
    const w = ray.measureText(text, size);
    ray.drawText(text, @divTrunc(800 - w, 2), y, size, col);
}

fn performLogin(a: std.mem.Allocator, u: []const u8, p: []const u8) !i32 {
    var client = std.http.Client{ .allocator = a };
    defer client.deinit();
    const uri = try std.Uri.parse("http://127.0.0.1:8000/login");
    const payload = try std.json.stringifyAlloc(a, .{ .username = u, .password = p }, .{});
    defer a.free(payload);
    var h_buf: [4096]u8 = undefined;
    var req = try client.open(.POST, uri, .{ .server_header_buffer = &h_buf });
    defer req.deinit();
    req.transfer_encoding = .{ .content_length = payload.len };
    try req.send();
    try req.writeAll(payload);
    try req.finish();
    try req.wait();
    if (req.response.status != .ok) return error.Fail;
    const body = try req.reader().readAllAlloc(a, 4096);
    defer a.free(body);
    const parsed = try std.json.parseFromSlice(struct { user_id: i32 }, a, body, .{ .ignore_unknown_fields = true });
    defer parsed.deinit();
    return parsed.value.user_id;
}

fn performRegister(a: std.mem.Allocator, u: []const u8, p: []const u8) !void {
    var client = std.http.Client{ .allocator = a };
    defer client.deinit();
    const uri = try std.Uri.parse("http://127.0.0.1:8000/register");
    const payload = try std.json.stringifyAlloc(a, .{ .username = u, .password = p }, .{});
    defer a.free(payload);
    var h_buf: [4096]u8 = undefined;
    var req = try client.open(.POST, uri, .{ .server_header_buffer = &h_buf });
    defer req.deinit();
    req.transfer_encoding = .{ .content_length = payload.len };
    try req.send();
    try req.writeAll(payload);
    try req.finish();
    try req.wait();
}
