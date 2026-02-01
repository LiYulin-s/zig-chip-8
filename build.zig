const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});

    const optimize = b.standardOptimizeOption(.{});

    const raylib_dep = b.dependency("raylib_zig", .{
        .target = target,
        .optimize = optimize,
    });

    const raylib = raylib_dep.module("raylib");
    const raygui = raylib_dep.module("raygui");
    const raylib_artifact = raylib_dep.artifact("raylib");

    const zig_cli_dep = b.dependency("cli", .{ .target = target, .optimize = optimize });
    const cli = zig_cli_dep.module("cli");

    const chameleon_dep = b.dependency("chameleon", .{ .target = target, .optimize = optimize });
    const chameleon = chameleon_dep.module("chameleon");

    const mibu_dep = b.dependency("mibu", .{ .target = target, .optimize = optimize });
    const mibu = mibu_dep.module("mibu");

    const mod = b.addModule("zig_chip_8", .{
        .root_source_file = b.path("lib/root.zig"),
        .target = target,
    });

    const raylib_front = b.addExecutable(.{
        .name = "gui",
        .root_module = b.createModule(.{
            .root_source_file = b.path("raylib-front/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zig_chip_8", .module = mod },
            },
        }),
    });

    raylib_front.linkLibrary(raylib_artifact);
    raylib_front.root_module.addImport("raylib", raylib);
    raylib_front.root_module.addImport("raygui", raygui);

    b.installArtifact(raylib_front);

    const cli_front = b.addExecutable(.{ .name = "cli", .root_module = b.createModule(.{
        .root_source_file = b.path("cli/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "zig_chip_8", .module = mod },
        },
    }) });

    cli_front.root_module.addImport("cli", cli);
    cli_front.root_module.addImport("chameleon", chameleon);
    cli_front.root_module.addImport("mibu", mibu);

    b.installArtifact(cli_front);

    const rl_run_step = b.step("raylib_run", "Run the raylib app");
    const cli_run_step = b.step("cli_run", "Run the cli app");

    const execute_raylib_front = b.addRunArtifact(raylib_front);
    const execute_cli_front = b.addRunArtifact(cli_front);
    rl_run_step.dependOn(&execute_raylib_front.step);
    cli_run_step.dependOn(&execute_cli_front.step);

    execute_raylib_front.step.dependOn(b.getInstallStep());
    execute_cli_front.step.dependOn(b.getInstallStep());

    if (b.args) |args| {
        execute_raylib_front.addArgs(args);
        execute_cli_front.addArgs(args);
    }

    const mod_tests = b.addTest(.{
        .root_module = mod,
    });

    const run_mod_tests = b.addRunArtifact(mod_tests);

    const raylib_front_tests = b.addTest(.{
        .root_module = raylib_front.root_module,
    });

    const run_raylib_front_tests = b.addRunArtifact(raylib_front_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_mod_tests.step);
    test_step.dependOn(&run_raylib_front_tests.step);
}
