const IDT = @import("../../core/idt.zig");

pub inline fn inb(port: u16) u8 {
    return asm volatile ("inb %[port], %[result]"
        : [result] "={al}" (-> u8),
        : [port] "N{dx}" (port),
    );
}

pub inline fn outb(port: u16, value: u8) void {
    asm volatile ("outb %[value], %[port]"
        :
        : [value] "{al}" (value),
          [port] "N{dx}" (port),
    );
}

pub fn cpuid(leaf: u32) struct {
    eax: u32,
    ebx: u32,
    ecx: u32,
    edx: u32,
} {
    var eax: u32 = undefined;
    var ebx: u32 = undefined;
    var ecx: u32 = undefined;
    var edx: u32 = undefined;
    asm volatile ("cpuid"
        : [eax] "={eax}" (eax),
          [ebx] "={ebx}" (ebx),
          [ecx] "={ecx}" (ecx),
          [edx] "={edx}" (edx),
        : [leaf] "{eax}" (leaf),
          [count] "{ecx}" (0),
    );
    return .{
        .eax = eax,
        .ebx = ebx,
        .ecx = ecx,
        .edx = edx,
    };
}

pub fn loadIdt(idt: *const IDT.InterruptDescriptorTable) void {
    const idtr = IDT.InterruptDescriptorTableRegister{
        .limit = @as(u16, @sizeOf(IDT.InterruptDescriptorTable) - 1),
        .base = idt,
    };
    asm volatile ("lidt (%[ptr])"
        :
        : [ptr] "r" (&idtr),
        : .{ .memory = true });
}

pub fn enableInterrupts() void {
    asm volatile ("sti");
}
