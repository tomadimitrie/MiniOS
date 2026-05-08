pub const TaskStateSegment = packed struct {
    reserved_1: u32 = 0,
    privilege_stack_table: [3]usize,
    reserved_2: u64 = 0,
    interrupt_stack_table: [7]usize,
    reserved_3: u64 = 0,
    reserved_4: u16 = 0,
    iomap_base: u16 = 0,
};
