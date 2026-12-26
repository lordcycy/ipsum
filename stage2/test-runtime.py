#!/usr/bin/env python3
# test-runtime.py: prove the runtime blob works before the Ipsum
# compiler is written. It builds a tiny ELF by hand (in Python):
# the runtime, a data section holding the string "a", and a code
# section that starts the runtime up, makes the one-word list
# [a], shows it, and exits. It must print "[a]".
# This is a scaffolding check only, not part of the compiler.
import struct, subprocess, sys

RUNTIME = open("runtime.bin", "rb").read()
R = len(RUNTIME)
DATA_START = 0x400000 + 120 + R
D = 65536
CODE_START = DATA_START + D
MEMSZ = 24105912

# Addresses from the runtime link.
HEAP_START = 0x500000
HEAP_SIZE = 16777216
HEAP_PTR = 0x1500000
HEAP_END = 0x1500008
SERVER_FD = 0x1a47270
CONN_FD = 0x1a47278
HTTP_STATUS = 0x1a47280
PROG_DIR = 0x1528030
PROG_DIR_LEN = 0x1529030
CUR_ITEMS = 0x1500010
CUR_COUNT = 0x1510010
LAST_ANS = 0x1510018
HIST_WORD = 0x425c47
VALUE_NEW_WORD = 0x424ba2
CMD_SHOW = 0x423981

def mov_rax_imm64(v):
    return b"\x48\xb8" + struct.pack("<Q", v)

def mov_rdi_imm64(v):
    return b"\x48\xbf" + struct.pack("<Q", v)

def mov_rsi_imm32(v):
    return b"\xbe" + struct.pack("<I", v)

def mov_rdx_imm64(v):
    return b"\x48\xba" + struct.pack("<Q", v)

def mov_rcx_imm64(v):
    return b"\x48\xb9" + struct.pack("<Q", v)

def store_rax_abs(addr):
    # mov [abs64], rax
    return b"\x48\xa3" + struct.pack("<Q", addr)

def call_rax():
    return b"\xff\xd0"

code = b""
# --- startup: heap, file handles, program directory, empty list ---
code += mov_rax_imm64(HEAP_START) + store_rax_abs(HEAP_PTR)
code += mov_rax_imm64(HEAP_START + HEAP_SIZE) + store_rax_abs(HEAP_END)
# server_fd = -1, conn_fd = -1, http_status = 200
code += mov_rcx_imm64(SERVER_FD) + b"\x48\xc7\x01\xff\xff\xff\xff"
code += mov_rcx_imm64(CONN_FD) + b"\x48\xc7\x01\xff\xff\xff\xff"
code += mov_rcx_imm64(HTTP_STATUS) + b"\x48\xc7\x01\xc8\x00\x00\x00"
# prog_dir = ".", prog_dir_len = 1
code += mov_rcx_imm64(PROG_DIR) + b"\xc6\x01\x2e"
code += mov_rcx_imm64(PROG_DIR_LEN) + b"\x48\xc7\x01\x01\x00\x00\x00"
# cur_count = 0, last_ans = 0
code += mov_rcx_imm64(CUR_COUNT) + b"\x48\xc7\x01\x00\x00\x00\x00"
code += mov_rcx_imm64(LAST_ANS) + b"\x48\xc7\x01\x00\x00\x00\x00"
# --- make the word "a" (data section holds the byte 'a') ---
code += mov_rdi_imm64(DATA_START)
code += mov_rsi_imm32(1)
code += mov_rdx_imm64(HIST_WORD)
code += mov_rax_imm64(VALUE_NEW_WORD) + call_rax()
# cur_items[0] = the word, cur_count = 1
code += mov_rcx_imm64(CUR_ITEMS) + b"\x48\x89\x01"
code += mov_rcx_imm64(CUR_COUNT) + b"\x48\xc7\x01\x01\x00\x00\x00"
# --- show the list ---
code += mov_rax_imm64(CMD_SHOW) + call_rax()
# --- exit 0 ---
code += b"\xb8\x3c\x00\x00\x00\x31\xff\x0f\x05"

# Data section: the single byte 'a'.
data = b"a" + b"\x00" * (D - 1)

# ELF header + one program header (120 bytes).
ehdr = struct.pack(
    "<16sHHIQQQIHHHHHH",
    b"\x7fELF\x02\x01\x01\x00" + b"\x00" * 8,
    2, 62, 1, CODE_START, 64, 0, 0, 64, 56, 1, 0, 0, 0,
)
phdr = struct.pack(
    "<IIQQQQQQ", 1, 7, 0, 0x400000, 0x400000, 1048576, MEMSZ, 0x1000
)
out = ehdr + phdr + RUNTIME + data + code
out += b"\x00" * (1048576 - len(out))
open("/tmp/test-rt.elf", "wb").write(out)
print("wrote /tmp/test-rt.elf,", len(out), "bytes; code is", len(code), "bytes")
r = subprocess.run(["chmod", "+x", "/tmp/test-rt.elf"])
r = subprocess.run(["/tmp/test-rt.elf"], capture_output=True, text=True)
print("exit:", r.returncode)
print("stdout:", repr(r.stdout))
print("stderr:", repr(r.stderr))
print("expected: 'a\\n' (Show prints a single text value plainly, no brackets)")
print("MATCH" if r.stdout == "a\n" and r.returncode == 0 else "MISMATCH")
