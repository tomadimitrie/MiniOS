pub const CS = struct {
    pub fn get() u16 {
        var cs: u16 = 0;
        asm volatile ("mov %%cs, %[ret]"
            : [ret] "=r" (cs),
        );
        return cs;
    }
};
