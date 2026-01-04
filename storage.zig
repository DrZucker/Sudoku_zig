const std = @import("std");
const Sudoku = @import("sudoku.zig").Sudoku;

pub const Storage = struct {
    //Pointer auf die echte Implementierung
    ptr: *anyopaque,

    //Virtual Table mit Functionpointers
    vtable: *const VTable,

    pub const VTable = struct {
        saveFn: *const fn (ptr: *anyopaque, sudoku: *const Sudoku) anyerror!void,
    };

    //Wrapper-Funktion
    pub fn save(self: Storage, sudoku: *const Sudoku) !void {
        return self.vtable.saveFn(self.ptr, sudoku);
    }
};
