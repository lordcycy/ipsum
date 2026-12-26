#!/usr/bin/env python3
# gen-emitters.py: build the byte-data files the Ipsum compiler
# reads. The compiler is written in Ipsum and never computes a
# routine address itself; this script reads the runtime's symbol
# table and bakes the addresses into small data files, so the
# compiler only has to copy bytes and fill in the few values it
# computes (data addresses, counts, lengths).
#
# Run from the stage2 directory, after ./build.sh. It reads
# runtime-layout.txt and runtime.elf, and writes:
#   header.json   the 120-byte ELF header + program header
#   init.json     the startup byte sequence (heap, handles, dir)
#   exit.json     the exit syscall sequence
#   call-<name>.json  one per routine: mov rax, ADDR; call rax
#   zeros-4k.json 4096 zero bytes, for padding
# All are JSON lists of byte numbers, so the compiler Opens them
# as data.
import json, struct, subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent

def load_layout():
    d = {}
    for line in (HERE / "runtime-layout.txt").read_text().splitlines():
        k, v = line.split("=", 1)
        d[k] = int(v)
    return d

def symbols():
    out = subprocess.run(["nm", str(HERE / "runtime.elf")],
                         capture_output=True, text=True, check=True).stdout
    syms = {}
    for line in out.splitlines():
        parts = line.split()
        if len(parts) == 3:
            addr, _kind, name = parts
            syms[name] = int(addr, 16)
    return syms

def write_json(name, byte_list):
    (HERE / name).write_text(json.dumps(list(byte_list)))
    print(f"wrote {name}: {len(byte_list)} bytes")

def mov_rax_imm64(v):
    return b"\x48\xb8" + struct.pack("<Q", v)

def mov_rdi_imm64(v):
    return b"\x48\xbf" + struct.pack("<Q", v)

def mov_rsi_imm32(v):
    return b"\xbe" + struct.pack("<I", v)

def mov_rdx_imm64(v):
    return b"\x48\xba" + struct.pack("<Q", v)

def mov_rsi_imm64(v):
    return b"\x48\xbe" + struct.pack("<Q", v)

def mov_r10_imm64(v):
    return b"\x49\xba" + struct.pack("<Q", v)

def mov_r8_imm64(v):
    return b"\x49\xb8" + struct.pack("<Q", v)

def mov_rcx_imm64(v):
    return b"\x48\xb9" + struct.pack("<Q", v)

def store_rax_abs(addr):
    return b"\x48\xa3" + struct.pack("<Q", addr)

def mov_qword_rcx_imm32(v):
    # mov qword [rcx], imm32
    return b"\x48\xc7\x01" + struct.pack("<i", v)

def mov_byte_rcx_imm8(v):
    # mov byte [rcx], imm8
    return b"\xc6\x01" + struct.pack("<B", v)

def main():
    lay = load_layout()
    syms = symbols()
    R = lay["R"]
    # Interleaved layout: there is no separate data section. The
    # code section starts right after the runtime, and each line's
    # data sits right after that line's code, skipped by a jump.
    # So the entry point is the start of the code section.
    CODE_START = 0x400000 + 120 + R
    MEMSZ = lay["MEMSZ"]

    # --- ELF header + program header (120 bytes) ---
    ehdr = struct.pack(
        "<16sHHIQQQIHHHHHH",
        b"\x7fELF\x02\x01\x01\x00" + b"\x00" * 8,
        2, 62, 1, CODE_START, 64, 0, 0, 64, 56, 1, 0, 0, 0,
    )
    phdr = struct.pack(
        "<IIQQQQQQ", 1, 7, 0, 0x400000, 0x400000, 1048576, MEMSZ, 0x1000
    )
    write_json("header.json", ehdr + phdr)

    # --- startup sequence (fixed addresses) ---
    heap_start = syms["heap_start"]
    heap_ptr = syms["heap_ptr"]
    heap_end = syms["heap_end"]
    server_fd = syms["server_fd"]
    conn_fd = syms["conn_fd"]
    http_status = syms["http_status"]
    prog_dir = syms["prog_dir"]
    prog_dir_len = syms["prog_dir_len"]
    cur_count = syms["cur_count"]
    last_ans = syms["last_ans"]
    HEAP_SIZE = 6442450944
    # Map the heap: a large anonymous region, demand-paged (see
    # seed.s _start). The heap is not a .bss reservation any more:
    # a multi-GB .bss breaks RIP-relative addressing, and the
    # compiler compiling itself needs several GB of heap.
    # mmap(0, HEAP_SIZE, PROT_READ|PROT_WRITE,
    #      MAP_PRIVATE|MAP_ANONYMOUS, -1, 0). rax is the base.
    # A failed mmap returns -1; then heap_ptr is -1 and the first
    # alloc fails cleanly with "I ran out of memory".
    init = b""
    init += b"\x31\xff"                      # xor rdi, rdi (addr 0)
    init += mov_rsi_imm64(HEAP_SIZE)        # rsi = length
    init += mov_rdx_imm64(3)                # rdx = prot RW
    init += mov_r10_imm64(0x22)             # r10 = private|anon
    init += mov_r8_imm64(0xffffffffffffffff)  # r8 = fd -1
    init += b"\x4d\x31\xc9"                  # xor r9, r9 (offset 0)
    init += mov_rax_imm64(9)                # rax = SYS_MMAP
    init += b"\x0f\x05"                      # syscall
    init += b"\x48\x89\xc2"                  # mov rdx, rax (save base)
    init += store_rax_abs(heap_start)       # heap_start = base
    init += store_rax_abs(heap_ptr)         # heap_ptr = base
    init += mov_rax_imm64(HEAP_SIZE)        # rax = size
    init += b"\x48\x01\xd0"                  # add rax, rdx (base+size)
    init += store_rax_abs(heap_end)         # heap_end = base + size
    # Set up the working lists: the five list arrays, the store's
    # limits from the machine's memory, and the store's line and
    # chunk buffers. The interpreter's _start does this inline; a
    # compiled program calls rt_init_lists instead, after the heap.
    init += mov_rax_imm64(syms["rt_init_lists"]) + b"\xff\xd0"
    init += mov_rcx_imm64(server_fd) + mov_qword_rcx_imm32(-1)
    init += mov_rcx_imm64(conn_fd) + mov_qword_rcx_imm32(-1)
    init += mov_rcx_imm64(http_status) + mov_qword_rcx_imm32(200)
    init += mov_rcx_imm64(prog_dir) + mov_byte_rcx_imm8(ord("."))
    init += mov_rcx_imm64(prog_dir_len) + mov_qword_rcx_imm32(1)
    init += mov_rcx_imm64(cur_count) + mov_qword_rcx_imm32(0)
    init += mov_rcx_imm64(last_ans) + mov_qword_rcx_imm32(0)
    write_json("init.json", init)
    # The startup's length, for the compiler: it starts its code
    # position here, so every line's data address comes out right.
    # Written out (not hardcoded in the compiler) so the length
    # stays correct when the startup changes.
    write_json("initlen.json", [len(init)])

    # --- exit sequence: exit(0) ---
    write_json("exit.json", b"\xb8\x3c\x00\x00\x00\x31\xff\x0f\x05")

    # --- call templates: mov rax, ADDR; call rax ---
    routines = [
        "rt_setup_words", "rt_set_one", "word_in_list",
        "parse_list_line", "ask", "ask_math",
        "value_new_word", "value_new_list", "alloc",
        "print_cstr", "print_newline",
        "cmd_keep_fn", "cmd_remove_fn", "cmd_find_fn",
        "cmd_first_fn", "cmd_last_fn", "cmd_get_fn",
        "cmd_count_fn", "cmd_take_fn", "cmd_sum_fn",
        "cmd_bytes_fn", "cmd_length_fn", "cmd_codes_fn",
        "cmd_sort_fn", "cmd_reverse_fn", "cmd_shuffle_fn",
        "cmd_add_fn", "cmd_join_fn", "cmd_split_fn",
        "cmd_gather_fn", "cmd_flatten_fn", "cmd_make_fn",
        "cmd_change_fn", "cmd_replace_fn", "cmd_open_fn",
        "cmd_store_fn", "cmd_load_fn", "cmd_link_fn",
        "cmd_linked_fn", "cmd_show_fn", "cmd_say_fn",
        "cmd_not_fn", "cmd_and_fn", "cmd_or_fn", "cmd_match_fn",
        "cmd_copy_fn", "cmd_run_fn",
        "word_in_list",
    ]
    for name in routines:
        addr = syms[name]
        short = name
        if short.endswith("_fn"):
            short = short[:-3]
        write_json(f"call-{short}.json",
                   mov_rax_imm64(addr) + b"\xff\xd0")

    # --- constants the compiler reads: code start, memory size,
    # and the history strings for values it makes ---
    write_json("consts.json", [
        CODE_START, MEMSZ,
        syms["hist_word"], syms["hist_quoted"], syms["hist_list"],
        syms["cur_count"],
    ])

    # --- zeros chunk for padding ---
    write_json("zeros-4k.json", bytes(4096))
    print(f"CODE_START=0x{CODE_START:x} R={R}")

if __name__ == "__main__":
    main()
