comptime {
    _ = @import("boot/boot.zig");
}

const gpio = @import("gpio.zig");
const uart = @import("uart.zig");

pub fn kernel_main() void {
    gpio.configureUART0();
    uart.configure();

    uart.write_slice("Hello, world!\r\n");

    while (true) {
        const char = uart.read();
        uart.write_byte(char);

        if (char == '\r') {
            uart.write_byte('\n');
        }
    }
}
