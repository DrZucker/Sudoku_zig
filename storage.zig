const Sudoku = @import("sudoku.zig").Sudoku;
pub const Storage = struct {
    ptr: *anyopaque,
    vtable: *const VTable,
    pub const VTable = struct {
        saveFn: *const fn (ptr: *anyopaque, sudoku: *const Sudoku) anyerror!void,
    };
    pub fn save(self: Storage, sudoku: *const Sudoku) !void {
        return self.vtable.saveFn(self.ptr, sudoku);
    }
};
