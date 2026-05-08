const CS = @import("../arch/x86/registers.zig").CS;
const std = @import("std");
const instructions = @import("../arch/x86/instructions.zig");
const TSS = @import("./tss.zig");

pub const InterruptStackFrame = packed struct {
    rip: u64,
    cs: u64,
    rflags: u64,
    rsp: u64,
    ss: u64,

    pub fn format(self: @This(), writer: anytype) !void {
        try writer.print("-- Address: 0x{X}\n", .{self.rip});
        try writer.print("-- CS: 0x{X}\n", .{self.cs});
        try writer.print("-- RFLAGS: 0x{X}\n", .{self.rflags});
        try writer.print("-- RSP: 0x{X}\n", .{self.rsp});
        try writer.print("-- SS: 0x{X}\n", .{self.ss});
    }
};

pub fn InterruptDescriptor(comptime has_error: bool) type {
    return packed struct(u128) {
        offset_low: u16 = 0,
        selector: u16 = 0,
        type_attributes: packed struct(u16) {
            ist_index: u3 = 0b000,
            reserved: u5 = 0b00000,
            gate: u1 = 0b0,
            one: u3 = 0b111,
            zero: u1 = 0b0,
            dpl: u2 = 0b00,
            present: u1 = 0b0,
        } = .{},
        offset_mid: u16 = 0,
        offset_high: u32 = 0,
        zero: u32 = 0,

        pub const Handler = if (has_error)
            *const fn (frame: *InterruptStackFrame, error_code: usize) callconv(.{ .x86_64_interrupt = .{} }) void
        else
            *const fn (frame: *InterruptStackFrame) callconv(.{ .x86_64_interrupt = .{} }) void;

        pub fn new(handler: Handler) @This() {
            const addr = @intFromPtr(handler);

            return .{
                .offset_low = @as(u16, @truncate(addr)),
                .selector = CS.get(),
                .type_attributes = .{
                    .present = 1,
                },
                .offset_mid = @as(u16, @truncate(addr >> 16)),
                .offset_high = @as(u32, @truncate(addr >> 32)),
            };
        }
    };
}

pub const InterruptDescriptorTableRegister = packed struct {
    limit: u16,
    base: *const InterruptDescriptorTable,
};

pub const InterruptDescriptorTable = extern struct {
    divide_error: InterruptDescriptor(false) = .{}, // 0
    debug: InterruptDescriptor(false) = .{}, // 1
    non_maskable_interrupt: InterruptDescriptor(false) = .{}, // 2
    breakpoint: InterruptDescriptor(false) = .{}, // 3
    overflow: InterruptDescriptor(false) = .{}, // 4
    bound_range_exceeded: InterruptDescriptor(false) = .{}, // 5
    invalid_opcode: InterruptDescriptor(false) = .{}, // 6
    device_not_available: InterruptDescriptor(false) = .{}, // 7
    double_fault: InterruptDescriptor(true) = .{}, // 8 (Pushes Error Code)
    coprocessor_segment_overrun: InterruptDescriptor(false) = .{}, // 9
    invalid_tss: InterruptDescriptor(true) = .{}, // 10 (Pushes Error Code)
    segment_not_present: InterruptDescriptor(true) = .{}, // 11 (Pushes Error Code)
    stack_segment_fault: InterruptDescriptor(true) = .{}, // 12 (Pushes Error Code)
    general_protection_fault: InterruptDescriptor(true) = .{}, // 13 (Pushes Error Code)
    page_fault: InterruptDescriptor(true) = .{}, // 14 (Pushes Error Code)
    reserved_1: InterruptDescriptor(false) = .{}, // 15
    x87_floating_point: InterruptDescriptor(false) = .{}, // 16
    alignment_check: InterruptDescriptor(true) = .{}, // 17 (Pushes Error Code)
    machine_check: InterruptDescriptor(false) = .{}, // 18
    simd_floating_point: InterruptDescriptor(false) = .{}, // 19
    virtualization: InterruptDescriptor(false) = .{}, // 20
    cp_protection_exception: InterruptDescriptor(true) = .{}, // 21 (Pushes Error Code)
    reserved_2: [6]InterruptDescriptor(false) = [_]InterruptDescriptor(false){.{}} ** 6, // 22-27
    hv_injection_exception: InterruptDescriptor(false) = .{}, // 28
    vmm_communication_exception: InterruptDescriptor(true) = .{}, // 29 (Pushes Error Code)
    security_exception: InterruptDescriptor(true) = .{}, // 30 (Pushes Error Code)
    reserved_3: InterruptDescriptor(false) = .{}, // 31

    // Hardware interrupts (IRQs) never push error codes
    interrupts: [224]InterruptDescriptor(false) = [_]InterruptDescriptor(false){.{}} ** 224,
};

var global_idt = InterruptDescriptorTable{};

const DOUBLE_FAULT_STACK_SIZE: usize = 4096 * 5;
const DOUBLE_FAULT_STACK: [DOUBLE_FAULT_STACK_SIZE]u8 = [_]u8{0} ** DOUBLE_FAULT_STACK_SIZE;

var global_tss = TSS.TaskStateSegment{ .interrupt_stack_table = init: {
    var values = [_]i32{0} ** 7;

    values[0] = double_fault_init: {
        const stack_start = &DOUBLE_FAULT_STACK;
        const stack_end = stack_start + DOUBLE_FAULT_STACK_SIZE;

        break :double_fault_init stack_end;
    };

    break :init values;
} };

pub fn init() void {
    global_idt.breakpoint = .new(breakpointHandler);
    global_idt.double_fault = .new(doubleFaultHandler);
    instructions.loadIdt(&global_idt);
    instructions.enableInterrupts();
}

fn breakpointHandler(frame: *InterruptStackFrame) callconv(.{ .x86_64_interrupt = .{} }) void {
    std.log.info("***** Breakpoint *****", .{});
    std.log.info("{f}", .{frame});
}

fn doubleFaultHandler(frame: *InterruptStackFrame, error_code: usize) callconv(.{ .x86_64_interrupt = .{} }) void {
    std.log.info("***** Double fault ({}) *****", .{error_code});
    std.log.info("{f}", .{frame});

    while (true) {
        asm volatile ("hlt");
    }
}
