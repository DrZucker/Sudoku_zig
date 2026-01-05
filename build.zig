const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const exe = b.addExecutable(.{
        .name = "sudoku_game",
        .root_source_file = b.path("main.zig"),
        .target = target,
        .optimize = optimize,
    });

    const raylib_dep = b.dependency("raylib_zig", .{
        .target = target,
        .optimize = optimize,
    });

    // WICHTIG: Die Library muss zum Artefakt hinzugefügt werden
    exe.root_module.addImport("raylib", raylib_dep.module("raylib"));

    // Diese Zeile fehlt wahrscheinlich oder ist falsch:
    exe.linkLibrary(raylib_dep.artifact("raylib"));

    // Raylib importieren
    exe.root_module.addImport("raylib", raylib_dep.module("raylib"));
    exe.linkLibC();

    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    const run_step = b.step("run", "Run the game");
    run_step.dependOn(&run_cmd.step);
}
