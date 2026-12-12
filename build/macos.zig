const std = @import("std");

pub const Context = struct {
    b: *std.Build,
    optimize: std.builtin.OptimizeMode,
    test_step: *std.Build.Step,
    build_options: *std.Build.Step.Options,
    release: bool,
    version: []const u8,
    web_inspector: bool,
};

const AppArtifacts = struct {
    executable: std.Build.LazyPath,
    library: *std.Build.Step.Compile,
    aligned_library: std.Build.LazyPath,
    cli: *std.Build.Step.Compile,
    frontend: *std.Build.Step.Run,
};

pub fn addApp(context: Context) void {
    const artifacts = addAppArtifacts(context);
    addSwiftTests(context);
    addNativeCoreTests(context, artifacts.aligned_library);
    addBundleInstallation(context, artifacts);
}

fn addAppArtifacts(context: Context) AppArtifacts {
    const b = context.b;
    const host = b.graph.host;
    const swift_target = switch (host.result.cpu.arch) {
        .aarch64 => "arm64-apple-macosx14.0",
        .x86_64 => "x86_64-apple-macosx14.0",
        else => @panic("The macOS app supports Apple Silicon and Intel Macs"),
    };
    const target = b.resolveTargetQuery(.{
        .cpu_arch = host.result.cpu.arch,
        .cpu_model = .native,
        .os_tag = .macos,
        .os_version_min = .{ .semver = .{ .major = 14, .minor = 0, .patch = 0 } },
    });
    const rvw = b.createModule(.{
        .root_source_file = b.path("src/rvw_core.zig"),
        .target = target,
        .optimize = context.optimize,
    });
    const library = b.addLibrary(.{
        .name = "rvw_macos",
        .linkage = .static,
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bindings/cabi.zig"),
            .target = target,
            .optimize = context.optimize,
            .imports = &.{.{ .name = "rvw", .module = rvw }},
        }),
    });
    // Swift links this static library without Zig's compiler driver. Include
    // the runtime helpers used by structured JSON number conversion.
    library.bundle_compiler_rt = true;
    // Xcode 26 requires 8-byte alignment for archive members. Zig 0.16 can
    // write a member at a 4-byte offset, so use Apple's archiver before linking.
    const align_library = b.addSystemCommand(&.{ "node", "build/align-static-archive.mjs" });
    align_library.addFileArg(library.getEmittedBin());
    const aligned_library = align_library.addOutputFileArg("librvw_macos.a");
    const zli = b.dependency("zli", .{ .target = target, .optimize = context.optimize }).module("zli");
    const cli = b.addExecutable(.{
        .name = "rvw",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = context.optimize,
            .imports = &.{.{ .name = "zli", .module = zli }},
        }),
    });
    cli.root_module.addOptions("build_options", context.build_options);

    const frontend = b.addSystemCommand(&.{ "node", "build/build-frontend.mjs" });
    const swift = b.addSystemCommand(&.{
        "xcrun",      "swiftc",
        "-target",    swift_target,
        "-I",         "include",
        "-framework", "AppKit",
        "-framework", "WebKit",
    });
    if (context.web_inspector) {
        swift.addArg("-D");
        swift.addArg("RVW_WEB_INSPECTOR");
    }
    for ([_][]const u8{
        "macos/app/main.swift",
        "macos/app/launch_configuration.swift",
        "macos/app/application_menu.swift",
        "macos/bridge/native_host.swift",
        "macos/bridge/native_request_router.swift",
        "macos/bridge/native_bridge.swift",
        "macos/web/bundled_assets.swift",
        "macos/web/asset_handler.swift",
        "macos/web/navigation_policy.swift",
        "macos/web/mouse_navigation.swift",
        "macos/web/mouse_navigation_monitor.swift",
        "macos/app/window_lifecycle.swift",
        "macos/app/application_controller.swift",
    }) |source| swift.addFileArg(b.path(source));
    swift.addFileArg(aligned_library);
    swift.addArg("-o");

    return .{
        .executable = swift.addOutputFileArg("Rvw"),
        .library = library,
        .aligned_library = aligned_library,
        .cli = cli,
        .frontend = frontend,
    };
}

fn addNativeCoreTests(context: Context, library: std.Build.LazyPath) void {
    const b = context.b;
    // Link the same Zig library as the app. Host tests use a simulated core and
    // cannot detect failures in child processes started from a DispatchQueue.
    const compile = b.addSystemCommand(&.{ "xcrun", "swiftc", "-I", "include", "-framework", "WebKit" });
    if (context.web_inspector) {
        compile.addArg("-D");
        compile.addArg("RVW_WEB_INSPECTOR");
    }
    for ([_][]const u8{
        "macos/app/launch_configuration.swift",
        "macos/bridge/native_host.swift",
        "macos/bridge/native_request_router.swift",
        "macos/bridge/native_bridge.swift",
        "macos/testing/test_support.swift",
        "macos/bridge/native_core_tests.swift",
    }) |source| compile.addFileArg(b.path(source));
    compile.addFileArg(library);
    compile.addArg("-o");
    const executable = compile.addOutputFileArg("NativeCoreTests");
    const run = b.addSystemCommand(&.{"/usr/bin/env"});
    run.addFileArg(executable);
    context.test_step.dependOn(&run.step);
    b.step("test-native-core", "Test the Swift bridge with the Zig core").dependOn(&run.step);
}

fn addSwiftTests(context: Context) void {
    const b = context.b;
    const swift_tests = b.addSystemCommand(&.{ "xcrun", "swiftc" });
    if (context.web_inspector) {
        swift_tests.addArg("-D");
        swift_tests.addArg("RVW_WEB_INSPECTOR");
    }
    for ([_][]const u8{
        "macos/app/launch_configuration.swift",
        "macos/bridge/native_host.swift",
        "macos/bridge/native_request_router.swift",
        "macos/web/bundled_assets.swift",
        "macos/web/navigation_policy.swift",
        "macos/web/mouse_navigation.swift",
        "macos/app/window_lifecycle.swift",
        "macos/testing/test_support.swift",
        "macos/app/launch_configuration_tests.swift",
        "macos/web/bundled_assets_tests.swift",
        "macos/web/navigation_policy_tests.swift",
        "macos/web/mouse_navigation_tests.swift",
        "macos/app/window_lifecycle_tests.swift",
        "macos/bridge/native_host_tests.swift",
        "macos/bridge/native_request_router_tests.swift",
    }) |source| swift_tests.addFileArg(b.path(source));
    swift_tests.addArg("-o");
    const swift_test_executable = swift_tests.addOutputFileArg("NativeHostTests");
    const run_swift_tests = b.addSystemCommand(&.{"/usr/bin/env"});
    run_swift_tests.addFileArg(swift_test_executable);
    context.test_step.dependOn(&run_swift_tests.step);
}

fn addBundleInstallation(context: Context, artifacts: AppArtifacts) void {
    const b = context.b;
    const staged_app = installPath("Rvw.app");
    const prepare_bundle = b.addSystemCommand(&.{ "node", "build/prepare-bundle.mjs" });
    prepare_bundle.addDirectoryArg2(staged_app, .{ .make_absolute = true });
    prepare_bundle.has_side_effects = true;

    const install_executable = b.addInstallFileWithDir(
        artifacts.executable,
        .prefix,
        "Rvw.app/Contents/MacOS/Rvw",
    );
    const install_cli = b.addInstallFileWithDir(
        artifacts.cli.getEmittedBin(),
        .prefix,
        // macOS installations normally use a case-insensitive filesystem, so
        // "rvw" would overwrite the bundle executable named "Rvw".
        "Rvw.app/Contents/MacOS/rvw-cli",
    );
    const install_plist = b.addInstallFileWithDir(
        b.path("macos/resources/Info.plist"),
        .prefix,
        "Rvw.app/Contents/Info.plist",
    );
    const install_icon = if (std.Io.Dir.cwd().access(b.graph.io, "macos/resources/Rvw.icns", .{}))
        b.addInstallFileWithDir(
            b.path("macos/resources/Rvw.icns"),
            .prefix,
            "Rvw.app/Contents/Resources/Rvw.icns",
        )
    else |_|
        null;
    const install_frontend = b.addInstallDirectory(.{
        .source_dir = b.path("frontend/dist"),
        .install_dir = .prefix,
        .install_subdir = "Rvw.app/Contents/Resources/web",
    });
    install_executable.step.dependOn(&prepare_bundle.step);
    install_cli.step.dependOn(&prepare_bundle.step);
    install_plist.step.dependOn(&prepare_bundle.step);
    if (install_icon) |icon| icon.step.dependOn(&prepare_bundle.step);
    install_frontend.step.dependOn(&prepare_bundle.step);
    install_frontend.step.dependOn(&artifacts.frontend.step);

    const assembled = b.step("assemble-app", "Assemble the macOS application bundle");
    assembled.dependOn(&install_executable.step);
    assembled.dependOn(&install_cli.step);
    assembled.dependOn(&install_plist.step);
    if (install_icon) |icon| assembled.dependOn(&icon.step);
    assembled.dependOn(&install_frontend.step);

    if (context.release) {
        const output = installPath("release");
        const preflight = b.addSystemCommand(&.{ "node", "build/prepare-release.mjs" });
        preflight.addDirectoryArg2(staged_app, .{ .make_absolute = true });
        preflight.addDirectoryArg2(output, .{ .make_absolute = true });
        preflight.addArg(context.version);
        preflight.addArg("--check");
        preflight.has_side_effects = true;
        // Invalidate old artifacts and check configuration before any build
        // work can fail. Never accept a cached notarization result.
        prepare_bundle.step.dependOn(&preflight.step);
        artifacts.frontend.step.dependOn(&preflight.step);
        artifacts.library.step.dependOn(&preflight.step);
        artifacts.cli.step.dependOn(&preflight.step);
        const release = b.addSystemCommand(&.{ "node", "build/prepare-release.mjs" });
        release.addDirectoryArg2(staged_app, .{ .make_absolute = true });
        release.addDirectoryArg2(output, .{ .make_absolute = true });
        release.addArg(context.version);
        release.has_side_effects = true;
        release.step.dependOn(assembled);
        b.getInstallStep().dependOn(&release.step);
    } else {
        b.getInstallStep().dependOn(assembled);
    }
}

fn installPath(sub_path: []const u8) std.Build.LazyPath {
    return .{ .relative = .{ .base = .install_prefix, .sub_path = sub_path } };
}
