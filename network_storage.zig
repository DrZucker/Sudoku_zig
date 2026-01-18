const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const Storage = @import("storage.zig").Storage;

pub const NetworkStorage = struct {
    allocator: std.mem.Allocator,
    server_url: []const u8,

    pub fn init(allocator: std.mem.Allocator, server_url: []const u8) NetworkStorage {
        return .{ .allocator = allocator, .server_url = server_url };
    }

    /// Implementiert das Interface für das Speichern neuer Sudokus im Pool.
    pub fn storage(self: *NetworkStorage) Storage {
        return .{
            .ptr = self,
            .vtable = &.{ .saveFn = saveImpl },
        };
    }

    /// Sendet die aktuelle Sitzung an das Backend (für die Web-Hilfe).
    pub fn shareSession(self: *NetworkStorage, user_id: i32, username: []const u8, current_grid: []const u8, solution: []const u8) !void {
        var client = std.http.Client{ .allocator = self.allocator };
        defer client.deinit();

        const full_url = try std.fmt.allocPrint(self.allocator, "{s}/share-sudoku", .{self.server_url});
        defer self.allocator.free(full_url);
        const uri = try std.Uri.parse(full_url);

        const payload = try std.json.stringifyAlloc(self.allocator, .{
            .user_id = user_id,
            .username = username,
            .current_grid = current_grid,
            .solution = solution,
        }, .{});
        defer self.allocator.free(payload);

        var server_header_buffer: [4096]u8 = undefined;
        var req = try client.open(.POST, uri, .{
            .server_header_buffer = &server_header_buffer,
            .headers = .{ .content_type = .{ .override = "application/json" } },
        });
        defer req.deinit();

        req.transfer_encoding = .{ .content_length = payload.len };
        try req.send();
        try req.writeAll(payload);
        try req.finish();
        try req.wait();

        if (req.response.status != .ok) return error.UploadFailed;
    }

    /// Speichert den aktuellen Spielfortschritt (Live-Zustand) in der Cloud.
    pub fn saveLiveProgress(self: *NetworkStorage, user_id: i32, sudoku_id: i32, current_grid: []const u8) !void {
        var client = std.http.Client{ .allocator = self.allocator };
        defer client.deinit();

        const full_url = try std.fmt.allocPrint(self.allocator, "{s}/save-state", .{self.server_url});
        defer self.allocator.free(full_url);
        const uri = try std.Uri.parse(full_url);

        const payload = try std.json.stringifyAlloc(self.allocator, .{
            .user_id = user_id,
            .sudoku_id = sudoku_id,
            .current_state = current_grid, // Entspricht 'current_state' im Python Model
        }, .{});
        defer self.allocator.free(payload);

        var server_header_buffer: [4096]u8 = undefined;
        var req = try client.open(.POST, uri, .{
            .server_header_buffer = &server_header_buffer,
            .headers = .{ .content_type = .{ .override = "application/json" } },
        });
        defer req.deinit();

        req.transfer_encoding = .{ .content_length = payload.len };
        try req.send();
        try req.writeAll(payload);
        try req.finish();
        try req.wait();

        if (req.response.status != .ok) return error.LiveSaveFailed;
    }

    /// Sendet ein neu generiertes Sudoku an /add-sudoku und EMPFÄNGT die neue ID.
    pub fn saveImpl(ptr: *anyopaque, sudoku: *const Sudoku) anyerror!void {
        const self: *NetworkStorage = @ptrCast(@alignCast(ptr));

        var grid_buf: [81]u8 = undefined;
        var sol_buf: [81]u8 = undefined;
        var empty_cells: usize = 0;

        var idx: usize = 0;
        for (0..9) |r| {
            for (0..9) |c| {
                grid_buf[idx] = @as(u8, @intCast(sudoku.cells[r][c])) + '0';
                sol_buf[idx] = @as(u8, @intCast(sudoku.solution[r][c])) + '0';
                if (sudoku.cells[r][c] == 0) empty_cells += 1;
                idx += 1;
            }
        }

        const diff_name = if (empty_cells <= 25) "beginner" else if (empty_cells <= 35) "easy" else if (empty_cells <= 45) "medium" else if (empty_cells <= 55) "hard" else "expert";

        const full_url = try std.fmt.allocPrint(self.allocator, "{s}/add-sudoku", .{self.server_url});
        defer self.allocator.free(full_url);
        const uri = try std.Uri.parse(full_url);

        var client = std.http.Client{ .allocator = self.allocator };
        defer client.deinit();

        const payload = try std.json.stringifyAlloc(self.allocator, .{
            .difficulty = diff_name,
            .grid = grid_buf[0..81],
            .solution = sol_buf[0..81],
        }, .{});
        defer self.allocator.free(payload);

        var header_buffer: [4096]u8 = undefined;
        var req = try client.open(.POST, uri, .{
            .server_header_buffer = &header_buffer,
            .headers = .{ .content_type = .{ .override = "application/json" } },
        });
        defer req.deinit();

        req.transfer_encoding = .{ .content_length = payload.len };
        try req.send();
        try req.writeAll(payload);
        try req.finish();
        try req.wait();

        if (req.response.status != .ok) return error.UploadFailed;

        const resp_body = try req.reader().readAllAlloc(self.allocator, 4096);
        defer self.allocator.free(resp_body);

        const parsed_id = try std.json.parseFromSlice(struct { id: i32 }, self.allocator, resp_body, .{ .ignore_unknown_fields = true });
        defer parsed_id.deinit();

        const mutable_sudoku: *Sudoku = @constCast(sudoku);
        mutable_sudoku.id = parsed_id.value.id;
    }

    /// Holt ein Sudoku anhand einer ID (für die Fortsetzen-Funktion).
    pub fn fetchSudokuById(self: *NetworkStorage, sudoku_id: i32) !?Sudoku {
        var client = std.http.Client{ .allocator = self.allocator };
        defer client.deinit();

        const full_url = try std.fmt.allocPrint(self.allocator, "{s}/get-sudoku-by-id/{d}", .{ self.server_url, sudoku_id });
        defer self.allocator.free(full_url);
        const uri = try std.Uri.parse(full_url);

        var header_buffer: [4096]u8 = undefined;
        var req = try client.open(.GET, uri, .{ .server_header_buffer = &header_buffer });
        defer req.deinit();
        try req.send();
        try req.finish();
        try req.wait();

        if (req.response.status != .ok) return null;

        const body = try req.reader().readAllAlloc(self.allocator, 8192);
        defer self.allocator.free(body);

        const parsed = try std.json.parseFromSlice(struct {
            id: i32,
            grid: []const u8,
            solution: []const u8,
        }, self.allocator, body, .{ .ignore_unknown_fields = true });
        defer parsed.deinit();

        var sudoku = Sudoku.init(self.allocator);
        sudoku.id = parsed.value.id;

        for (0..81) |i| {
            const row = i / 9;
            const col = i % 9;
            sudoku.cells[row][col] = parsed.value.grid[i] - '0';
            sudoku.solution[row][col] = parsed.value.solution[i] - '0';
        }
        sudoku.initial_cells = sudoku.cells;
        return sudoku;
    }

    /// Holt ein neues Sudoku vom Server.
    pub fn fetchSudoku(self: *NetworkStorage, difficulty: []const u8, user_id: i32) !?Sudoku {
        var client = std.http.Client{ .allocator = self.allocator };
        defer client.deinit();

        const full_url = try std.fmt.allocPrint(self.allocator, "{s}/get-sudoku/{s}?user_id={d}", .{ self.server_url, difficulty, user_id });
        defer self.allocator.free(full_url);
        const uri = try std.Uri.parse(full_url);

        var header_buffer: [4096]u8 = undefined;
        var req = try client.open(.GET, uri, .{ .server_header_buffer = &header_buffer });
        defer req.deinit();
        try req.send();
        try req.finish();
        try req.wait();

        if (req.response.status != .ok) return null;

        const body = try req.reader().readAllAlloc(self.allocator, 8192);
        defer self.allocator.free(body);

        const parsed = try std.json.parseFromSlice(struct {
            id: i32,
            grid: []const u8,
            solution: []const u8,
        }, self.allocator, body, .{ .ignore_unknown_fields = true });
        defer parsed.deinit();

        var sudoku = Sudoku.init(self.allocator);
        sudoku.id = parsed.value.id;

        for (0..81) |i| {
            const row = i / 9;
            const col = i % 9;
            sudoku.cells[row][col] = parsed.value.grid[i] - '0';
            sudoku.solution[row][col] = parsed.value.solution[i] - '0';
        }
        sudoku.initial_cells = sudoku.cells;
        return sudoku;
    }

    /// Markiert ein Sudoku als erledigt.
    pub fn markAsComplete(self: *NetworkStorage, user_id: i32, sudoku_id: i32) !void {
        var client = std.http.Client{ .allocator = self.allocator };
        defer client.deinit();

        const full_url = try std.fmt.allocPrint(self.allocator, "{s}/complete-sudoku", .{self.server_url});
        defer self.allocator.free(full_url);
        const uri = try std.Uri.parse(full_url);

        const payload = try std.json.stringifyAlloc(self.allocator, .{
            .user_id = user_id,
            .sudoku_id = sudoku_id,
        }, .{});
        defer self.allocator.free(payload);

        var server_header_buffer: [4096]u8 = undefined;
        var req = try client.open(.POST, uri, .{
            .server_header_buffer = &server_header_buffer,
            .headers = .{ .content_type = .{ .override = "application/json" } },
        });
        defer req.deinit();

        req.transfer_encoding = .{ .content_length = payload.len };
        try req.send();
        try req.writeAll(payload);
        try req.finish();
        try req.wait();

        if (req.response.status != .ok) return error.MarkCompleteFailed;
    }

    // Füge dies in network_storage.zig innerhalb von NetworkStorage ein:
    pub fn shareForHelp(self: *NetworkStorage, user_id: i32, username: []const u8, grid: []const u8, solution: []const u8) !void {
        var client = std.http.Client{ .allocator = self.allocator };
        defer client.deinit();

        const uri = try std.Uri.parse("http://127.0.0.1:8000/share-help");

        const payload = try std.json.stringifyAlloc(self.allocator, .{
            .user_id = user_id,
            .username = username,
            .grid = grid,
            .solution = solution,
        }, .{});
        defer self.allocator.free(payload);

        var h_buf: [4096]u8 = undefined;
        var req = try client.open(.POST, uri, .{ .server_header_buffer = &h_buf });
        defer req.deinit();

        req.transfer_encoding = .{ .content_length = payload.len };
        try req.send();
        try req.writeAll(payload);
        try req.finish();
        try req.wait();
    }
};
