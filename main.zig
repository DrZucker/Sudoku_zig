const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const ray = @import("raylib");
const NetworkStorage = @import("network_storage.zig").NetworkStorage;
const builtin = @import("builtin");

// Mögliche Zustände des Spiels
const GameState = enum { Login, Menu, DifficultySelect, Playing, Settings, Win, GameOver };
// Modus für das Anmeldefenster
const AuthMode = enum { Login, Register };

// Struktur für Daten, die vom Server kommen
const LoginResponse = struct {
    user_id: i32,
    username: ?[]const u8 = null,
    token: ?[]const u8 = null,
    last_sudoku_id: ?i32 = null,
    current_state: ?[]const u8 = null,
};

// Schreibt das Anmelde-Token in eine Datei
fn saveToken(token: []const u8) !void {
    const file = try std.fs.cwd().createFile("session.txt", .{});
    defer file.close();
    try file.writeAll(token);
}

// Liest das Token aus der Datei, falls vorhanden
fn loadToken(allocator: std.mem.Allocator) ?[]u8 {
    const file = std.fs.cwd().openFile("session.txt", .{}) catch return null;
    defer file.close();
    const size = (file.stat() catch return null).size;
    if (size == 0) return null;
    const buffer = allocator.alloc(u8, size) catch return null;
    const read = file.readAll(buffer) catch {
        allocator.free(buffer);
        return null;
    };
    return buffer[0..read];
}

// Löscht die Token-Datei beim Logout
fn deleteToken() void {
    std.fs.cwd().deleteFile("session.txt") catch {};
}

pub fn main() !void {
    // Fenster-Einstellungen
    const screenWidth = 800;
    const screenHeight = 1000;
    ray.initWindow(screenWidth, screenHeight, "Zig Sudoku");
    defer ray.closeWindow();
    ray.setTargetFPS(60);

    // Speicherverwaltung vorbereiten
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Netzwerk und Spiel-Logik initialisieren
    var networkStorage = NetworkStorage.init(allocator, "http://127.0.0.1:8000");
    var game = Sudoku.init(allocator);
    defer game.deinit();

    // Variablen für Benutzereingaben und Status
    var currentState = GameState.Login;
    var currentAuthMode = AuthMode.Login;
    var usernameInput = [_:0]u8{0} ** 32;
    var usernameLen: usize = 0;
    var passwordInput = [_:0]u8{0} ** 32;
    var passwordLen: usize = 0;
    var activeField: u8 = 0; // 0 = Username, 1 = Passwort

    // Standard-Benutzername
    var loggedInUser: []u8 = try allocator.dupe(u8, "Gast");
    defer allocator.free(loggedInUser);

    var loggedInUserId: i32 = -1;
    var savedSudokuId: ?i32 = null;
    var savedGrid: ?[]u8 = null;
    defer if (savedGrid) |g| allocator.free(g);

    var authMessage: ?[:0]const u8 = null;

    // Automatischer Login beim Programmstart
    if (loadToken(allocator)) |token| {
        defer allocator.free(token);
        if (performTokenLogin(allocator, token)) |res| {
            // Speicher der Serverantwort nach Gebrauch freigeben
            defer if (res.token) |t| allocator.free(t);
            defer if (res.username) |un| allocator.free(un);
            defer if (res.current_state) |cs| allocator.free(cs);

            loggedInUserId = res.user_id;
            savedSudokuId = res.last_sudoku_id;

            // Alten Spielstand wiederherstellen
            if (res.current_state) |cs| {
                if (savedGrid) |old| allocator.free(old);
                savedGrid = try allocator.dupe(u8, cs);
            }
            // Benutzernamen aktualisieren
            if (res.username) |un| {
                allocator.free(loggedInUser);
                loggedInUser = try allocator.dupe(u8, un);
            }
            currentState = .Menu;
        } else |_| {
            deleteToken(); // Bei Fehler Token löschen
        }
    }

    // Spiel-Einstellungen
    var noteMode = false;
    var highlightScope = true; // Zeigt Zeile/Spalte/Box
    var highlightSameNumbers = true; // Markiert gleiche Zahlen
    var selectedRow: usize = 0;
    var selectedCol: usize = 0;
    var maxLives: i32 = 3;
    var currentLives: i32 = 3;
    var showHelpTimer: f32 = 0;

    // Hauptschleife
    while (!ray.windowShouldClose()) {
        const mousePos = ray.getMousePosition();
        const clicked = ray.isMouseButtonPressed(.left);
        if (showHelpTimer > 0) showHelpTimer -= ray.getFrameTime();

        // Logik für die Texteingabe im Login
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
            // Löschen mit Backspace
            if (ray.isKeyPressed(.backspace)) {
                if (activeField == 0 and usernameLen > 0) {
                    usernameLen -= 1;
                    usernameInput[usernameLen] = 0;
                } else if (activeField == 1 and passwordLen > 0) {
                    passwordLen -= 1;
                    passwordInput[passwordLen] = 0;
                }
            }
            // Feld wechseln mit Tab
            if (ray.isKeyPressed(.tab)) activeField = (activeField + 1) % 2;
        }

        ray.beginDrawing();
        ray.clearBackground(ray.Color.ray_white);

        switch (currentState) {
            .Login => {
                drawTextCentered(if (currentAuthMode == .Login) "ANMELDEN" else "REGISTRIEREN", 80, 50, ray.Color.black);
                if (authMessage) |msg| drawTextCentered(msg, 140, 25, ray.Color.red);

                // Benutzername Feld
                ray.drawText("Benutzername:", 250, 215, 20, ray.Color.dark_gray);
                const uCol = if (activeField == 0) ray.Color.blue else ray.Color.light_gray;
                ray.drawRectangleLinesEx(.{ .x = 250, .y = 240, .width = 300, .height = 50 }, 3, uCol);
                ray.drawText(&usernameInput, 260, 250, 30, ray.Color.black);

                // Passwort Feld
                ray.drawText("Passwort:", 250, 325, 20, ray.Color.dark_gray);
                const pCol = if (activeField == 1) ray.Color.blue else ray.Color.light_gray;
                ray.drawRectangleLinesEx(.{ .x = 250, .y = 350, .width = 300, .height = 50 }, 3, pCol);

                // Passwort mit Sternchen maskieren
                var stars = [_:0]u8{'*'} ** 32;
                stars[passwordLen] = 0;
                if (passwordLen > 0) ray.drawText(&stars, 260, 360, 30, ray.Color.black);

                // Bestätigen Knopf
                if (drawButton("BESTÄTIGEN", 250, 460, 300, 70, mousePos, clicked) or ray.isKeyPressed(.enter)) {
                    const u = usernameInput[0..usernameLen];
                    const p = passwordInput[0..passwordLen];
                    if (currentAuthMode == .Login) {
                        if (performLogin(allocator, u, p)) |res| {
                            defer if (res.token) |t| allocator.free(t);
                            defer if (res.username) |un| allocator.free(un);
                            defer if (res.current_state) |cs| allocator.free(cs);

                            loggedInUserId = res.user_id;
                            savedSudokuId = res.last_sudoku_id;
                            if (res.token) |t| saveToken(t) catch {};

                            if (res.current_state) |cs| {
                                if (savedGrid) |old| allocator.free(old);
                                savedGrid = try allocator.dupe(u8, cs);
                            }
                            allocator.free(loggedInUser);
                            loggedInUser = try allocator.dupe(u8, u);
                            currentState = .Menu;
                        } else |_| {
                            authMessage = "Login fehlgeschlagen!";
                        }
                    } else {
                        if (performRegister(allocator, u, p)) |_| {
                            authMessage = "Erfolgreich registriert!";
                            currentAuthMode = .Login;
                        } else |_| {
                            authMessage = "Registrierung fehlgeschlagen!";
                        }
                    }
                }
                // Zwischen Login und Register umschalten
                if (drawButton("MODUS WECHSELN", 250, 550, 300, 50, mousePos, clicked)) currentAuthMode = if (currentAuthMode == .Login) .Register else .Login;
            },

            .Menu => {
                drawTextCentered(ray.textFormat("Hallo, %s!", .{loggedInUser.ptr}), 100, 50, ray.Color.black);
                const btnWidth = 400;
                const btnX = @divTrunc(800 - btnWidth, 2);

                if (drawButton("NEUES SPIEL", btnX, 250, btnWidth, 80, mousePos, clicked)) currentState = .DifficultySelect;

                // Fortsetzen nur zeigen, wenn Daten da sind
                if (savedGrid != null and savedSudokuId != null) {
                    if (drawButton("FORTSETZEN", btnX, 350, btnWidth, 80, mousePos, clicked)) {
                        if (networkStorage.fetchSudokuById(savedSudokuId.?) catch null) |fetched| {
                            game.deinit();
                            game = fetched;
                            // Feld aus dem String in das Sudoku-Gitter laden
                            for (0..81) |i| {
                                game.cells[i / 9][i % 9] = savedGrid.?[i] - '0';
                            }
                            currentLives = if (maxLives == 0) 999 else maxLives;
                            currentState = .Playing;
                        }
                    }
                }

                if (drawButton("OPTIONEN", btnX, 450, btnWidth, 80, mousePos, clicked)) currentState = .Settings;

                if (drawButton("LOGOUT", btnX, 600, btnWidth, 80, mousePos, clicked)) {
                    deleteToken();
                    currentState = .Login;
                    if (savedGrid) |g| allocator.free(g);
                    savedGrid = null;
                    savedSudokuId = null;
                }
            },

            .DifficultySelect => {
                drawTextCentered("SCHWIERIGKEIT WÄHLEN", 80, 45, ray.Color.black);
                const diff_names_api = [_][]const u8{ "beginner", "easy", "medium", "hard", "expert" };
                const diff_labels = [_][:0]const u8{ "Beginner", "Leicht", "Medium", "Schwer", "Experte" };
                const holes = [_]u8{ 20, 32, 42, 50, 57 };

                // Buttons für Schwierigkeitsgrade generieren
                for (diff_labels, holes, 0..) |name, h, i| {
                    if (drawButton(name, 250, 180 + @as(i32, @intCast(i)) * 95, 300, 75, mousePos, clicked)) {
                        const api_name = diff_names_api[i];
                        // Sudoku vom Server holen oder lokal generieren
                        if (networkStorage.fetchSudoku(api_name, loggedInUserId) catch null) |fetched| {
                            game.deinit();
                            game = fetched;
                        } else {
                            game.generate(h) catch {};
                            var storage_interface = networkStorage.storage();
                            storage_interface.save(&game) catch {};
                        }
                        if (savedGrid) |g| allocator.free(g);
                        savedGrid = null;
                        currentLives = if (maxLives == 0) 999 else maxLives;
                        currentState = .Playing;
                    }
                }
            },

            .Settings => {
                drawTextCentered("EINSTELLUNGEN", 80, 60, ray.Color.black);
                // Hilfslinien und Highlights umschalten
                if (drawButton(if (highlightScope) "HILFSLINIEN: AN" else "HILFSLINIEN: AUS", 150, 200, 500, 80, mousePos, clicked)) highlightScope = !highlightScope;
                if (drawButton(if (highlightSameNumbers) "ZAHLEN-HIGHLIGHT: AN" else "ZAHLEN-HIGHLIGHT: AUS", 150, 300, 500, 80, mousePos, clicked)) highlightSameNumbers = !highlightSameNumbers;

                // Leben-Anzahl konfigurieren
                const livesText = if (maxLives == 0) "Leben: INF" else ray.textFormat("Leben: %d", .{maxLives});
                if (drawButton("-", 150, 450, 80, 80, mousePos, clicked)) if (maxLives > 1) {
                    maxLives -= 1;
                };
                drawTextCentered(livesText, 450, 40, ray.Color.black);
                if (drawButton("+", 570, 450, 80, 80, mousePos, clicked)) if (maxLives < 9) {
                    maxLives += 1;
                };

                if (drawButton("ZURÜCK", 250, 720, 300, 80, mousePos, clicked)) currentState = .Menu;
            },

            .Playing => {
                // Zurück zum Menü (speichert aktuellen Zustand)
                if (drawButton("MENÜ", 20, 20, 120, 50, mousePos, clicked) or ray.isKeyPressed(.escape)) {
                    var gb: [81]u8 = undefined;
                    for (0..9) |r| {
                        for (0..9) |c| {
                            const v = game.cells[r][c];
                            gb[r * 9 + c] = if (v == 0) '0' else v + '0';
                        }
                    }
                    if (savedGrid) |old| allocator.free(old);
                    savedGrid = try allocator.dupe(u8, &gb);
                    savedSudokuId = game.id;
                    currentState = .Menu;
                }

                // Leben anzeigen
                const livesDisp = if (maxLives == 0) "Leben: INF" else ray.textFormat("Leben: %d", .{currentLives});
                ray.drawText(livesDisp, 600, 30, 35, if (currentLives <= 1 and maxLives != 0) ray.Color.red else ray.Color.black);

                // Gitter und Zahlen zeichnen
                const gridY = 110;
                const cellSize = 80;
                drawBackgroundEffects(&game, 40, gridY, cellSize, selectedRow, selectedCol, highlightScope, highlightSameNumbers);
                drawGrid(40, gridY, cellSize);
                drawNumbersAndNotes(&game, 40, gridY, cellSize);

                const uiStartY = gridY + (9 * cellSize) + 40;
                const screenCenterX = 400;

                // Hilfe-Button (öffnet Browser für Web-Ansicht)
                if (drawButton("HILFE", screenCenterX - 100, uiStartY, 200, 60, mousePos, clicked)) {
                    showHelpTimer = 2.0;
                    var gb: [81]u8 = undefined;
                    var sol_b: [81]u8 = undefined;
                    for (0..9) |r| {
                        for (0..9) |c| {
                            const v = game.cells[r][c];
                            gb[r * 9 + c] = if (v == 0) '0' else v + '0';
                            sol_b[r * 9 + c] = game.solution[r][c] + '0';
                        }
                    }
                    networkStorage.shareForHelp(loggedInUserId, loggedInUser, &gb, &sol_b) catch {};

                    // Browser je nach Betriebssystem öffnen
                    const url = "http://localhost:8080/";
                    if (builtin.os.tag == .windows) {
                        _ = std.process.Child.run(.{ .allocator = allocator, .argv = &[_][]const u8{ "cmd", "/c", "start", url } }) catch {};
                    } else if (builtin.os.tag == .macos) {
                        _ = std.process.Child.run(.{ .allocator = allocator, .argv = &[_][]const u8{ "open", url } }) catch {};
                    } else {
                        _ = std.process.Child.run(.{ .allocator = allocator, .argv = &[_][]const u8{ "xdg-open", url } }) catch {};
                    }
                }

                // Notizen-Modus Anzeige
                const noteText = if (noteMode) "MODUS: NOTIZEN (Leertaste)" else "MODUS: ZAHLEN (Leertaste)";
                const textWidth = ray.measureText(noteText, 24);
                ray.drawText(noteText, screenCenterX - @divTrunc(textWidth, 2), uiStartY + 80, 24, if (noteMode) ray.Color.orange else ray.Color.dark_blue);

                // Steuerung mit Tastatur
                if (ray.isKeyPressed(.space)) noteMode = !noteMode;
                if (ray.isKeyPressed(.right) and selectedCol < 8) selectedCol += 1;
                if (ray.isKeyPressed(.left) and selectedCol > 0) selectedCol -= 1;
                if (ray.isKeyPressed(.down) and selectedRow < 8) selectedRow += 1;
                if (ray.isKeyPressed(.up) and selectedRow > 0) selectedRow -= 1;

                // Zahleneingabe 1-9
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
                                // Bei richtiger Zahl Fortschritt zum Server senden
                                var gb: [81]u8 = undefined;
                                for (0..9) |r| {
                                    for (0..9) |c| {
                                        const cv = game.cells[r][c];
                                        gb[r * 9 + c] = if (cv == 0) '0' else cv + '0';
                                    }
                                }
                                networkStorage.saveLiveProgress(loggedInUserId, game.id, &gb) catch {};
                            } else {
                                // Bei falscher Zahl Leben abziehen
                                if (maxLives > 0) currentLives -= 1;
                                if (currentLives <= 0) currentState = .GameOver;
                            }
                        }
                    }
                    if (ray.isKeyPressed(.backspace)) game.setCell(selectedRow, selectedCol, 0);
                }

                // Gewinn-Check
                if (game.isFinished()) {
                    networkStorage.markAsComplete(loggedInUserId, game.id) catch {};
                    if (savedGrid) |g| allocator.free(g);
                    savedGrid = null;
                    savedSudokuId = null;
                    currentState = .Win;
                }
            },

            .Win, .GameOver => {
                drawTextCentered(if (currentState == .Win) "SIEG!" else "GAME OVER", 400, 70, if (currentState == .Win) ray.Color.green else ray.Color.red);
                if (drawButton("ZUM MENÜ", 250, 550, 300, 80, mousePos, clicked)) currentState = .Menu;
            },
        }
        ray.endDrawing();
    }
}

// Sendet Login-Daten an den Server
fn performLogin(a: std.mem.Allocator, u: []const u8, p: []const u8) !LoginResponse {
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
    if (req.response.status != .ok) return error.HttpError;
    const body = try req.reader().readAllAlloc(a, 8192);
    defer a.free(body);

    const parsed = try std.json.parseFromSlice(LoginResponse, a, body, .{ .ignore_unknown_fields = true });
    defer parsed.deinit();

    return LoginResponse{
        .user_id = parsed.value.user_id,
        .token = if (parsed.value.token) |t| try a.dupe(u8, t) else null,
        .username = if (parsed.value.username) |un| try a.dupe(u8, un) else null,
        .last_sudoku_id = parsed.value.last_sudoku_id,
        .current_state = if (parsed.value.current_state) |cs| try a.dupe(u8, cs) else null,
    };
}

// Sendet das Token zur Überprüfung an den Server
fn performTokenLogin(a: std.mem.Allocator, token: []const u8) !LoginResponse {
    var client = std.http.Client{ .allocator = a };
    defer client.deinit();
    const uri = try std.Uri.parse("http://127.0.0.1:8000/token-login");
    const payload = try std.json.stringifyAlloc(a, .{ .token = token }, .{});
    defer a.free(payload);
    var h_buf: [4096]u8 = undefined;
    var req = try client.open(.POST, uri, .{ .server_header_buffer = &h_buf });
    defer req.deinit();
    req.transfer_encoding = .{ .content_length = payload.len };
    try req.send();
    try req.writeAll(payload);
    try req.finish();
    try req.wait();
    if (req.response.status != .ok) return error.HttpError;
    const body = try req.reader().readAllAlloc(a, 8192);
    defer a.free(body);

    const parsed = try std.json.parseFromSlice(LoginResponse, a, body, .{ .ignore_unknown_fields = true });
    defer parsed.deinit();

    return LoginResponse{
        .user_id = parsed.value.user_id,
        .token = if (parsed.value.token) |t| try a.dupe(u8, t) else null,
        .username = if (parsed.value.username) |un| try a.dupe(u8, un) else null,
        .last_sudoku_id = parsed.value.last_sudoku_id,
        .current_state = if (parsed.value.current_state) |cs| try a.dupe(u8, cs) else null,
    };
}

// Registriert einen neuen Nutzer beim Server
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

// Zeichnet das Sudoku-Gitter mit dicken Linien alle 3 Felder
fn drawGrid(offX: i32, offY: i32, cellSize: i32) void {
    for (0..10) |i| {
        const thickness: f32 = if (i % 3 == 0) 4.0 else 1.5;
        const pos = @as(f32, @floatFromInt(@as(i32, @intCast(i)) * cellSize));
        ray.drawLineEx(.{ .x = @as(f32, @floatFromInt(offX)) + pos, .y = @as(f32, @floatFromInt(offY)) }, .{ .x = @as(f32, @floatFromInt(offX)) + pos, .y = @as(f32, @floatFromInt(offY + 9 * cellSize)) }, thickness, ray.Color.black);
        ray.drawLineEx(.{ .x = @as(f32, @floatFromInt(offX)), .y = @as(f32, @floatFromInt(offY)) + pos }, .{ .x = @as(f32, @floatFromInt(offX + 9 * cellSize)), .y = @as(f32, @floatFromInt(offY)) + pos }, thickness, ray.Color.black);
    }
}

// Zeichnet Hintergründe für ausgewählte Felder und Hilfslinien
fn drawBackgroundEffects(game: *Sudoku, offX: i32, offY: i32, cellSize: i32, sR: usize, sC: usize, scope: bool, same: bool) void {
    const curVal = game.cells[sR][sC];
    const startRow = (sR / 3) * 3;
    const startCol = (sC / 3) * 3;
    for (0..9) |r| {
        for (0..9) |c| {
            const rect = ray.Rectangle{ .x = @floatFromInt(offX + @as(i32, @intCast(c)) * cellSize), .y = @floatFromInt(offY + @as(i32, @intCast(r)) * cellSize), .width = @floatFromInt(cellSize), .height = @floatFromInt(cellSize) };
            // Fadenkreuz-Markierung
            if (scope and (r == sR or c == sC or (r >= startRow and r < startRow + 3 and c >= startCol and c < startCol + 3))) {
                ray.drawRectangleRec(rect, ray.getColor(0xD0D0D0FF));
            }
            // Markierung für alle Felder mit der gleichen Zahl
            if (same and curVal != 0 and game.cells[r][c] == curVal) {
                ray.drawRectangleRec(rect, ray.getColor(0xA0A0A0FF));
            }
            // Rahmen für das aktuell gewählte Feld
            if (r == sR and c == sC) {
                ray.drawRectangleLinesEx(rect, 4, ray.Color.blue);
            }
        }
    }
}

// Zeichnet die großen Zahlen oder die kleinen Notizen in die Felder
fn drawNumbersAndNotes(game: *Sudoku, offX: i32, offY: i32, cS: i32) void {
    for (0..9) |r| {
        for (0..9) |c| {
            const v = game.cells[r][c];
            const x = offX + @as(i32, @intCast(c)) * cS;
            const y = offY + @as(i32, @intCast(r)) * cS;
            if (v != 0) {
                var col = ray.Color.black;
                if (game.initial_cells[r][c] == 0) {
                    // Vom Spieler gesetzte Zahlen sind blau (richtig) oder rot (falsch)
                    col = if (v == game.solution[r][c]) ray.Color.dark_blue else ray.Color.red;
                }
                ray.drawText(ray.textFormat("%d", .{v}), x + 25, y + 15, 55, col);
            } else {
                // Notizen zeichnen, wenn das Feld leer ist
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

// Zeichnet einen interaktiven Button und gibt true zurück, wenn er geklickt wurde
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

// Zeichnet Text genau in die Mitte der Fensterbreite
fn drawTextCentered(text: [:0]const u8, y: i32, size: i32, col: ray.Color) void {
    const w = ray.measureText(text, size);
    ray.drawText(text, @divTrunc(800 - w, 2), y, size, col);
}
