const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;
const Storage = @import("storage.zig").Storage;

pub const JsonStorage = struct {
    file_path: []const u8,

    pub fn storage(self: *JsonStorage) Storage {
        return .{
            .ptr = self,
            .vtable = &.{
                .saveFn = saveImpl,
            },
        };
    }

    fn saveImpl(ptr: *anyopaque, sudoku: *const Sudoku) anyerror!void {
        const self: *JsonStorage = @ptrCast(@alignCast(ptr));

        const file = try std.fs.cwd().createFile(self.file_path, .{});
        defer file.close();

        try std.json.stringify(sudoku.cells, .{}, file.writer());
        std.debug.print("Soduko erfolgreich in {s} gespeichert!\n", .{self.file_path});
    }
};
