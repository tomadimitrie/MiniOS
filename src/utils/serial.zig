const std = @import("std");
const x86 = @import("../arch/x86/instructions.zig");

pub const Serial = struct {
    const COM1 = 0x3f8;

    pub fn init() void {
        x86.outb(COM1 + 1, 0x00); // disable interrupts
        x86.outb(COM1 + 3, 0x80); // enable DLAB
        x86.outb(COM1 + 0, 0x03); // divisor = 3 (low)
        x86.outb(COM1 + 1, 0x00); // divisor = 3 (high)
        x86.outb(COM1 + 3, 0x03); // 8-bit length
        x86.outb(COM1 + 2, 0xc7); // enable FIFO
        x86.outb(COM1 + 4, 0x0b); // enable RTS and DTR
    }

    fn isTransmitEmpty() bool {
        return (x86.inb(COM1 + 5) & 0x20) != 0;
    }

    fn writeByte(byte: u8) void {
        while (!isTransmitEmpty()) {
            asm volatile ("pause");
        }
        x86.outb(COM1, byte);
    }

    pub fn print(bytes: []const u8) void {
        for (bytes) |byte| {
            if (byte == '\n') {
                writeByte('\r');
            }
            writeByte(byte);
        }
    }

    pub fn println(bytes: []const u8) void {
        print(bytes);
        print("\n");
    }

    pub fn logInfo(bytes: []const u8) void {
        print("[*] ");
        println(bytes);
    }

    pub fn logError(bytes: []const u8) void {
        print("[-] ");
        println(bytes);
    }

    pub fn logSuccess(bytes: []const u8) void {
        print("[+] ");
        println(bytes);
    }

    pub fn genericWriterFn(context: void, data: []const u8) error{}!usize {
        _ = context;
        print(data);
        return data.len;
    }

    pub fn stdLog(
        comptime level: std.log.Level,
        comptime scope: @TypeOf(.enum_literal),
        comptime format: []const u8,
        args: anytype,
    ) void {
        _ = scope;

        const prefix = switch (level) {
            .err => "[-] ",
            .warn => "[!] ",
            .info => "[*] ",
            .debug => "[^] ",
        };
        const serial = Serial.writer();

        serial.print(prefix ++ format ++ "\n", args) catch {};
    }

    pub fn writer() std.io.GenericWriter(void, error{}, genericWriterFn) {
        return .{ .context = {} };
    }
};
