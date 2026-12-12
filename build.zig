const std = @import("std");
const macos = @import("build/macos.zig");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const release = b.option(bool, "release", "Sign, notarize, and package a macOS release") orelse false;
    const web_inspector = b.option(bool, "web-inspector", "Enable WKWebView inspection in the macOS app") orelse false;
    if (release and b.graph.host.result.os.tag != .macos) {
        @panic("Release preparation requires macOS");
    }

    const version = b.option([]const u8, "version", "Application version") orelse "dev";
    const build_options = b.addOptions();
    build_options.addOption([]const u8, "version", version);

    const httpz = b.dependency("httpz", .{
        .target = target,
        .optimize = optimize,
    }).module("httpz");

    const rvw = b.addModule("rvw", .{
        .root_source_file = b.path("src/rvw.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "httpz", .module = httpz }},
    });

    const server = b.addExecutable(.{
        .name = "rvw-server",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/dev_server.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "rvw", .module = rvw }},
        }),
    });

    const serve = b.addRunArtifact(server);
    serve.addPassthruArgs();
    b.step("serve", "Run the HTTP service").dependOn(&serve.step);

    const tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/rvw.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "httpz", .module = httpz }},
        }),
    });
    const run_tests = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_tests.step);

    const zli = b.dependency("zli", .{ .target = target, .optimize = optimize }).module("zli");
    const cli_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "zli", .module = zli }},
        }),
    });
    cli_tests.root_module.addOptions("build_options", build_options);
    test_step.dependOn(&b.addRunArtifact(cli_tests).step);

    const cli_integration = b.addExecutable(.{
        .name = "rvw-test-cli",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "zli", .module = zli }},
        }),
    });
    cli_integration.root_module.addOptions("build_options", build_options);
    const executable_tests = b.addSystemCommand(&.{"node"});
    executable_tests.addFileArg(b.path("build/executable-paths.test.mjs"));
    executable_tests.addArtifactArg(server);
    executable_tests.addArtifactArg(cli_integration);
    test_step.dependOn(&executable_tests.step);

    const frontend_tests = b.addSystemCommand(&.{ "npm", "test", "--prefix", "frontend" });
    test_step.dependOn(&frontend_tests.step);
    const release_tests = b.addSystemCommand(&.{ "node", "--test", "build/prepare-release.test.mjs" });
    test_step.dependOn(&release_tests.step);

    const dev = b.addSystemCommand(&.{"node"});
    dev.addFileArg(b.path("scripts/dev.mjs"));
    dev.addArtifactArg(server);
    dev.addPassthruArgs();
    dev.setCwd(b.path("."));
    b.step("dev", "Run the HTTP service and frontend development server").dependOn(&dev.step);

    if (b.graph.host.result.os.tag == .macos) {
        macos.addApp(.{
            .b = b,
            .optimize = optimize,
            .test_step = test_step,
            .build_options = build_options,
            .release = release,
            .version = version,
            .web_inspector = web_inspector,
        });
    }
}
