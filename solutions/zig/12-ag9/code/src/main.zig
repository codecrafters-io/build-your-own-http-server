const std = @import("std");
const net = std.Io.net;

fn serve(allocator: std.mem.Allocator, io: std.Io, client: net.Stream) !void {
    var buffer: [65536]u8 = undefined;
    var reader = client.reader(io, &buffer);
    var writer = client.writer(io, &.{});
    while (true) {
        var arena = std.heap.ArenaAllocator.init(allocator);
        defer arena.deinit();
        const memory = arena.allocator();
        const first = reader.interface.takeDelimiterInclusive('\n') catch |err| switch (err) {
            error.EndOfStream => return,
            else => return err,
        };
        var words = std.mem.tokenizeScalar(u8, first, ' ');
        _ = words.next() orelse return error.InvalidRequest;
        const path = try memory.dupe(u8, words.next() orelse return error.InvalidRequest);
        var headers: std.StringHashMap([]const u8) = .init(memory);
        while (true) {
            const line = std.mem.trim(u8, try reader.interface.takeDelimiterInclusive('\n'), "\r\n");
            if (line.len == 0) break;
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse return error.InvalidHeader;
            const key = try std.ascii.allocLowerString(memory, line[0..colon]);
            try headers.put(key, try memory.dupe(u8, std.mem.trim(u8, line[colon + 1 ..], " \t")));
        }
        if (headers.get("content-length")) |length| {
            const size = try std.fmt.parseInt(usize, length, 10);
            const body = try memory.alloc(u8, size);
            try reader.interface.readSliceAll(body);
        }
        var body: []const u8 = "";
        var status: []const u8 = "200 OK";
        if (std.mem.startsWith(u8, path, "/echo/")) body = path[6..]
        else if (std.mem.eql(u8, path, "/user-agent")) body = headers.get("user-agent") orelse ""
        else if (!std.mem.eql(u8, path, "/")) status = "404 Not Found";
        const encoding = if (false and std.mem.eql(u8, headers.get("accept-encoding") orelse "", "gzip")) "Content-Encoding: gzip\r\n" else "";
        const closing = std.ascii.eqlIgnoreCase(headers.get("connection") orelse "", "close");
        try writer.interface.print("HTTP/1.1 {s}\r\nContent-Type: text/plain\r\nContent-Length: {d}\r\n{s}{s}\r\n{s}", .{ status, body.len, encoding, if (closing) "Connection: close\r\n" else "", body });
        try writer.interface.flush();
        if (closing) return;
    }
}

pub fn main(init: std.process.Init) !void {
    const address = try net.IpAddress.parse("127.0.0.1", 4221);
    var server = try address.listen(init.io, .{ .reuse_address = true });
    defer server.deinit(init.io);
    while (true) {
        const client = try server.accept(init.io);
        defer client.close(init.io);
        serve(init.gpa, init.io, client) catch |err| std.debug.print("Client error: {}\n", .{err});
    }
}
