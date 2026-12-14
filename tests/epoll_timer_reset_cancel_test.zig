const std = @import("std");
const xev = @import("xev").Epoll;

test "epoll: timer.cancel followed by timer.reset before tick preserves reset timer" {
    var loop = try xev.Loop.init(.{});
    defer loop.deinit();

    var timer = try xev.Timer.init();
    defer timer.deinit();

    const Ctx = struct { fired: bool = false, canceled: bool = false };
    var ctx: Ctx = .{};
    var c: xev.Completion = .{};
    var c_cancel1: xev.Completion = .{};
    var c_cancel2: xev.Completion = .{};

    timer.run(&loop, &c, 10_000, Ctx, &ctx, struct {
        fn cb(ud: ?*Ctx, _: *xev.Loop, _: *xev.Completion, r: xev.Timer.RunError!void) xev.CallbackAction {
            if (r) |_| ud.?.fired = true else |_| ud.?.canceled = true;
            return .disarm;
        }
    }.cb);
    try loop.run(.no_wait);

    // Queue a cancel, then before the next tick reset the timer to fire in 5ms.
    timer.cancel(&loop, &c, &c_cancel1, void, null, struct {
        fn cb(_: ?*void, _: *xev.Loop, _: *xev.Completion, _: xev.Timer.CancelError!void) xev.CallbackAction {
            return .disarm;
        }
    }.cb);
    timer.reset(&loop, &c, &c_cancel2, 5, Ctx, &ctx, struct {
        fn cb(ud: ?*Ctx, _: *xev.Loop, _: *xev.Completion, r: xev.Timer.RunError!void) xev.CallbackAction {
            if (r) |_| ud.?.fired = true else |_| ud.?.canceled = true;
            return .disarm;
        }
    }.cb);

    try loop.run(.until_done);
    try std.testing.expect(!ctx.canceled);
    try std.testing.expect(ctx.fired);
}

test "epoll: consecutive timer.reset calls with distinct c_cancel completions preserve timer" {
    var loop = try xev.Loop.init(.{});
    defer loop.deinit();

    var timer = try xev.Timer.init();
    defer timer.deinit();

    const Ctx = struct { fired: bool = false, canceled: bool = false };
    var ctx: Ctx = .{};
    var c: xev.Completion = .{};
    var c_cancel1: xev.Completion = .{};
    var c_cancel2: xev.Completion = .{};

    timer.run(&loop, &c, 10_000, Ctx, &ctx, struct {
        fn cb(ud: ?*Ctx, _: *xev.Loop, _: *xev.Completion, r: xev.Timer.RunError!void) xev.CallbackAction {
            if (r) |_| ud.?.fired = true else |_| ud.?.canceled = true;
            return .disarm;
        }
    }.cb);
    try loop.run(.no_wait);

    timer.reset(&loop, &c, &c_cancel1, 20, Ctx, &ctx, struct {
        fn cb(ud: ?*Ctx, _: *xev.Loop, _: *xev.Completion, r: xev.Timer.RunError!void) xev.CallbackAction {
            if (r) |_| ud.?.fired = true else |_| ud.?.canceled = true;
            return .disarm;
        }
    }.cb);
    timer.reset(&loop, &c, &c_cancel2, 5, Ctx, &ctx, struct {
        fn cb(ud: ?*Ctx, _: *xev.Loop, _: *xev.Completion, r: xev.Timer.RunError!void) xev.CallbackAction {
            if (r) |_| ud.?.fired = true else |_| ud.?.canceled = true;
            return .disarm;
        }
    }.cb);

    try loop.run(.until_done);
    try std.testing.expect(!ctx.canceled);
    try std.testing.expect(ctx.fired);
}
