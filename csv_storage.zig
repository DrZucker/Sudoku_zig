const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const Storage = @import("storage.zig").Storage;

pub const CsvStorage = struct {
    file_path: []const u8,

    pub fn storage(self: *CsvStorage) Storage {
        return .{
            .ptr = self,
            .vtable = &.{ .saveFn = saveImpl },
        };
    }

    fn saveImpl(ptr: *anyopaque, sudoku: *const Sudoku) anyerror!void {
        const self: *CsvStorage = @ptrCast(@alignCast(ptr));

        const file = try std.fs.cwd().createFile(self.file_path, .{});
        defer file.close();

        var writer = file.writer();

        for (sudoku.cells) |row| {
            for (row, 0..) |cell, i| {
                try writer.print("{d", .{cell});
                if (i < 8) try writer.writeAll(",");
            }

            try writer.writeAll("\n");
        }
        std.debug.print("CSV erfolgreich gespeichert!\n", .{});
    }
};
