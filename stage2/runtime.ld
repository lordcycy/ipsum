/* Linker script for the Ipsum runtime blob.
 * The runtime is code and read-only data that the compiler copies
 * into the output file. It is linked to a fixed address so the
 * compiler knows where every routine lives.
 *
 * .text and .rodata go at 0x400078: that is the start of the
 * output segment (0x400000) plus the 120-byte ELF header and
 * program header. The compiler lays the runtime bytes there.
 *
 * .bss goes at 0x500000, right after the 1 MB output file.
 * The output file is 1 MB, so the file content occupies
 * 0x400000..0x500000. The runtime's .bss (the heap, the file
 * buffers, the working list) must NOT overlap the data and code
 * sections the compiler lays after the runtime, so it lives in
 * memory just past the end of the file. The output ELF's program
 * header sets the segment's memory size to cover it, and the
 * kernel zero-fills it. Nothing of .bss is stored in the file.
 */
SECTIONS {
    . = 0x400078;
    .text : {
        *(.text)
        *(.text.*)
    }
    .rodata : {
        *(.rodata)
        *(.rodata.*)
    }
    . = 0x500000;
    .bss : {
        *(.bss)
        *(.bss.*)
        *(COMMON)
    }
}
