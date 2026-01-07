pub const packages = struct {
    pub const @"libs/raylib-zig-devel.tar.gz" = struct {
        pub const build_root = "C:\\Users\\Alexander\\Documents\\Sudoku_zig\\libs/raylib-zig-devel.tar.gz";
        pub const deps: []const struct { []const u8, []const u8 } = &.{};
    };
};

pub const root_deps: []const struct { []const u8, []const u8 } = &.{
    .{ "raylib_zig", "libs/raylib-zig-devel.tar.gz" },
};
