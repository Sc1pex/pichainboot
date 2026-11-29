const mmio = @import("mmio.zig");
const zr = @import("zregs");

const DR = zr.Register(32, struct {
    data: zr.Field(0, 8, .RW),
    fe: zr.Field(8, 1, .RO),
    pe: zr.Field(9, 1, .RO),
    be: zr.Field(10, 1, .RO),
    oe: zr.Field(11, 1, .RO),
});

const FR = zr.Register(32, struct {
    cts: zr.Field(0, 1, .RO),
    dsr: zr.Field(1, 1, .RO),
    dcd: zr.Field(2, 1, .RO),
    busy: zr.Field(3, 1, .RO),
    rxfe: zr.Field(4, 1, .RO),
    txff: zr.Field(5, 1, .RO),
    rxff: zr.Field(6, 1, .RO),
    txfe: zr.Field(7, 1, .RO),
});

const IBRD = zr.Register(32, struct {
    divint: zr.Field(0, 16, .RW),
});

const FBRD = zr.Register(32, struct {
    divfrac: zr.Field(0, 6, .RW),
});

const LCRH = zr.Register(32, struct {
    brk: zr.Field(0, 1, .RW),
    pen: zr.Field(1, 1, .RW),
    eps: zr.Field(2, 1, .RW),
    stp2: zr.Field(3, 1, .RW),
    fen: zr.Field(4, 1, .RW),
    wlen: zr.FieldWithValues(5, 2, .RW, enum(u2) {
        bits5 = 0b00,
        bits6 = 0b01,
        bits7 = 0b10,
        bits8 = 0b11,
    }),
    sps: zr.Field(7, 1, .RW),
});

const CR = zr.Register(32, struct {
    uarten: zr.Field(0, 1, .RW),
    lbe: zr.Field(7, 1, .RW),
    txe: zr.Field(8, 1, .RW),
    rxe: zr.Field(9, 1, .RW),
    rts: zr.Field(11, 1, .RW),
    rtsen: zr.Field(14, 1, .RW),
    ctsen: zr.Field(15, 1, .RW),
});

const ICR = zr.Register(32, struct {
    // all fields are write 1 to clear
    rimic: zr.Field(0, 1, .WO),
    ctsmic: zr.Field(1, 1, .WO),
    dcdmic: zr.Field(2, 1, .WO),
    dsrmic: zr.Field(3, 1, .WO),
    rxic: zr.Field(4, 1, .WO),
    txic: zr.Field(5, 1, .WO),
    rtic: zr.Field(6, 1, .WO),
    feic: zr.Field(7, 1, .WO),
    peic: zr.Field(8, 1, .WO),
    beic: zr.Field(9, 1, .WO),
    oeic: zr.Field(10, 1, .WO),
});

const Uart0 = zr.RegisterMap(&.{
    .{ "dr", 0x00, DR },
    .{ "fr", 0x18, FR },
    .{ "ibrd", 0x24, IBRD },
    .{ "fbrd", 0x28, FBRD },
    .{ "lcrh", 0x2C, LCRH },
    .{ "cr", 0x30, CR },
    .{ "icr", 0x44, ICR },
});

const uart0: *volatile Uart0 = @ptrFromInt(mmio.UART0_BASE);

pub fn configure() void {
    mmio.writeBarrier();
    defer mmio.readBarrier();

    uart0.cr.write(.{
        .uarten = 0,
        .lbe = 0,
        .txe = 0,
        .rxe = 0,
        .rts = 0,
        .rtsen = 0,
        .ctsen = 0,
    });
    // Wait for any pending transmission to complete
    while ((uart0.fr.read().busy) != 0) {}

    // Clear all interrupts
    uart0.icr.write(.{
        .rimic = 1,
        .ctsmic = 1,
        .dcdmic = 1,
        .dsrmic = 1,
        .rxic = 1,
        .txic = 1,
        .rtic = 1,
        .feic = 1,
        .peic = 1,
        .beic = 1,
        .oeic = 1,
    });

    const divisors = calculateBaudDivisors(UART_CLK, BAUD_RATE);
    uart0.ibrd.write(.{ .divint = divisors.ibrd });
    uart0.fbrd.write(.{ .divfrac = divisors.fbrd });

    // Set line control
    uart0.lcrh.modify(.{
        .wlen = .bits8,
        .fen = 1,
    });

    // Enable UART
    uart0.cr.modify(.{
        .uarten = 1,
        .txe = 1,
        .rxe = 1,
        .rtsen = 1,
        .ctsen = 1,
    });
}

fn write(byte: u8) void {
    // Wait until transmit FIFO is not full
    while (uart0.fr.read().txff != 0) {}

    uart0.dr.write(.{ .data = byte });
}

pub fn write_byte(byte: u8) void {
    mmio.writeBarrier();
    write(byte);
    mmio.readBarrier();
}

pub fn write_slice(slice: []const u8) void {
    mmio.writeBarrier();
    defer mmio.readBarrier();

    for (slice) |byte| {
        write(byte);
    }
}

pub fn read() u8 {
    mmio.writeBarrier();
    defer mmio.readBarrier();

    // Wait until receive FIFO is not empty
    while (uart0.fr.read().rxfe != 0) {}

    return uart0.dr.read().data;
}

pub fn read_noblock() ?u8 {
    mmio.writeBarrier();
    defer mmio.readBarrier();

    // If receive FIFO is empty, there is no data
    if (uart0.fr.read().rxfe != 0) {
        return null;
    }

    return uart0.dr.read().data;
}

const UART_CLK = 48_000_000;
const BAUD_RATE = 115200;

const BaudDivisors = struct {
    ibrd: u16,
    fbrd: u6,
};

fn calculateBaudDivisors(comptime clock: u32, comptime baud: u32) BaudDivisors {
    const denom = 16 * baud;
    const ibrd = clock / denom;
    const remainder = clock % denom;
    const fbrd = ((remainder * 64) + (denom / 2)) / denom;
    return .{ .ibrd = ibrd, .fbrd = fbrd };
}
