const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const Storage = @import("storage.zig").Storage;

pub const CsvStorage = struct {
    allocator: std.mem.Allocator,
    server_url: []const u8,

    pub fn init(allocator: std.mem.Allocator, server_url: []const u8) CsvStorage {
        return .{ .allocator = allocator, .server_url = server_url };
    }

    pub fn storage(self: *CsvStorage) Storage {
        return .{
            .ptr = self,
            .vtable = &.{ .saveFn = saveImpl },
        };
    }

    /// Sendet den aktuellen Spielstand für die Web-Hilfe an das Backend
    pub fn shareSession(self: *CsvStorage, username: []const u8, password: []const u8, current_grid: []const u8, solution: []const u8) !void {
        var client = std.http.Client{ .allocator = self.allocator };
        defer client.deinit();

        const full_url = try std.fmt.allocPrint(self.allocator, "{s}/share-sudoku", .{self.server_url});
        defer self.allocator.free(full_url);
        const uri = try std.Uri.parse(full_url);

        // Wir bauen das JSON exakt so, wie das HelpRequest Modell in Python es erwartet
        const payload = try std.json.stringifyAlloc(self.allocator, .{
            .username = username,
            .password = password,
            .current_grid = current_grid,
            .solution = solution,
        }, .{});
        defer self.allocator.free(payload);

        var header_buffer: [1024]u8 = undefined;
        var req = try client.open(.POST, uri, .{ 
            .server_header_buffer = &header_buffer,
            .headers = .{
                .content_type = .{ .override = "application/json" },
            },
        });
        defer req.deinit();

        // Übertragung konfigurieren
        req.transfer_encoding = .{ .content_length = payload.len };
        try req.send();
        try req.writeAll(payload);
        try req.finish();
        try req.wait();

        if (req.response.status != .ok and req.response.status != .created) {
            std.debug.print("\n[BACKEND FEHLER] Status: {d} - Grund: Session konnte nicht erstellt werden.\n", .{@intFromEnum(req.response.status)});
            return error.ShareFailed;
        }
        
        std.debug.print("\n[ERFOLG] Session für User '{s}' an Backend übertragen.\n", .{username});
    }

    fn saveImpl(ptr: *anyopaque, sudoku: *const Sudoku) anyerror!void {
        const self: *CsvStorage = @ptrCast(@alignCast(ptr));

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

        const diff_name = if (empty_cells <= 20) "beginner" else if (empty_cells <= 35) "easy" else if (empty_cells <= 45) "medium" else if (empty_cells <= 50) "hard" else "expert";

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

        var header_buffer: [1024]u8 = undefined;
        var req = try client.open(.POST, uri, .{ 
            .server_header_buffer = &header_buffer,
            .headers = .{
                .content_type = .{ .override = "application/json" },
            },
        });
        defer req.deinit();

        req.transfer_encoding = .{ .content_length = payload.len };
        try req.send();
        try req.writeAll(payload);
        try req.finish();
        try req.wait();

        if (req.response.status != .ok) return error.UploadFailed;
    }

    pub fn fetchSudoku(self: *CsvStorage, difficulty: []const u8) !?Sudoku {
        var client = std.http.Client{ .allocator = self.allocator };
        defer client.deinit();

        const full_url = try std.fmt.allocPrint(self.allocator, "{s}/get-sudoku/{s}", .{ self.server_url, difficulty });
        defer self.allocator.free(full_url);
        const uri = try std.Uri.parse(full_url);

        var header_buffer: [4096]u8 = undefined;
        var req = try client.open(.GET, uri, .{ .server_header_buffer = &header_buffer });
        defer req.deinit();
        try req.send();
        try req.wait();

        if (req.response.status != .ok) return null;

        const body = try req.reader().readAllAlloc(self.allocator, 8192);
        defer self.allocator.free(body);

        const parsed = std.json.parseFromSlice(struct {
            grid: []const u8,
            solution: []const u8,
        }, self.allocator, body, .{ .ignore_unknown_fields = true }) catch return null;
        defer parsed.deinit();

        var sudoku = Sudoku.init(self.allocator);
        for (0..81) |i| {
            const row = i / 9;
            const col = i % 9;
            sudoku.cells[row][col] = parsed.value.grid[i] - '0';
            sudoku.solution[row][col] = parsed.value.solution[i] - '0';
        }
        sudoku.initial_cells = sudoku.cells;
        return sudoku;
    }
};