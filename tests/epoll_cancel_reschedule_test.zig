const std = @import("std");
const xev = @import("xev").Epoll;

test "epoll: rescheduling timer completion inside cancel callback" {
    var loop = try xev.Loop.init(.{});
    defer loop.deinit();

    var timer = try xev.Timer.init();
    defer timer.deinit();

    const State = struct {
        timer: *xev.Timer,
        canceled: bool = false,
        fired: bool = false,
    };
    var st: State = .{ .timer = &timer };
    var c: xev.Completion = .{};
    var c_cancel: xev.Completion = .{};

    timer.run(&loop, &c, 10_000, State, &st, struct {
        fn cb(ud: ?*State, l: *xev.Loop, comp: *xev.Completion, r: xev.Timer.RunError!void) xev.CallbackAction {
            const s = ud.?;
            if (r) |_| {
                unreachable;
            } else |_| {
                s.canceled = true;
                // Reuse the canceled completion to schedule a fresh short timer.
                s.timer.run(l, comp, 1, State, s, struct {
                    fn cb2(ud2: ?*State, _: *xev.Loop, _: *xev.Completion, r2: xev.Timer.RunError!void) xev.CallbackAction {
                        r2 catch unreachable;
                        ud2.?.fired = true;
                        return .disarm;
                    }
                }.cb2);
            }
            return .disarm;
        }
    }.cb);

    try loop.run(.no_wait);
    try std.testing.expectEqual(@as(usize, 1), loop.active);

    timer.cancel(&loop, &c, &c_cancel, void, null, struct {
        fn cb(_: ?*void, _: *xev.Loop, _: *xev.Completion, r: xev.Timer.CancelError!void) xev.CallbackAction {
            r catch unreachable;
            return .disarm;
        }
    }.cb);

    var ticks: usize = 0;
    while (!st.fired and ticks < 5) : (ticks += 1) {
        try loop.run(.no_wait);
        if (!st.fired) std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
    }

    try std.testing.expect(st.canceled);
    try std.testing.expect(st.fired);
    try std.testing.expectEqual(@as(usize, 0), loop.active);
}
