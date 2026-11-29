.section .text.boot

.macro loadabs64 reg, symbol
    movz \reg, #:abs_g0_nc:\symbol
    movk \reg, #:abs_g1_nc:\symbol
    movk \reg, #:abs_g2_nc:\symbol
    movk \reg, #:abs_g3:\symbol
.endm

.global _start
_start:
    loadabs64 x1, __load_addr
    loadabs64 x2, __bin_start
    loadabs64 x3, __bin_end

1:
    cmp x2, x3
    b.hs 2f
    ldp x4, x5, [x1], #16
    stp x4, x5, [x2], #16
    b 1b

2:
    // Wait for all read/write operations to complete
    dsb sy
    // Invalidate the I-Cache
    ic iallu
    dsb sy
    // Flush the pipeline
    isb

    mov x1, #0x80000
    mov sp, x1

    // Clean bss
    loadabs64 x1, __bss_start
    loadabs64 x2, __bss_end
3:
    cmp  x1, x2
    b.hs 4f
    stp  xzr, xzr, [x1], #16
    b    3b
4:

    loadabs64 x1, __zig_init
    br x1
