const root = @import("root");

export fn __zig_init() noreturn {
    root.kernel_main();

    while (true) {
        asm volatile ("wfe");
    }
}
