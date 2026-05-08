const std = @import("std");
const uefi = std.os.uefi;
const x86 = @import("arch/x86/instructions.zig");

const Serial = @import("utils/serial.zig").Serial;

const IDT = @import("core/idt.zig");

pub const std_options: std.Options = .{
    .logFn = Serial.stdLog,
};

pub fn main() void {
    const boot_services = uefi.system_table.boot_services.?;

    const gop = (boot_services.locateProtocol(uefi.protocol.GraphicsOutput, null) catch return) orelse return;

    var memory: uefi.tables.MemoryMapSlice = undefined;

    while (true) {
        const memory_info = boot_services.getMemoryMapInfo() catch return;
        const size = (memory_info.len + 4) * memory_info.descriptor_size;
        const addr = boot_services.allocatePool(.boot_services_data, size) catch return;
        memory = boot_services.getMemoryMap(addr) catch |err| {
            _ = boot_services.freePool(addr.ptr) catch {};
            if (err == error.BufferTooSmall) {
                continue;
            }
            return;
        };
        boot_services.exitBootServices(uefi.handle, memory.info.key) catch {
            _ = boot_services.freePool(addr.ptr) catch {};
            continue;
        };
        break;
    }

    Serial.init();
    std.log.info("Boot services exited", .{});

    printInfo(&memory, gop);

    IDT.init();

    asm volatile ("int3");

    // const a: *i32 = @ptrFromInt(0xfffffffffffffff0);
    // a.* = 0x41;

    a();

    std.log.info("Did not crash", .{});

    while (true) {
        asm volatile ("hlt");
    }
}

fn a() void {
    a();
}

fn printInfo(memory: *uefi.tables.MemoryMapSlice, gop: *uefi.protocol.GraphicsOutput) void {
    const gop_info = gop.mode.info;
    const frame: [*]u32 = @ptrFromInt(gop.mode.frame_buffer_base);

    std.log.info("----- Memory map -----", .{});
    std.log.info("{s:<25} | {s:<16} | {s:<12}", .{ "Type", "Physical Start", "Pages" });
    {
        var total_pages: usize = 0;
        var i: usize = 0;
        while (i < memory.info.len) : (i += 1) {
            const desc = memory.getUnchecked(i);
            std.log.info("{s:<25} | 0x{X:0>16} | {d:<12}", .{
                @tagName(desc.type),
                desc.physical_start,
                desc.number_of_pages,
            });

            if (desc.type == .conventional_memory) {
                total_pages += desc.number_of_pages;
            }
        }
        std.log.info("Usable RAM: {d} MiB", .{(total_pages * 4096) / 1024 / 1024});
    }

    std.log.info("----- Graphics -----", .{});
    std.log.info("Resolution: {d}x{d}", .{ gop_info.horizontal_resolution, gop_info.vertical_resolution });
    std.log.info("Scanline: {d} pixels", .{gop_info.pixels_per_scan_line});
    std.log.info("Framebuffer address: 0x{X}", .{gop.mode.frame_buffer_base});
    std.log.info("Framebuffer size: {d} MiB", .{gop.mode.frame_buffer_size / 1024 / 1024});
    std.log.info("Format: {s}", .{switch (gop_info.pixel_format) {
        .red_green_blue_reserved_8_bit_per_color => "RGBR (8-bit)",
        .blue_green_red_reserved_8_bit_per_color => "BGRR (8-bit)",
        .bit_mask => "Bitmask",
        .blt_only => "Bitonly",
    }});

    std.log.info("----- CPU -----", .{});
    const vendorRes = x86.cpuid(0);
    var vendor: [12]u8 = undefined;
    std.mem.writeInt(u32, vendor[0..4], vendorRes.ebx, .little);
    std.mem.writeInt(u32, vendor[4..8], vendorRes.edx, .little);
    std.mem.writeInt(u32, vendor[8..12], vendorRes.ecx, .little);
    std.log.info("Vendor: {s}", .{vendor});
    {
        var brand = [_]u8{0} ** 48;
        var i: u32 = 0;
        while (i < 3) : (i += 1) {
            const res = x86.cpuid(0x80000002 + i);
            const offset = i * 16;
            std.mem.writeInt(u32, brand[(offset + 0)..][0..4], res.eax, .little);
            std.mem.writeInt(u32, brand[(offset + 4)..][0..4], res.ebx, .little);
            std.mem.writeInt(u32, brand[(offset + 8)..][0..4], res.ecx, .little);
            std.mem.writeInt(u32, brand[(offset + 12)..][0..4], res.edx, .little);
        }
        std.log.info("Brand: {s}", .{std.mem.sliceTo(&brand, 0)});
    }

    for (0..gop_info.vertical_resolution) |y| {
        for (0..gop_info.horizontal_resolution) |x| {
            const offset = y * gop_info.pixels_per_scan_line + x;
            const r: u32 = 128;
            const g: u32 = 0;
            const b: u32 = 128;

            frame[offset] = (r << 16) | (g << 8) | b;
        }
    }

    std.log.info("---------------", .{});
}
