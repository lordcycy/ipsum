# ==================================================================
# seed.s — the Ipsum seed, Stage 0.
#
# A minimal Ipsum interpreter, written directly in x86-64 assembly
# for Linux. No host language, no C library, no libc. Only Linux
# system calls: read, write, open, close, exit, clock_gettime.
#
# It reads an Ipsum program file given on the command line and runs
# it. It keeps one working list in memory. Start with the list, then
# direct it or ask it.
#
# How to build:
#   ./build.sh
# That assembles this file with `as` and links it with `ld`.
# The result is an executable named `ipsum`.
#
# How to run:
#   ./ipsum program.ipsum
#
# How it is laid out (plain English):
# - Values: every value is a small record in memory. It holds its
#   text (for a word or a number), or its items (for a list), plus
#   a short history ("where it came from") and the time it was made.
# - The working list: an array of value pointers, and a count.
# - Memory: one big heap, handed out from the front, never freed.
#   Programs are short, and the interpreter exits when done, so
#   there is nothing to clean up.
# - Lines: the program is read whole, split into lines, and each
#   line is run. A line is data (a list), a directive (first word
#   is the command), or a question (ends with ?).
# ==================================================================

# --- System call numbers (Linux x86-64) ---
.equ SYS_READ, 0
.equ SYS_WRITE, 1
.equ SYS_OPEN, 2
.equ SYS_CLOSE, 3
.equ SYS_POLL, 7
.equ SYS_CHMOD, 90
.equ SYS_MMAP, 9
.equ SYS_EXIT, 60
.equ SYS_SOCKET, 41
.equ SYS_ACCEPT, 43
.equ SYS_SENDTO, 44
.equ SYS_RECVFROM, 45
.equ SYS_BIND, 49
.equ SYS_LISTEN, 50
.equ SYS_SETSOCKOPT, 54
.equ SYS_CLOCK_GETTIME, 228
.equ SYS_RT_SIGACTION, 13
.equ SIGPIPE, 13
.equ SIG_IGN, 1

# --- open() flags ---
.equ O_RDONLY, 0
.equ O_WRONLY, 1
.equ O_CREAT, 64
.equ O_TRUNC, 512
.equ O_APPEND, 1024

.equ STDOUT, 1
.equ STDERR, 2

# --- Sockets ---
.equ AF_INET, 2
.equ SOCK_STREAM, 1
.equ SOL_SOCKET, 1
.equ SO_REUSEADDR, 2
.equ POLLIN, 1

# --- Sizes ---
.equ HEAP_SIZE, 6442450944      # 6 GB of heap, mapped at run time
.equ FILE_BUF_SIZE, 4194304     # 4 MB: the biggest program file we read
.equ MAX_LIST, 8192             # most items the working list can hold
.equ MAX_LINKS, 4096            # most links we can store
.equ MAX_WORDS, 256             # most words in one line
.equ LINE_BUF_SIZE, 8192        # one line, at most
.equ SCRATCH_SIZE, 8192         # scratch buffers for value text
.equ REQ_BUF_SIZE, 65536        # the biggest request we read
.equ MAX_REQ_SIZE, REQ_BUF_SIZE # the biggest request, headers + body: over this gets 413
.equ MAX_CONN, 8                # most connections waiting to be accepted (listen backlog)
.equ MAX_FIELD, 4095           # most bytes of one decoded field or path piece
.equ BODY_BUF_SIZE, 262144      # the biggest page body we send
.equ RESP_BUF_SIZE, 262144      # the biggest whole response we send
.equ MAX_BODY, 261632           # the biggest body: leaves room for headers

# ==================================================================
# Read-only data: the fixed strings we print.
# ==================================================================
    .section .rodata
msg_usage:
    .asciz "usage: ipsum program.ipsum\n"
msg_no_open:
    .asciz "cannot open: "
msg_unknown_cmd:
    .asciz "I do not know the command: "
msg_no_understand:
    .asciz "I do not understand: "
msg_no_understand_link:
    .asciz "I do not understand the link: link "
msg_no_understand_linked:
    .asciz "I do not understand: linked "
msg_no_understand_loop:
    .asciz "I do not understand the loop: "
msg_no_understand_if:
    .asciz "I do not understand the if: "
msg_no_understand_join:
    .asciz "I do not understand the join: join "
msg_no_understand_split:
    .asciz "I do not understand the split: split "
msg_listening:
    .asciz "listening"
msg_serving:
    .asciz "serving"
# Web serving: the failure messages. A failed web command gives
# neither AND prints its message, like any failed command.
msg_no_understand_listen:
    .asciz "I do not understand the listen: listen "
msg_no_understand_set:
    .asciz "I do not understand the set: Set "
msg_set_prefix:
    .asciz "I do not understand the set: "
msg_set_no_limit:
    .asciz "I do not know the limit: "
str_is_not_number:
    .asciz " is not a number"
str_at_least_1:
    .asciz " must be at least 1"
str_no_more_than:
    .asciz " cannot be more than "
msg_no_listen:
    .asciz "I cannot listen on port "
msg_no_accept:
    .asciz "I cannot accept a visitor"
msg_no_request:
    .asciz "I do not understand the request from the visitor"
msg_slow_visitor:
    .asciz "I waited too long for the visitor"
msg_request_too_big:
    .asciz "The request is too big"
msg_no_write:
    .asciz "I cannot write to the visitor"
msg_page_too_big:
    .asciz "I cannot write the page: it is too big"
msg_out_of_memory:
    .asciz "I ran out of memory"
msg_no_understand_match:
    .asciz "I do not understand the match: match "
# Numbers as data (for the compiler): Take, Sum, Bytes, Length,
# Store bytes. A failed command gives neither AND prints its
# message, like any failed command.
str_answer:
    .asciz "answer"
str_bytes:
    .asciz "bytes"
str_first:
    .asciz "first"
str_rest:
    .asciz "rest"
msg_no_answer:
    .asciz "I do not know the answer: nothing was asked"
msg_bytes_no_file:
    .asciz "I do not know the file: Store bytes needs a name"
msg_bytes_bad:
    .asciz "I do not understand the bytes: "
msg_not_byte:
    .asciz " is not a byte"
msg_not_number:
    .asciz " is not a number"
msg_bytes_big:
    .asciz "I do not understand the bytes: too many"
# Hash: SHA-256 of the working list's bytes. A failed Hash gives
# neither AND prints its message, like any failed command.
msg_no_understand_hash:
    .asciz "I do not understand the hash: "
# Copy and append (for building a file piece by piece).
str_append:
    .asciz "append"
str_to:
    .asciz "to"
msg_no_understand_copy:
    .asciz "I do not understand the copy: Copy [source] to [destination]"
msg_no_copy_src:
    .asciz "I do not know the file: "
# The fixed page for a path with no route. Plain, no Date header,
# so the bytes are the same every time.
str_404_page:
    .asciz "<html><head><title>Not found</title></head><body><h1>Not found</h1><p>The page was not found.</p></body></html>"
# The page for a report submission that fails validation: plain, no
# data stored. The same text is in the Python interpreter, so both
# answer a bad submission byte-for-byte.
str_400_page:
    .asciz "<html><head><title>Bad report</title></head><body><h1>Bad report</h1><p>The report was not accepted: fill in every field (phone, name, corner, asked, got, description) and do not repeat a field.</p></body></html>"
# The pieces of an HTTP response. No Date header is ever sent.
str_http_11:
    .asciz "HTTP/1.1 "
str_200:
    .asciz "200 OK"
str_404:
    .asciz "404 Not Found"
str_400:
    .asciz "400 Bad Request"
str_413:
    .asciz "413 Content Too Large"
# The whole 413 answer, sent as one fixed block when a request is
# over MAX_REQ_SIZE: status, headers, and a short page. The page
# is 107 bytes, which is the Content-Length below.
str_413_response:
    .asciz "HTTP/1.1 413 Content Too Large\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: 107\r\nConnection: close\r\n\r\n<html><head><title>Too big</title></head><body><h1>Too big</h1><p>The request is too big.</p></body></html>"
str_content_type:
    .asciz "Content-Type: text/html; charset=utf-8"
str_content_length:
    .asciz "Content-Length: "
str_connection_close:
    .asciz "Connection: close"
str_crlf:
    .asciz "\r\n"
str_crlf2:
    .asciz "\r\n\r\n"
# Header names, lowercase, without the colon (the search adds it).
str_content_length_name:
    .asciz "content-length"
str_content_type_name:
    .asciz "content-type"
str_form_type:
    .asciz "application/x-www-form-urlencoded"
str_post:
    .asciz "POST"
str_post_lower:
    .asciz "post"
str_report_path:
    .asciz "/report"
# The fields a report submission must carry, each once and
# non-empty. The table below lists them in order.
str_f_phone:
    .asciz "phone"
str_f_name:
    .asciz "name"
str_f_corner:
    .asciz "corner"
str_f_asked:
    .asciz "asked"
str_f_got:
    .asciz "got"
str_f_desc:
    .asciz "description"
submit_fields:
    .quad str_f_phone, str_f_name, str_f_corner, str_f_asked, str_f_got, str_f_desc
str_route:
    .asciz "route"
# SO_REUSEADDR value: let the port be bound again right after a restart.
    .align 4
so_reuse_val:
    .long 1
str_neither:
    .asciz "neither"
str_false:
    .asciz "false"
str_true:
    .asciz "true"
str_both:
    .asciz "both"
str_dot:
    .asciz "."
str_dot_t:
    .asciz ".t"
str_ipsum:
    .asciz ".ipsum"
str_slash:
    .asciz "/"
# Short strings used when classifying lines and questions.
str_loop:
    .asciz "loop("
str_if:
    .asciz "if "
str_eq_q:
    .asciz "=?"
str_which:
    .asciz "which"
str_what:
    .asciz "what"
str_where:
    .asciz "where"
str_how:
    .asciz "how"
str_ymd:
    .asciz "ymd"
str_year:
    .asciz "year"
str_month:
    .asciz "month"
str_day:
    .asciz "day"
str_colon_space:
    .asciz ": "
# Words used by Join and Split: the keywords, the separator names,
# and the separators themselves.
str_kw_with:
    .asciz "with"
str_kw_to:
    .asciz "to"
# The four server limit names, whole, as Set matches them.
str_name_req_size:
    .asciz "request size"
str_name_conn:
    .asciz "connections waiting"
str_name_field:
    .asciz "field size"
str_name_req_time:
    .asciz "request time"
str_kw_by:
    .asciz "by"
str_sep_space:
    .asciz "space"
str_sep_comma:
    .asciz "comma"
str_one_space:
    .asciz " "
str_comma_space:
    .asciz ", "
# Histories: short notes saying where a value came from.
hist_word:
    .asciz "word"
hist_words:
    .asciz "words"
hist_list:
    .asciz "list"
hist_number:
    .asciz "number"
hist_logic:
    .asciz "logic"
hist_quoted:
    .asciz "quoted"
hist_added:
    .asciz "added"
hist_stored:
    .asciz "stored"
hist_record:
    .asciz "record"
hist_replaced:
    .asciz "replaced"
hist_not:
    .asciz "not"
hist_split:
    .asciz "split"
hist_gathered:
    .asciz "gathered"
hist_made:
    .asciz "made"
hist_linked:
    .asciz "linked"
hist_joined:
    .asciz "joined"
hist_failed:
    .asciz "failed"
hist_line:
    .asciz "line"
hist_target:
    .asciz "target"
# The command names, for the dispatch table.
cmd_keep:      .asciz "keep"
cmd_remove:    .asciz "remove"
cmd_find:      .asciz "find"
cmd_first:     .asciz "first"
cmd_last:      .asciz "last"
cmd_get:       .asciz "get"
cmd_count:     .asciz "count"
cmd_sort:      .asciz "sort"
cmd_reverse:   .asciz "reverse"
cmd_shuffle:   .asciz "shuffle"
cmd_add:       .asciz "add"
cmd_join:      .asciz "join"
cmd_split:     .asciz "split"
cmd_gather:    .asciz "gather"
cmd_flatten:   .asciz "flatten"
cmd_make:      .asciz "make"
cmd_change:    .asciz "change"
cmd_replace:   .asciz "replace"
cmd_open:      .asciz "open"
cmd_store:     .asciz "store"
cmd_load:      .asciz "load"
cmd_link:      .asciz "link"
cmd_linked:    .asciz "linked"
cmd_show:      .asciz "show"
cmd_say:       .asciz "say"
cmd_not:       .asciz "not"
cmd_and:       .asciz "and"
cmd_or:        .asciz "or"
cmd_listen:    .asciz "listen"
cmd_accept:    .asciz "accept"
cmd_write:     .asciz "write"
cmd_close:     .asciz "close"
cmd_serve:     .asciz "serve"
cmd_set:      .asciz "set"
cmd_read:      .asciz "read"
cmd_match:     .asciz "match"
cmd_run:       .asciz "run"
cmd_take:      .asciz "take"
cmd_sum:       .asciz "sum"
cmd_bytes:     .asciz "bytes"
cmd_length:    .asciz "length"
cmd_codes:     .asciz "codes"
cmd_copy:      .asciz "copy"
cmd_hash:      .asciz "hash"

# ==================================================================
# Writable memory.
# ==================================================================
    .section .bss
    .align 8
# heap_start: the base address of the heap, mapped at run time.
# The heap is NOT a .bss reservation any more: a multi-GB .bss
# breaks RIP-relative addressing (past 2 GB), and the compiler
# compiling itself needs several GB of heap (values are never
# freed). The heap is mapped anonymous and demand-paged, so it
# only uses the RAM it actually touches.
heap_start:
    .skip 8
heap_ptr:
    .skip 8
heap_end:
    .skip 8
# The working list: an array of value pointers, and how many there are.
cur_items:
    .skip MAX_LIST * 8
cur_count:
    .skip 8
# The last answer: the result of the last question or command, as a
# value pointer (0 when nothing has answered yet). A failed command
# sets it to the neither logic value, so the program can catch the
# failure (If result = neither) while the message still prints.
last_ans:
    .skip 8
# Run's own state (Stage 1). run_comment_state keeps whether Run
# is inside a comment that spans lines, the way the program reader
# keeps it between the lines of one file. The rest Run saves
# (the remaining lines, the line's text) lives on the heap and on
# the stack, one copy per Run, so a Run inside a Run cannot
# overwrite the outer Run's saved lines. That also makes Run match
# the Python interpreter, where the same state is local to each
# Run call.
run_comment_state:
    .skip 8
# Links: each link is three string pointers: from, to, qualification.
links_from:
    .skip MAX_LINKS * 8
links_to:
    .skip MAX_LINKS * 8
links_qual:
    .skip MAX_LINKS * 8
link_count:
    .skip 8
# The directory the program file lives in (for Open, Store, Read).
prog_dir:
    .skip 4096
prog_dir_len:
    .skip 8
# The whole program file, read in at once.
file_buf:
    .skip FILE_BUF_SIZE
# One line, and the words it splits into.
line_buf:
    .skip LINE_BUF_SIZE
w_ptr:
    .skip MAX_WORDS * 8
w_len:
    .skip MAX_WORDS * 8
w_count:
    .skip 8
# The directive we are running: the rest words, the found words,
# and the rest words joined with single spaces.
d_words_ptr:
    .skip MAX_WORDS * 8
d_words_len:
    .skip MAX_WORDS * 8
d_nwords:
    .skip 8
d_found_ptr:
    .skip MAX_WORDS * 8
d_found_len:
    .skip MAX_WORDS * 8
d_nfound:
    .skip 8
d_rest:
    .skip LINE_BUF_SIZE
d_rest_len:
    .skip 8
# Scratch buffers for turning values into plain text.
scratch1:
    .skip SCRATCH_SIZE
scratch2:
    .skip SCRATCH_SIZE
# The separator words, joined with single spaces, while a Join or
# Split line is read. The resolved separator points here or at one
# of the fixed separator strings.
sep_buf:
    .skip SCRATCH_SIZE
# A timespec for clock_gettime: seconds, then nanoseconds.
timespec_buf:
    .skip 16
# A small buffer for printing numbers.
num_buf:
    .skip 64
# A buffer for writing a double as text (for the last answer).
dbl_buf:
    .skip 48
# A buffer for building a file path (directory + "/" + name).
path_buf:
    .skip 4096
# For the JSON reader: where we are in the text, and where it ends.
json_ptr:
    .skip 8
json_end:
    .skip 8
# For the JSON writer: how deep the indent is.
json_depth:
    .skip 8

# ==================================================================
# Code.
# ==================================================================
    .section .text
    .globl _start

# ------------------------------------------------------------------
# _start: the program begins here. The stack holds argc, then the
# argument pointers. We take argv[1] as the program file, read it
# whole, work out its directory, run it, and exit.
# ------------------------------------------------------------------
_start:
    # Map the heap: a large anonymous region, demand-paged, so
    # it only uses the RAM it actually touches. addr 0 lets the
    # kernel choose the address. On error mmap returns -1
    # (as an unsigned value just below zero), and there is no
    # heap to run on, so stop with a message.
    xor %rdi, %rdi                # addr: let the kernel choose
    mov $HEAP_SIZE, %rsi          # length
    mov $3, %rdx                  # prot: read + write
    mov $0x22, %r10               # flags: private + anonymous
    mov $-1, %r8                  # fd: none
    xor %r9, %r9                  # offset: 0
    mov $SYS_MMAP, %rax
    syscall
    cmp $-4095, %rax
    jae .Lheap_mmap_fail
    mov %rax, heap_start(%rip)    # base address
    mov %rax, heap_ptr(%rip)      # heap pointer starts at the base
    mov $HEAP_SIZE, %rcx
    add %rax, %rcx
    mov %rcx, heap_end(%rip)      # end is base + size
    jmp .Lheap_mmap_ok
.Lheap_mmap_fail:
    # No heap: stop with the out-of-memory message.
    lea msg_out_of_memory(%rip), %rsi
    call print_cstr
    call print_newline
    mov $SYS_EXIT, %rax
    mov $1, %rdi
    syscall
.Lheap_mmap_ok:

    # Ignore SIGPIPE for the whole process: a visitor that RST-closes
    # while we are answering would otherwise kill the server with the
    # default SIGPIPE action before write can report EPIPE. With it
    # ignored, write returns -EPIPE, write_all reports -1, and
    # send_response treats it as a closed connection, so Serve closes
    # the socket and goes on to the next visitor. rt_sigaction takes
    # the action on the stack: handler SIG_IGN, no flags, no mask.
    sub $32, %rsp
    movq $SIG_IGN, (%rsp)         # handler: ignore
    movq $0, 8(%rsp)              # flags: none
    movq $0, 16(%rsp)             # restorer: none
    movq $0, 24(%rsp)             # mask: empty
    mov $SIGPIPE, %rdi
    mov %rsp, %rsi                # act
    xor %rdx, %rdx                # oldact: none
    mov $8, %r10                  # sigsetsize
    mov $SYS_RT_SIGACTION, %rax
    syscall
    add $32, %rsp

    # No server and no visitor yet: -1 means "none".
    movq $-1, server_fd(%rip)
    movq $-1, conn_fd(%rip)
    movq $200, http_status(%rip)
    # Each run starts at the default server limits; Set changes
    # them for this run only.
    movq $REQ_BUF_SIZE, lim_req_size(%rip)
    movq $MAX_CONN, lim_max_conn(%rip)
    movq $MAX_FIELD, lim_field(%rip)
    movq $10, lim_req_time(%rip)

    # argc is at (%rsp), argv[0] at 8(%rsp), argv[1] at 16(%rsp).
    mov (%rsp), %rax
    cmp $2, %rax
    jl .Lusage
    mov 16(%rsp), %r12            # r12 = program path (kept for the run)
    mov %r12, %rdi
    call set_prog_dir             # work out the program's directory

    # Open the program file for reading.
    mov %r12, %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lno_open
    mov %rax, %r13                # r13 = file handle

    # Read the whole file into file_buf, in a loop until it ends.
    lea file_buf(%rip), %rbx      # rbx = where the next chunk goes
    xor %r14, %r14                # r14 = total bytes read
.Lread_loop:
    mov %r13, %rdi
    mov %rbx, %rsi
    mov $65536, %rdx
    # Do not read past the end of the buffer.
    lea file_buf+FILE_BUF_SIZE(%rip), %rax
    sub %rbx, %rax
    cmp %rdx, %rax
    cmovb %rax, %rdx
    cmp $0, %rdx
    je .Lread_done
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    je .Lread_done                # end of file
    jl .Lread_done                # read error: take what we have
    add %rax, %rbx
    add %rax, %r14
    jmp .Lread_loop
.Lread_done:
    mov %r13, %rdi
    mov $SYS_CLOSE, %rax
    syscall

    # Run the program: file_buf holds the text, r14 its length.
    lea file_buf(%rip), %rdi
    mov %r14, %rsi
    call run_program

    # Done. Exit with 0.
    xor %rdi, %rdi
    mov $SYS_EXIT, %rax
    syscall

.Lusage:
    lea msg_usage(%rip), %rsi
    call print_cstr
    mov $1, %rdi
    mov $SYS_EXIT, %rax
    syscall

.Lno_open:
    # Print "cannot open: <path>" and exit with 1.
    mov $STDERR, %rdi
    lea msg_no_open(%rip), %rsi
    call print_str_fd
    mov %r12, %rsi
    call strlen
    mov %rax, %rdx
    mov $STDERR, %rdi
    call print_str_fd
    mov $STDERR, %rdi
    mov $10, %rsi
    call print_char_fd
    mov $1, %rdi
    mov $SYS_EXIT, %rax
    syscall

# ------------------------------------------------------------------
# set_prog_dir: work out the directory of the program file.
# In: rdi = path (null-terminated). Out: prog_dir holds the directory
# (or "." when there is none), prog_dir_len its length.
# ------------------------------------------------------------------
set_prog_dir:
    push %rbx
    push %r12
    mov %rdi, %r12
    call strlen                   # rax = length of the path
    # Find the last '/' in the path.
    mov %rax, %rbx
    xor %rcx, %rcx                # rcx = position of last '/', or -1
    mov $-1, %rcx
.Ldir_scan:
    cmp $0, %rbx
    je .Ldir_found
    dec %rbx
    cmpb $'/', (%r12,%rbx,1)
    jne .Ldir_scan
    mov %rbx, %rcx
    jmp .Ldir_found
.Ldir_found:
    lea prog_dir(%rip), %rdi
    cmp $-1, %rcx
    je .Ldir_dot
    # Copy the path up to (but not including) the last '/'.
    # When the '/' is the first character, the directory is "/".
    cmp $0, %rcx
    je .Ldir_root
    mov %rcx, %rdx
    mov %r12, %rsi
    call memcpy
    mov %rcx, prog_dir_len(%rip)
    jmp .Ldir_done
.Ldir_root:
    movb $'/', (%rdi)
    movq $1, prog_dir_len(%rip)
    jmp .Ldir_done
.Ldir_dot:
    movb $'.', (%rdi)
    movq $1, prog_dir_len(%rip)
.Ldir_done:
    # Null-terminate the directory for convenience.
    lea prog_dir(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $0, (%rax,%rcx,1)
    pop %r12
    pop %rbx
    ret

# ------------------------------------------------------------------
# Small helpers: strings, memory, printing, time.
# ------------------------------------------------------------------

# strlen: length of a null-terminated string.
# In: rdi = pointer. Out: rax = length.
strlen:
    xor %rax, %rax
.Lstrlen_loop:
    cmpb $0, (%rdi,%rax,1)
    je .Lstrlen_done
    inc %rax
    jmp .Lstrlen_loop
.Lstrlen_done:
    ret

# memcpy: copy bytes. In: rdi = destination, rsi = source, rdx = count.
memcpy:
    test %rdx, %rdx
    je .Lmemcpy_done
    xor %rcx, %rcx
.Lmemcpy_loop:
    movzbq (%rsi,%rcx,1), %rax
    mov %al, (%rdi,%rcx,1)
    inc %rcx
    cmp %rdx, %rcx
    jb .Lmemcpy_loop
.Lmemcpy_done:
    ret

# alloc: hand out n bytes from the heap, 8-byte aligned.
# In: rdi = bytes wanted. Out: rax = pointer to the block.
alloc:
    push %rbx
    # rcx is saved too: the heap-end check below uses it as a
    # scratch, and callers keep a count in rcx across an alloc
    # (Split and Run both do). Before the check was added, alloc
    # never touched rcx, and those callers were written to rely
    # on that. Without the save, the count came back as a heap
    # address and the caller's loop ran millions of times.
    push %rcx
    mov heap_ptr(%rip), %rax
    # Round the request up to a multiple of 8.
    mov %rdi, %rbx
    add $7, %rbx
    and $-8, %rbx
    # The heap is finite: past its end there is nothing to hand
    # out. Stop cleanly with a message instead of handing out
    # memory past the heap and crashing when it is written.
    mov %rax, %rcx
    add %rbx, %rcx
    cmp heap_end(%rip), %rcx
    ja .Lalloc_oom
    mov %rcx, heap_ptr(%rip)
    pop %rcx
    pop %rbx
    ret
.Lalloc_oom:
    lea msg_out_of_memory(%rip), %rsi
    call print_cstr
    call print_newline
    mov $SYS_EXIT, %rax
    mov $1, %rdi
    syscall

# dup_str: copy a string (pointer + length) onto the heap, add a
# null terminator, and return the new pointer.
# In: rdi = pointer, rsi = length. Out: rax = new pointer.
dup_str:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12                # r12 = source
    mov %rsi, %rbx                # rbx = length
    lea 1(%rbx), %rdi
    call alloc                    # rax = the new block
    mov %rax, %r13                # r13 = destination (keep it safe)
    mov %r13, %rdi
    mov %r12, %rsi
    mov %rbx, %rdx
    call memcpy
    movb $0, (%r13,%rbx,1)        # null-terminate
    mov %r13, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret

# print_str_fd: write bytes to a file. In: rdi = fd, rsi = pointer,
# rdx = length.
print_str_fd:
    mov $SYS_WRITE, %rax
    syscall
    ret

# print_str: write bytes to stdout. In: rsi = pointer, rdx = length.
print_str:
    mov $STDOUT, %rdi
    mov $SYS_WRITE, %rax
    syscall
    ret

# print_cstr: write a null-terminated string to stdout.
# In: rsi = pointer.
print_cstr:
    push %rsi
    mov %rsi, %rdi
    call strlen
    mov %rax, %rdx
    pop %rsi
    call print_str
    ret

# print_char_fd: write one byte. In: rdi = fd, rsi = the byte.
print_char_fd:
    push %rsi
    mov %rsp, %rsi
    mov $1, %rdx
    mov $SYS_WRITE, %rax
    syscall
    pop %rsi
    ret

# print_char: write one byte to stdout. In: rdi = the byte.
print_char:
    push %rdi
    mov %rsp, %rsi
    mov $STDOUT, %rdi
    mov $1, %rdx
    mov $SYS_WRITE, %rax
    syscall
    pop %rdi
    ret

# print_newline: write a newline to stdout.
print_newline:
    mov $10, %rdi
    call print_char
    ret

# print_int: print a signed 64-bit integer, no newline.
# In: rdi = the number.
print_int:
    push %rbx
    push %r12
    lea num_buf+63(%rip), %rbx    # build the digits backwards
    movb $0, (%rbx)
    mov %rdi, %r12
    test %r12, %r12
    jns .Lint_nonneg
    neg %r12
.Lint_nonneg:
    mov %r12, %rax
.Lint_loop:
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    add $'0', %dl
    dec %rbx
    mov %dl, (%rbx)
    test %rax, %rax
    jne .Lint_loop
    test %rdi, %rdi
    jns .Lint_print
    dec %rbx
    movb $'-', (%rbx)
.Lint_print:
    lea num_buf+63(%rip), %rax
    sub %rbx, %rax                # rax = length
    mov %rbx, %rsi
    mov %rax, %rdx
    call print_str
    pop %r12
    pop %rbx
    ret

# print_uint: print an unsigned 64-bit integer, no newline.
# In: rdi = the number.
print_uint:
    push %rbx
    lea num_buf+63(%rip), %rbx
    movb $0, (%rbx)
    mov %rdi, %rax
.Luint_loop:
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    add $'0', %dl
    dec %rbx
    mov %dl, (%rbx)
    test %rax, %rax
    jne .Luint_loop
    lea num_buf+63(%rip), %rax
    sub %rbx, %rax
    mov %rbx, %rsi
    mov %rax, %rdx
    call print_str
    pop %rbx
    ret

# now_sec: the current time in seconds since the epoch, from the
# Linux clock. Out: rax = seconds.
now_sec:
    lea timespec_buf(%rip), %rsi
    xor %rdi, %rdi                # CLOCK_REALTIME
    mov $SYS_CLOCK_GETTIME, %rax
    syscall
    mov timespec_buf(%rip), %rax
    ret

# is_space: is this byte a space, tab, or carriage return?
# In: rdi = the byte. Out: rax = 1 when yes, 0 when no.
is_space:
    cmp $' ', %rdi
    je .Lis_space_yes
    cmp $9, %rdi
    je .Lis_space_yes
    cmp $13, %rdi
    je .Lis_space_yes
    xor %rax, %rax
    ret
.Lis_space_yes:
    mov $1, %rax
    ret

# is_lower: is this byte a lowercase letter (a-z)?
# In: rdi = the byte. Out: rax = 1 when yes, 0 when no.
is_lower:
    cmp $'a', %rdi
    jb .Lis_lower_no
    cmp $'z', %rdi
    ja .Lis_lower_no
    mov $1, %rax
    ret
.Lis_lower_no:
    xor %rax, %rax
    ret

# is_upper: is this byte an uppercase letter (A-Z)?
# In: rdi = the byte. Out: rax = 1 when yes, 0 when no.
is_upper:
    cmp $'A', %rdi
    jb .Lis_upper_no
    cmp $'Z', %rdi
    ja .Lis_upper_no
    mov $1, %rax
    ret
.Lis_upper_no:
    xor %rax, %rax
    ret

# is_digit: is this byte a digit (0-9)?
# In: rdi = the byte. Out: rax = 1 when yes, 0 when no.
is_digit:
    cmp $'0', %rdi
    jb .Lis_digit_no
    cmp $'9', %rdi
    ja .Lis_digit_no
    mov $1, %rax
    ret
.Lis_digit_no:
    xor %rax, %rax
    ret

# to_lower: turn one byte lowercase. In: rdi = the byte. Out: rax.
to_lower:
    cmp $'A', %rdi
    jb .Lto_lower_done
    cmp $'Z', %rdi
    ja .Lto_lower_done
    add $32, %rdi
.Lto_lower_done:
    mov %rdi, %rax
    ret

# to_upper: turn one byte uppercase. In: rdi = the byte. Out: rax.
to_upper:
    cmp $'a', %rdi
    jb .Lto_upper_done
    cmp $'z', %rdi
    ja .Lto_upper_done
    sub $32, %rdi
.Lto_upper_done:
    mov %rdi, %rax
    ret

# streq: do two null-terminated strings match exactly?
# In: rdi, rsi = the strings. Out: rax = 1 when equal, 0 when not.
streq:
    push %rbx
    xor %rbx, %rbx
.Lstreq_loop:
    movzbq (%rdi,%rbx,1), %rax
    movzbq (%rsi,%rbx,1), %rcx
    cmp %rcx, %rax
    jne .Lstreq_no
    test %rax, %rax
    je .Lstreq_yes
    inc %rbx
    jmp .Lstreq_loop
.Lstreq_yes:
    mov $1, %rax
    pop %rbx
    ret
.Lstreq_no:
    xor %rax, %rax
    pop %rbx
    ret

# memeq_ci: do two strings match, ignoring case?
# In: rdi = pointer, rsi = length, rdx = pointer, rcx = length.
# Out: rax = 1 when equal, 0 when not.
memeq_ci:
    push %rbx
    push %r12
    push %r13
    cmp %rcx, %rsi
    jne .Lmemeq_no
    xor %rbx, %rbx
    mov %rdi, %r12
    mov %rdx, %r13
.Lmemeq_loop:
    cmp %rsi, %rbx
    jae .Lmemeq_yes
    movzbq (%r12,%rbx,1), %rax
    mov %rax, %rdi
    call to_lower
    mov %rax, %rdi
    movzbq (%r13,%rbx,1), %rax
    mov %rax, %r10                # r10 = second byte (NOT rsi: rsi
    # is the length, and the loop top compares against it)
    # (rsi holds the second byte; save the first lowered byte)
    push %rdi
    mov %r10, %rdi
    call to_lower
    pop %rdi
    cmp %rax, %rdi
    jne .Lmemeq_no
    inc %rbx
    jmp .Lmemeq_loop
.Lmemeq_yes:
    mov $1, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lmemeq_no:
    xor %rax, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret

# memeq: do two strings match exactly?
# In: rdi = pointer, rsi = length, rdx = pointer, rcx = length.
# Out: rax = 1 when equal, 0 when not.
memeq:
    push %rbx
    cmp %rcx, %rsi
    jne .Lmemeq2_no
    xor %rbx, %rbx
.Lmemeq2_loop:
    cmp %rsi, %rbx
    jae .Lmemeq2_yes
    movzbq (%rdi,%rbx,1), %rax
    movzbq (%rdx,%rbx,1), %rcx
    cmp %rcx, %rax
    jne .Lmemeq2_no
    inc %rbx
    jmp .Lmemeq2_loop
.Lmemeq2_yes:
    mov $1, %rax
    pop %rbx
    ret
.Lmemeq2_no:
    xor %rax, %rax
    pop %rbx
    ret

# trim: strip leading and trailing spaces, tabs, carriage returns.
# In: rdi = pointer, rsi = length. Out: rax = new pointer,
# rdx = new length.
trim:
    push %rbx
    mov %rdi, %rbx
    # Skip leading space.
.Ltrim_left:
    test %rsi, %rsi
    je .Ltrim_done
    movzbq (%rbx), %rax
    mov %rax, %rdi
    push %rbx
    push %rsi
    call is_space
    pop %rsi
    pop %rbx
    test %rax, %rax
    je .Ltrim_right
    inc %rbx
    dec %rsi
    jmp .Ltrim_left
.Ltrim_right:
    test %rsi, %rsi
    je .Ltrim_done
    movzbq -1(%rbx,%rsi,1), %rax
    mov %rax, %rdi
    push %rbx
    push %rsi
    call is_space
    pop %rsi
    pop %rbx
    test %rax, %rax
    je .Ltrim_done
    dec %rsi
    jmp .Ltrim_right
.Ltrim_done:
    mov %rbx, %rax
    mov %rsi, %rdx
    pop %rbx
    ret

# ends_with: does a string end with a given suffix?
# In: rdi = pointer, rsi = length, rdx = suffix pointer,
# rcx = suffix length. Out: rax = 1 when yes, 0 when no.
ends_with:
    cmp %rcx, %rsi
    jb .Lends_no
    mov %rsi, %rax
    sub %rcx, %rax
    add %rdi, %rax
    mov %rax, %rdi
    mov %rcx, %rsi
    call memeq
    ret
.Lends_no:
    xor %rax, %rax
    ret

# starts_with_ci: does a string start with a given prefix,
# ignoring case? In: rdi = pointer, rsi = length, rdx = prefix
# pointer, rcx = prefix length. Out: rax = 1 when yes, 0 when no.
starts_with_ci:
    cmp %rcx, %rsi
    jb .Lstarts_no
    mov %rdi, %rax
    mov %rsi, %rbx
    # Compare the first rcx bytes, ignoring case.
    push %rbx
    mov %rcx, %rsi
    call memeq_ci
    pop %rbx
    ret
.Lstarts_no:
    xor %rax, %rax
    ret

# ==================================================================
# Running a program: split it into lines, skip comments, run each.
# ==================================================================

# run_program: run the whole program text.
# In: rdi = pointer to the text, rsi = its length.
# A comment starts with a lowercase letter and ends at a line
# ending with '!'. Commands start with a capital letter.
run_program:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12                # r12 = text pointer
    mov %rsi, %r13                # r13 = text length
    xor %r14, %r14                # r14 = position in the text
    xor %rbx, %rbx                # rbx = in a comment? 0 = no, 1 = yes
.Lprog_next:
    cmp %r13, %r14
    jae .Lprog_done
    # Find the end of this line: the next newline, or the end.
    mov %r14, %rax
.Lprog_find_nl:
    cmp %r13, %rax
    jae .Lprog_line_end
    cmpb $10, (%r12,%rax,1)
    je .Lprog_line_end
    inc %rax
    jmp .Lprog_find_nl
.Lprog_line_end:
    # The line is [r14, rax). Remember where the next line starts.
    mov %rax, %rcx
    cmp %r13, %rax
    jae .Lprog_no_nl
    inc %rcx                      # skip the newline
.Lprog_no_nl:
    push %rcx
    lea (%r12,%r14,1), %rdi
    sub %r14, %rax
    mov %rax, %rsi
    call run_one_line             # rbx carries the comment state through
    pop %rcx
    mov %rcx, %r14
    jmp .Lprog_next
.Lprog_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# run_one_line: run one line, honouring comments.
# In: rdi = line pointer, rsi = line length.
# rbx holds the comment state on entry (0 = not in a comment,
# 1 = in a comment) and returns the new state in rbx.
# (The caller keeps rbx; this routine changes it.)
run_one_line:
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    # Trim the line first.
    call trim
    mov %rax, %r12
    mov %rdx, %r13
    test %r13, %r13
    je .Lline_done                # empty line: nothing to do
    # When we are inside a comment, skip until a line ends with '!'.
    test %rbx, %rbx
    je .Lline_not_comment
    # In a comment: does this line end with '!'?
    movzbq -1(%r12,%r13,1), %rax
    cmp $'!', %rax
    jne .Lline_done
    xor %rbx, %rbx                # the comment ends here
    jmp .Lline_done
.Lline_not_comment:
    # Does this line start with a lowercase letter? Then it is a
    # comment, unless it ends with '?' (a question like "which
    # red?" also starts lowercase). It ends at a line ending
    # with '!'.
    movzbq (%r12), %rax
    mov %rax, %rdi
    call is_lower
    test %rax, %rax
    je .Lline_run
    # A question ends with '?': run it, it is not a comment.
    movzbq -1(%r12,%r13,1), %rax
    cmp $'?', %rax
    je .Lline_run
    # A comment starts here. When it ends with '!', it is one line.
    movzbq -1(%r12,%r13,1), %rax
    cmp $'!', %rax
    je .Lline_done
    mov $1, %rbx                  # the comment runs on
    jmp .Lline_done
.Lline_run:
    # run_line must not disturb the comment state in rbx.
    push %rbx
    mov %r12, %rdi
    mov %r13, %rsi
    call run_line
    pop %rbx
.Lline_done:
    pop %r13
    pop %r12
    ret

# run_line: run one line that is not a comment.
# In: rdi = line pointer, rsi = line length. The line is trimmed
# first. Then, in the reference order:
#   '[' starts a list literal, '"' starts a quoted string,
#   "Loop(" is a loop, "If " is a branch, a line ending in "=?"
#   is arithmetic, a line ending in '?' is a question, and anything
#   else is a directive whose first word is the command.
run_line:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12
    mov %rsi, %r13
    call trim
    mov %rax, %r12
    mov %rdx, %r13
    test %r13, %r13
    je .Lrl_done
    cmpb $'#', (%r12)
    je .Lrl_done
    cmpb $'[', (%r12)
    je .Lrl_list
    cmpb $'"', (%r12)
    jne .Lrl_not_quoted
    movzbq -1(%r12,%r13,1), %rax
    cmp $'"', %rax
    jne .Lrl_not_quoted
    # A quoted string becomes the whole list: one word. A lone
    # quote has no inside: it is one empty word, the way the
    # Python interpreter reads it (line[1:-1] of one quote).
    # The length minus two underflows for it, so clamp it at zero.
    lea 1(%r12), %rdi
    mov %r13, %rsi
    sub $2, %rsi
    jns .Lrl_quote_len
    xor %rsi, %rsi
.Lrl_quote_len:
    lea hist_quoted(%rip), %rdx
    call value_new_word
    lea cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
    jmp .Lrl_done
.Lrl_not_quoted:
    # "Loop(" starts a loop (either case).
    lea str_loop(%rip), %rdx
    mov $5, %rcx
    mov %r12, %rdi
    mov %r13, %rsi
    call starts_with_ci
    test %rax, %rax
    jne .Lrl_loop
    # "If " starts a branch (either case).
    lea str_if(%rip), %rdx
    mov $3, %rcx
    mov %r12, %rdi
    mov %r13, %rsi
    call starts_with_ci
    test %rax, %rax
    jne .Lrl_if
    # A line ending in "=?" is arithmetic.
    lea str_eq_q(%rip), %rdx
    mov $2, %rcx
    mov %r12, %rdi
    mov %r13, %rsi
    call ends_with
    test %rax, %rax
    jne .Lrl_math
    # A line ending in '?' is a question.
    movzbq -1(%r12,%r13,1), %rax
    cmp $'?', %rax
    je .Lrl_question
    # Otherwise it is a directive: first word is the command.
    mov %r12, %rdi
    mov %r13, %rsi
    call split_words
    cmp $0, %rax
    je .Lrl_done
    # Lowercase the command word into cmd_buf.
    lea w_ptr(%rip), %rax
    mov (%rax), %rdi
    lea w_len(%rip), %rax
    mov (%rax), %rsi
    lea cmd_buf(%rip), %rdx
    call lower_copy
    # The rest words are words 1 and on.
    mov w_count(%rip), %rax
    dec %rax
    mov %rax, %r14                # r14 = number of rest words
    xor %rcx, %rcx
.Lrl_rest:
    cmp %r14, %rcx
    jae .Lrl_found
    lea w_ptr(%rip), %rax
    mov 8(%rax,%rcx,8), %rdi      # word rcx+1
    lea w_len(%rip), %rax
    mov 8(%rax,%rcx,8), %rsi
    lea d_words_ptr(%rip), %rax
    mov %rdi, (%rax,%rcx,8)
    lea d_words_len(%rip), %rax
    mov %rsi, (%rax,%rcx,8)
    inc %rcx
    jmp .Lrl_rest
.Lrl_found:
    mov %r14, d_nwords(%rip)
    # The found words: rest words that appear in the list.
    xor %r14, %r14                # r14 = found count
    xor %rcx, %rcx
.Lrl_find_loop:
    cmp d_nwords(%rip), %rcx
    jae .Lrl_joined
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rcx,8), %rsi
    push %rcx
    push %r14
    call word_in_list
    pop %r14
    pop %rcx
    test %rax, %rax
    je .Lrl_not_found
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    lea d_found_ptr(%rip), %rax
    mov %rdi, (%rax,%r14,8)
    lea d_words_len(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    lea d_found_len(%rip), %rax
    mov %rdi, (%rax,%r14,8)
    inc %r14
.Lrl_not_found:
    inc %rcx
    jmp .Lrl_find_loop
.Lrl_joined:
    mov %r14, d_nfound(%rip)
    # Join the rest words with single spaces into d_rest.
    lea d_rest(%rip), %rdi
    xor %r14, %r14                # r14 = length so far
    xor %rcx, %rcx
.Lrl_join:
    cmp d_nwords(%rip), %rcx
    jae .Lrl_dispatch
    test %rcx, %rcx
    je .Lrl_join_word
    movb $' ', (%rdi,%r14,1)
    inc %r14
.Lrl_join_word:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rcx,8), %rsi
    lea d_words_len(%rip), %rax
    mov (%rax,%rcx,8), %rdx
    push %rcx
    push %rdi
    push %r14
    lea (%rdi,%r14,1), %rdi
    call memcpy
    pop %r14
    pop %rdi
    pop %rcx
    add %rdx, %r14
    inc %rcx
    jmp .Lrl_join
.Lrl_dispatch:
    mov %r14, d_rest_len(%rip)
    movb $0, (%rdi,%r14,1)
    lea cmd_buf(%rip), %rdi
    call dispatch_directive
    jmp .Lrl_done
.Lrl_list:
    mov %r12, %rdi
    mov %r13, %rsi
    call parse_list_line
    jmp .Lrl_done
.Lrl_loop:
    mov %r12, %rdi
    mov %r13, %rsi
    call run_loop
    jmp .Lrl_done
.Lrl_if:
    mov %r12, %rdi
    mov %r13, %rsi
    call run_if
    jmp .Lrl_done
.Lrl_math:
    mov %r12, %rdi
    mov %r13, %rsi
    sub $2, %rsi
    call trim
    mov %rax, %rdi
    mov %rdx, %rsi
    call ask_math
    jmp .Lrl_done
.Lrl_question:
    mov %r12, %rdi
    mov %r13, %rsi
    dec %rsi
    call trim
    mov %rax, %rdi
    mov %rdx, %rsi
    call ask
.Lrl_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# lower_copy: copy a string lowercased into a buffer, null-terminated.
# In: rdi = source pointer, rsi = source length, rdx = destination.
lower_copy:
    push %rbx
    xor %rbx, %rbx
.Llc_loop:
    cmp %rsi, %rbx
    jae .Llc_done
    movzbq (%rdi,%rbx,1), %rax
    cmp $'A', %rax
    jb .Llc_store
    cmp $'Z', %rax
    ja .Llc_store
    add $32, %rax
.Llc_store:
    mov %al, (%rdx,%rbx,1)
    inc %rbx
    jmp .Llc_loop
.Llc_done:
    movb $0, (%rdx,%rbx,1)
    pop %rbx
    ret

# cmd_buf: the lowercased command word of the directive we run.
# cur_cmd_ptr: the command name, for the "I do not know" message.
    .section .bss
    .align 8
cmd_buf:
    .skip 256
cur_cmd_ptr:
    .skip 8
    .section .text

# dispatch_directive: run a directive by its command name.
# In: rdi = lowercased, null-terminated command.
dispatch_directive:
    push %rbx
    push %r12
    mov %rdi, %r12
    mov %rdi, cur_cmd_ptr(%rip)
    lea dispatch_table(%rip), %rbx
.Ldd_loop:
    mov (%rbx), %rax
    test %rax, %rax
    je .Ldd_unknown
    mov %r12, %rdi
    mov %rax, %rsi
    call streq
    test %rax, %rax
    jne .Ldd_found
    add $16, %rbx
    jmp .Ldd_loop
.Ldd_found:
    mov 8(%rbx), %rax
    pop %r12
    pop %rbx
    jmp *%rax
.Ldd_unknown:
    # No such command. Pop the saved registers first, exactly like
    # the found path, or cmd_unknown's ret would pop a saved
    # register as its return address and crash.
    pop %r12
    pop %rbx
    jmp cmd_unknown

# set_last_answer_neither: the last answer becomes the neither
# logic value (knowledge 0). A failed command gives neither, and
# still prints its message, so the program can catch the failure
# and the user still sees what went wrong. It preserves the
# caller's registers: it only uses caller-saved registers itself,
# and value_new_word preserves the callee-saved ones.
set_last_answer_neither:
    lea str_neither(%rip), %rdi
    mov $7, %rsi
    lea hist_failed(%rip), %rdx
    call value_new_word
    mov %rax, last_ans(%rip)
    ret

# int_value: make a number value from an integer.
# In: rdi = the number. Out: rax = the new value (history "number").
int_value:
    push %rbx
    push %r12
    mov %rdi, %r12
    lea num_buf(%rip), %rsi
    mov %r12, %rdi
    call int_to_str               # rax = text, rdx = length
    mov %rax, %rdi
    mov %rdx, %rsi
    lea hist_number(%rip), %rdx
    call value_new_word
    pop %r12
    pop %rbx
    ret

# set_last_answer_int: the last answer becomes an integer.
# In: rdi = the number. Preserves the callee-saved registers.
set_last_answer_int:
    call int_value
    mov %rax, last_ans(%rip)
    ret

# set_last_answer_text: the last answer becomes a word value.
# In: rdi = text pointer, rsi = length, rdx = history string.
set_last_answer_text:
    call value_new_word
    mov %rax, last_ans(%rip)
    ret

# dbl_to_str: write a double as decimal text into a buffer.
# In: xmm0 = the value, rsi = buffer (at least 48 bytes).
# Out: rax = pointer to the text (the buffer), rdx = length.
# Mirrors print_double exactly, so the last answer's text is the
# same text that was printed: whole numbers print as integers,
# others with a decimal point and up to 15 digits.
dbl_to_str:
    push %rbx
    push %r12
    push %r13
    mov %rsi, %r12                # r12 = output buffer
    cvttsd2si %xmm0, %rax
    cvtsi2sd %rax, %xmm1
    comisd %xmm1, %xmm0
    je .Ldts_whole
    # Not whole: integer part, then '.', then digits.
    mov %rax, %r13                # r13 = integer part
    mov %rax, %rdi
    lea num_buf(%rip), %rsi
    call int_to_str               # rax = text, rdx = length
    mov %r12, %rdi                # dest = output buffer
    mov %rax, %rsi                # src = integer text
    mov %rdx, %rcx                # rcx = length so far
    mov %rcx, %rdx                # len for memcpy
    push %rcx
    call memcpy                   # copy the integer part in
    pop %rcx
    # Append '.'.
    mov %r12, %rax
    add %rcx, %rax
    movb $'.', (%rax)
    inc %rcx
    # The fractional part, digits one at a time.
    cvtsi2sd %r13, %xmm1
    subsd %xmm1, %xmm0            # xmm0 = fraction
    xor %rbx, %rbx                # rbx = digit count
    movsd dbl_ten(%rip), %xmm1
.Ldts_frac:
    cmp $15, %rbx
    jae .Ldts_done
    mulsd %xmm1, %xmm0
    cvttsd2si %xmm0, %rax
    add $'0', %rax
    mov %r12, %rdx
    add %rcx, %rdx
    movb %al, (%rdx)
    inc %rcx
    sub $'0', %rax
    cvtsi2sd %rax, %xmm2
    subsd %xmm2, %xmm0
    inc %rbx
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    je .Ldts_done
    jmp .Ldts_frac
.Ldts_done:
    mov %r12, %rax
    mov %rcx, %rdx
    pop %r13
    pop %r12
    pop %rbx
    ret
.Ldts_whole:
    # A whole number: its integer text is the whole answer.
    mov %rax, %rdi
    lea num_buf(%rip), %rsi
    call int_to_str               # rax = text, rdx = length
    mov %r12, %rdi                # dest = output buffer
    mov %rax, %rsi                # src = integer text
    mov %rdx, %rcx
    mov %rcx, %rdx                # len for memcpy
    push %rcx
    call memcpy                   # copy it to the output buffer
    pop %rcx
    mov %r12, %rax
    mov %rcx, %rdx
    pop %r13
    pop %r12
    pop %rbx
    ret

# set_last_answer_dbl: the last answer becomes a double, as text.
# In: xmm0 = the value. Preserves the callee-saved registers.
set_last_answer_dbl:
    push %rbx
    lea dbl_buf(%rip), %rsi
    call dbl_to_str               # rax = text, rdx = length
    mov %rax, %rdi
    mov %rdx, %rsi
    lea hist_number(%rip), %rdx
    call value_new_word
    mov %rax, last_ans(%rip)
    pop %rbx
    ret

# value_to_int: read an integer from a value's text.
# In: rdi = the value. Out: rax = the number, rdx = 1 when the
# text is a whole integer, 0 when it is not. A word like "12" is
# a number; a word like "red" is not.
value_to_int:
    push %rbx
    push %r12
    mov %rdi, %r12
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    mov %rax, %rsi
    lea scratch1(%rip), %rdi
    call atoi_word                # rax = number, rdx = 1 or 0
    pop %r12
    pop %rbx
    ret

# cmd_unknown: no such command. Say so, and carry on.
cmd_unknown:
    call set_last_answer_neither
    lea msg_unknown_cmd(%rip), %rsi
    call print_cstr
    mov cur_cmd_ptr(%rip), %rsi
    call print_cstr
    call print_newline
    ret

# The dispatch table: command name, then the routine that runs it.
    .section .rodata
    .align 8
dispatch_table:
    .quad cmd_keep, cmd_keep_fn
    .quad cmd_remove, cmd_remove_fn
    .quad cmd_find, cmd_find_fn
    .quad cmd_first, cmd_first_fn
    .quad cmd_last, cmd_last_fn
    .quad cmd_get, cmd_get_fn
    .quad cmd_count, cmd_count_fn
    .quad cmd_sort, cmd_sort_fn
    .quad cmd_reverse, cmd_reverse_fn
    .quad cmd_shuffle, cmd_shuffle_fn
    .quad cmd_add, cmd_add_fn
    .quad cmd_join, cmd_join_fn
    .quad cmd_split, cmd_split_fn
    .quad cmd_gather, cmd_gather_fn
    .quad cmd_flatten, cmd_flatten_fn
    .quad cmd_make, cmd_make_fn
    .quad cmd_change, cmd_change_fn
    .quad cmd_replace, cmd_replace_fn
    .quad cmd_open, cmd_open_fn
    .quad cmd_store, cmd_store_fn
    .quad cmd_load, cmd_load_fn
    .quad cmd_link, cmd_link_fn
    .quad cmd_linked, cmd_linked_fn
    .quad cmd_show, cmd_show_fn
    .quad cmd_say, cmd_say_fn
    .quad cmd_not, cmd_not_fn
    .quad cmd_and, cmd_and_fn
    .quad cmd_or, cmd_or_fn
    .quad cmd_listen, cmd_listen_fn
    .quad cmd_accept, cmd_accept_fn
    .quad cmd_write, cmd_write_fn
    .quad cmd_close, cmd_close_fn
    .quad cmd_serve, cmd_serve_fn
    .quad cmd_set, cmd_set_fn
    .quad cmd_read, cmd_read_fn
    .quad cmd_match, cmd_match_fn
    .quad cmd_run, cmd_run_fn
    .quad cmd_take, cmd_take_fn
    .quad cmd_sum, cmd_sum_fn
    .quad cmd_bytes, cmd_bytes_fn
    .quad cmd_length, cmd_length_fn
    .quad cmd_codes, cmd_codes_fn
    .quad cmd_copy, cmd_copy_fn
    .quad cmd_hash, cmd_hash_fn
    .quad 0, 0
    .section .text

# Command handlers. Each one reads the directive from the globals:
# d_words_ptr/d_words_len/d_nwords (the rest words),
# d_found_ptr/d_found_len/d_nfound (the found words),
# d_rest/d_rest_len (the rest words joined with single spaces).
# The ones marked "not built yet" jump to cmd_unknown for now and
# are filled in by later pieces.

# tmp_items and part_items: scratch arrays for building new lists.
    .section .bss
    .align 8
tmp_items:
    .skip MAX_LIST * 8
part_items:
    .skip MAX_LIST * 8
part_count:
    .skip 8
vw_items:
    .skip MAX_WORDS * 8
    .section .text

# atoi_word: read an integer from a word.
# In: rdi = pointer, rsi = length.
# Out: rax = the number, rdx = 1 when it is a whole integer, 0 when not.
# Accepts an optional leading '-' or '+', then digits only.
atoi_word:
    push %rbx
    push %r12
    mov %rdi, %r12
    xor %rbx, %rbx                # rbx = position
    xor %rax, %rax                # rax = value so far
    xor %rdx, %rdx                # rdx = negative? 0/1
    test %rsi, %rsi
    je .Law_no
    cmpb $'-', (%r12)
    je .Law_neg
    cmpb $'+', (%r12)
    je .Law_pos
    jmp .Law_digits
.Law_neg:
    mov $1, %rdx
    inc %rbx
    jmp .Law_digits
.Law_pos:
    inc %rbx
    jmp .Law_digits
.Law_digits:
    cmp %rsi, %rbx
    jae .Law_check
    movzbq (%r12,%rbx,1), %rcx
    mov %rcx, %rdi
    push %rax                  # save the value built so far
    call is_digit
    mov %rax, %rcx              # rcx = is it a digit? (the byte is spent)
    pop %rax                    # restore the value built so far
    test %rcx, %rcx
    je .Law_no
    movzbq (%r12,%rbx,1), %rcx
    sub $'0', %rcx
    imul $10, %rax
    add %rcx, %rax
    inc %rbx
    jmp .Law_digits
.Law_check:
    # There must be at least one digit.
    cmp $0, %rbx
    je .Law_no
    test %rdx, %rdx
    je .Law_ok
    # A sign alone is not a number.
    cmp $1, %rbx
    je .Law_no
    neg %rax
.Law_ok:
    mov $1, %rdx
    pop %r12
    pop %rbx
    ret
.Law_no:
    xor %rax, %rax
    xor %rdx, %rdx
    pop %r12
    pop %rbx
    ret

# strcmp_cstr: compare two null-terminated strings, like C strcmp.
# Out: rax < 0 when the first is smaller, 0 when equal, > 0 when bigger.
strcmp_cstr:
    push %rbx
    xor %rbx, %rbx
.Lscmp_loop:
    movzbq (%rdi,%rbx,1), %rax
    movzbq (%rsi,%rbx,1), %rcx
    cmp %rcx, %rax
    jne .Lscmp_diff
    test %rax, %rax
    je .Lscmp_same
    inc %rbx
    jmp .Lscmp_loop
.Lscmp_diff:
    sub %rcx, %rax
    pop %rbx
    ret
.Lscmp_same:
    xor %rax, %rax
    pop %rbx
    ret

# value_cmp: compare two values by their plain text.
# In: rdi, rsi = the values. Out: rax < 0, 0, or > 0.
value_cmp:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text
    mov %r13, %rdi
    lea scratch2(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text
    lea scratch1(%rip), %rdi
    lea scratch2(%rip), %rsi
    call strcmp_cstr
    pop %r13
    pop %r12
    pop %rbx
    ret

cmd_keep_fn:
    # Keep only the items that contain a found word. When no word
    # is found, the list stays as it is.
    cmpq $0, d_nfound(%rip)
    je .Lkeep_done
    xor %rcx, %rcx                # read index
    xor %rdx, %rdx                # write index
.Lkeep_loop:
    cmp cur_count(%rip), %rcx
    jae .Lkeep_finish
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    push %rcx
    push %rdx
    call ask_item_matches
    pop %rdx
    pop %rcx
    test %rax, %rax
    je .Lkeep_next
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rsi
    mov %rsi, (%rax,%rdx,8)
    inc %rdx
.Lkeep_next:
    inc %rcx
    jmp .Lkeep_loop
.Lkeep_finish:
    mov %rdx, cur_count(%rip)
.Lkeep_done:
    ret
cmd_remove_fn:
    # Drop the items that contain a found word. The rest stay.
    cmpq $0, d_nfound(%rip)
    je .Lremove_done
    xor %rcx, %rcx
    xor %rdx, %rdx
.Lremove_loop:
    cmp cur_count(%rip), %rcx
    jae .Lremove_finish
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    push %rcx
    push %rdx
    call ask_item_matches
    pop %rdx
    pop %rcx
    test %rax, %rax
    jne .Lremove_next
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rsi
    mov %rsi, (%rax,%rdx,8)
    inc %rdx
.Lremove_next:
    inc %rcx
    jmp .Lremove_loop
.Lremove_finish:
    mov %rdx, cur_count(%rip)
.Lremove_done:
    ret
cmd_find_fn:
    # Find the items that match a found word. Shows them, and the
    # matches become the last answer (like Python). With no found
    # word it just shows [] and leaves the last answer alone.
    cmpq $0, d_nfound(%rip)
    je .Lfind_no_word
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov cur_count(%rip), %rbx     # rbx = item count
    xor %r14, %r14                # r14 = item index
    xor %r15, %r15                # r15 = kept count
.Lfind_collect:
    cmp %rbx, %r14
    jae .Lfind_collected
    lea cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    push %rbx
    push %r14
    push %r15
    call ask_item_matches
    pop %r15
    pop %r14
    pop %rbx
    test %rax, %rax
    je .Lfind_next
    lea cur_items(%rip), %rax
    mov (%rax,%r14,8), %rcx
    lea tmp_items(%rip), %rax
    mov %rcx, (%rax,%r15,8)
    inc %r15
.Lfind_next:
    inc %r14
    jmp .Lfind_collect
.Lfind_collected:
    # Build a list value from the kept items in a fresh array
    # (value_new_list keeps the array pointer it is given).
    mov %r15, %r12                # r12 = kept count
    mov %r15, %rdi
    shl $3, %rdi                  # count * 8 bytes
    push %r12
    push %r15
    call alloc                    # rax = fresh array
    pop %r15
    pop %r12
    mov %rax, %r13                # r13 = fresh array
    xor %rbx, %rbx                # rbx = index
.Lfind_copy:
    cmp %r12, %rbx
    jae .Lfind_copied
    lea tmp_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    mov %rcx, (%r13,%rbx,8)
    inc %rbx
    jmp .Lfind_copy
.Lfind_copied:
    mov %r13, %rdi
    mov %r12, %rsi
    lea hist_list(%rip), %rdx
    call value_new_list
    mov %rax, last_ans(%rip)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
.Lfind_no_word:
    call ask_show_matches
    ret
cmd_first_fn:
    # The first item of the list.
    mov cur_count(%rip), %rax
    test %rax, %rax
    je .Lfirst_done
    lea cur_items(%rip), %rax
    mov (%rax), %rdi
    call show_value
    call print_newline
.Lfirst_done:
    ret
cmd_last_fn:
    # The last item of the list.
    mov cur_count(%rip), %rax
    test %rax, %rax
    je .Llast_done
    lea cur_items(%rip), %rcx
    dec %rax
    mov (%rcx,%rax,8), %rdi
    call show_value
    call print_newline
.Llast_done:
    ret
cmd_get_fn:
    # The item at a position: "get 2" is the second item. The first
    # whole number among the rest words is the position.
    push %rbx
    push %r12
    xor %rbx, %rbx                # rbx = word index
.Lget_loop:
    cmp d_nwords(%rip), %rbx
    jae .Lget_done
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    call atoi_word
    test %rdx, %rdx
    je .Lget_next
    # A number was found. Is it a valid position?
    mov %rax, %r12
    cmp $1, %r12
    jl .Lget_done
    cmp cur_count(%rip), %r12
    jg .Lget_done
    lea cur_items(%rip), %rax
    dec %r12
    mov (%rax,%r12,8), %rdi
    call show_value
    call print_newline
    jmp .Lget_done
.Lget_next:
    inc %rbx
    jmp .Lget_loop
.Lget_done:
    pop %r12
    pop %rbx
    ret
cmd_count_fn:
    # How many items are in the list, or how many contain a found word.
    # The count is also the last answer, so Take answer can use it.
    cmpq $0, d_nfound(%rip)
    jne .Lcount_found
    mov cur_count(%rip), %rdi
    call print_int
    call print_newline
    mov cur_count(%rip), %rdi
    call set_last_answer_int
    ret
.Lcount_found:
    call ask_count_matches
    ret

# cmd_take_fn: take the last answer, or take a list apart.
# `Take answer` appends the last answer (from Count, or from a
# `=?` question) as a new item, so a computed number becomes data
# the program can work on. Without the word 'answer' nothing
# happens: the words are filler. With no last answer yet, it is a
# failure: neither AND the message.
# `Take first` keeps only the first item, and the rest becomes the
# last answer, as a list. `Take rest` keeps the rest, and the
# first item becomes the last answer. Those two are how a program
# takes a list apart, one item at a time, and puts it back with
# Take answer and Flatten.
cmd_take_fn:
    push %rbx
    push %r12
    mov d_nwords(%rip), %r12
    xor %rbx, %rbx                # rbx = word index
.Ltake_loop:
    cmp %r12, %rbx
    jae .Ltake_done               # no qualifier word: nothing happens
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea str_first(%rip), %rdx
    mov $5, %rcx
    call memeq_ci                 # rax = 1 when this word is 'first'
    test %rax, %rax
    jne .Ltake_first
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea str_rest(%rip), %rdx
    mov $4, %rcx
    call memeq_ci                 # rax = 1 when this word is 'rest'
    test %rax, %rax
    jne .Ltake_rest
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea str_answer(%rip), %rdx
    mov $6, %rcx
    call memeq_ci                 # rax = 1 when this word is 'answer'
    test %rax, %rax
    jne .Ltake_found
    inc %rbx
    jmp .Ltake_loop
.Ltake_first:
    # The list becomes [first item]; the rest becomes the last
    # answer, as a list value. An empty list takes nothing.
    mov cur_count(%rip), %rax
    test %rax, %rax
    je .Ltake_done
    mov %rax, %rcx                # rcx = count
    dec %rcx                      # rcx = rest count (0 when alone)
    mov %rcx, %rdi
    shl $3, %rdi
    push %rcx
    call alloc                    # rax = fresh array (valid for 0)
    pop %rcx
    mov %rax, %r12                # r12 = fresh array
    mov %rax, %rdi                # dest = the fresh array
    lea cur_items(%rip), %rsi
    lea 8(%rsi), %rsi             # src = cur_items + 1 (the rest)
    mov %rcx, %rdx
    shl $3, %rdx
    push %rcx
    call memcpy                   # copy the rest items in
    pop %rcx
    mov %r12, %rdi
    mov %rcx, %rsi
    lea hist_target(%rip), %rdx
    call value_new_list           # rax = the rest as a list value
    mov %rax, last_ans(%rip)
    movq $1, cur_count(%rip)
    jmp .Ltake_done
.Ltake_rest:
    # The list becomes the rest; the first item becomes the last
    # answer. An empty list takes nothing.
    mov cur_count(%rip), %rax
    test %rax, %rax
    je .Ltake_done
    lea cur_items(%rip), %rdx
    mov (%rdx), %rax              # rax = first item
    mov %rax, last_ans(%rip)
    # Shift the rest down by one.
    mov cur_count(%rip), %rcx
    dec %rcx                      # rcx = new count
    xor %rbx, %rbx                # rbx = index
.Ltake_shift:
    cmp %rcx, %rbx
    jae .Ltake_shifted
    lea cur_items(%rip), %rax
    mov 8(%rax,%rbx,8), %rdx
    mov %rdx, (%rax,%rbx,8)
    inc %rbx
    jmp .Ltake_shift
.Ltake_shifted:
    mov %rcx, cur_count(%rip)
    jmp .Ltake_done
.Ltake_found:
    mov last_ans(%rip), %rax
    test %rax, %rax
    je .Ltake_no_ans
    mov cur_count(%rip), %rcx
    cmp $MAX_LIST, %rcx
    jae .Ltake_done               # a full list takes nothing, like Add
    lea cur_items(%rip), %rdx
    mov %rax, (%rdx,%rcx,8)
    inc %rcx
    mov %rcx, cur_count(%rip)
    jmp .Ltake_done
.Ltake_no_ans:
    call set_last_answer_neither
    lea msg_no_answer(%rip), %rsi
    call print_cstr
    call print_newline
.Ltake_done:
    pop %r12
    pop %rbx
    ret

# cmd_sum_fn: add the numbers in the list.
# The list becomes their sum, as one number. Items that are not
# numbers are ignored.
cmd_sum_fn:
    push %rbx
    push %r12
    xor %r12, %r12                # r12 = total
    mov cur_count(%rip), %rbx
    xor %rcx, %rcx                # rcx = index
.Lsum_loop:
    cmp %rbx, %rcx
    jae .Lsum_done
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    push %rbx
    push %rcx
    push %r12
    call value_to_int             # rax = number, rdx = 1 or 0
    pop %r12
    pop %rcx
    pop %rbx
    test %rdx, %rdx
    je .Lsum_next
    add %rax, %r12
.Lsum_next:
    inc %rcx
    jmp .Lsum_loop
.Lsum_done:
    mov %r12, %rdi
    call int_value                # rax = the sum as a value
    lea cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
    mov %rax, last_ans(%rip)
    pop %r12
    pop %rbx
    ret

# cmd_bytes_fn: turn each number into its 4 little-endian bytes.
# 1000 becomes 232, 3, 0, 0. Each number keeps its low 32 bits.
# An item that is not a number is a failure: neither AND the
# message, and the list is unchanged. Too many bytes for the list
# is a failure too.
cmd_bytes_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov cur_count(%rip), %rax
    shl $2, %rax                  # 4 bytes per item
    cmp $MAX_LIST, %rax
    ja .Lbytes_big
    mov cur_count(%rip), %rbx     # rbx = item count
    xor %rcx, %rcx                # rcx = item index
    xor %r13, %r13                # r13 = output position in tmp_items
.Lbytes_loop:
    cmp %rbx, %rcx
    jae .Lbytes_done
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    push %rbx
    push %rcx
    push %r13
    push %r14
    call value_to_int             # rax = number, rdx = 1 or 0
    pop %r14
    pop %r13
    pop %rcx
    pop %rbx
    test %rdx, %rdx
    je .Lbytes_bad
    mov %rax, %r14
    movl %r14d, %r14d             # keep the low 32 bits
    mov %rcx, %r12                # r12 = item index (rcx is reused
                                  # as the shift count below, so the
                                  # index must live somewhere safe)
    xor %r15, %r15                # r15 = byte position 0..3
.Lbytes_four:
    cmp $4, %r15
    jae .Lbytes_next
    mov %r14, %rax
    mov %r15, %rcx
    shl $3, %rcx                  # shift = 8 * position
    shr %cl, %rax
    and $0xFF, %rax
    push %rbx
    push %rcx
    push %r13
    push %r14
    push %r15
    mov %rax, %rdi
    call int_value                # rax = the byte as a value
    pop %r15
    pop %r14
    pop %r13
    pop %rcx
    pop %rbx
    lea tmp_items(%rip), %rdx
    mov %rax, (%rdx,%r13,8)
    inc %r13
    inc %r15
    jmp .Lbytes_four
.Lbytes_next:
    mov %r12, %rcx                # restore the item index, then move on
    inc %rcx
    jmp .Lbytes_loop
.Lbytes_done:
    # Copy tmp_items back into the working list.
    lea tmp_items(%rip), %rax
    lea cur_items(%rip), %rdx
    mov %r13, %rcx                # rcx = new count
    xor %rbx, %rbx
.Lbytes_copy:
    cmp %rcx, %rbx
    jae .Lbytes_copied
    mov (%rax,%rbx,8), %rsi
    mov %rsi, (%rdx,%rbx,8)
    inc %rbx
    jmp .Lbytes_copy
.Lbytes_copied:
    mov %rcx, cur_count(%rip)
    jmp .Lbytes_ret
.Lbytes_big:
    call set_last_answer_neither
    lea msg_bytes_big(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lbytes_ret
.Lbytes_bad:
    # The bad item is still in cur_items[rcx]. Print it, then fail.
    push %rcx
    call set_last_answer_neither
    lea msg_bytes_bad(%rip), %rsi
    call print_cstr
    pop %rcx
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    call print_str
    lea msg_not_number(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lbytes_ret
.Lbytes_ret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cmd_length_fn: each item becomes its length.
# A text item becomes its length in characters; a nested list
# becomes the count of its items.
cmd_length_fn:
    push %rbx
    push %r12
    mov cur_count(%rip), %rbx
    xor %rcx, %rcx                # rcx = index
.Llen_loop:
    cmp %rbx, %rcx
    jae .Llen_done
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %r12       # r12 = the item
    mov V_ITEMS(%r12), %rax
    test %rax, %rax
    jne .Llen_list
    # A word: its text length.
    push %rcx
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length
    pop %rcx
    jmp .Llen_make
.Llen_list:
    mov V_COUNT(%r12), %rax       # rax = item count
.Llen_make:
    push %rbx
    push %rcx
    mov %rax, %rdi
    call int_value                # rax = the length as a value
    pop %rcx
    pop %rbx
    lea cur_items(%rip), %rdx
    mov %rax, (%rdx,%rcx,8)
    inc %rcx
    jmp .Llen_loop
.Llen_done:
    pop %r12
    pop %rbx
    ret

# cmd_codes_fn: turn each text item into its bytes.
# A word becomes its characters' byte values, as numbers, in
# order. That is how a string becomes data the compiler can lay
# out. The text of a nested list is its items joined with spaces.
cmd_codes_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov cur_count(%rip), %rbx     # rbx = item count
    xor %r13, %r13                # r13 = output position in tmp_items
    xor %rcx, %rcx                # rcx = item index
.Lcodes_loop:
    cmp %rbx, %rcx
    jae .Lcodes_done
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %rbx
    push %rcx
    push %r13
    call value_text               # rax = length, scratch1 = text
    pop %r13
    pop %rcx
    pop %rbx
    # rax = text length. Keep it in r12: int_value below returns
    # its value in rax, so the length cannot live in rax across
    # that call. Check the output still fits.
    mov %rax, %r12                # r12 = text length
    mov %r13, %rdx
    add %r12, %rdx                # rdx = new output position
    cmp $MAX_LIST, %rdx
    ja .Lcodes_big
    # For each byte of the text, make a number value in tmp_items.
    xor %r14, %r14                # r14 = byte index
.Lcodes_bytes:
    cmp %r12, %r14
    jae .Lcodes_next
    lea scratch1(%rip), %rdx
    movzbq (%rdx,%r14,1), %rdi    # rdi = the byte value
    push %rbx
    push %rcx
    push %r13
    push %r14
    call int_value                # rax = the byte as a value
    pop %r14
    pop %r13
    pop %rcx
    pop %rbx
    lea tmp_items(%rip), %rdx
    mov %rax, (%rdx,%r13,8)
    inc %r13
    inc %r14
    jmp .Lcodes_bytes
.Lcodes_next:
    inc %rcx
    jmp .Lcodes_loop
.Lcodes_done:
    # Copy tmp_items back into the working list.
    lea tmp_items(%rip), %rax
    lea cur_items(%rip), %rdx
    mov %r13, %rcx                # rcx = new count
    xor %rbx, %rbx
.Lcodes_copy:
    cmp %rcx, %rbx
    jae .Lcodes_copied
    mov (%rax,%rbx,8), %rsi
    mov %rsi, (%rdx,%rbx,8)
    inc %rbx
    jmp .Lcodes_copy
.Lcodes_copied:
    mov %rcx, cur_count(%rip)
    jmp .Lcodes_ret
.Lcodes_big:
    call set_last_answer_neither
    lea msg_bytes_big(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lcodes_ret
.Lcodes_ret:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
cmd_sort_fn:
    # Put the items in order, smallest first, by their plain text.
    # An insertion sort, which is stable: equal items keep their order.
    push %rbx
    push %r12
    push %r13
    push %r14
    mov cur_count(%rip), %rbx     # rbx = count
    cmp $2, %rbx
    jb .Lsort_done
    mov $1, %r13                  # r13 = i, starting at the second item
.Lsort_outer:
    cmp %rbx, %r13
    jae .Lsort_done
    lea cur_items(%rip), %rax
    mov (%rax,%r13,8), %r12       # r12 = the key item
    mov %r13, %r14
    dec %r14                      # r14 = j
.Lsort_inner:
    cmp $0, %r14
    jl .Lsort_place
    lea cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    mov %r12, %rsi
    call value_cmp
    cmp $0, %rax
    jle .Lsort_place
    # items[j] is bigger than the key: move it one place up.
    lea cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    lea 1(%r14), %rcx
    mov %rdi, (%rax,%rcx,8)
    dec %r14
    jmp .Lsort_inner
.Lsort_place:
    lea cur_items(%rip), %rax
    lea 1(%r14), %rcx
    mov %r12, (%rax,%rcx,8)
    inc %r13
    jmp .Lsort_outer
.Lsort_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
cmd_reverse_fn:
    # Turn the list around, last first.
    push %rbx
    mov cur_count(%rip), %rax
    test %rax, %rax
    je .Lreverse_done
    xor %rbx, %rbx                # rbx = left index
    dec %rax                      # rax = right index
.Lreverse_loop:
    cmp %rax, %rbx
    jae .Lreverse_done
    lea cur_items(%rip), %rcx
    mov (%rcx,%rbx,8), %rdi
    mov (%rcx,%rax,8), %rsi
    mov %rsi, (%rcx,%rbx,8)
    mov %rdi, (%rcx,%rax,8)
    inc %rbx
    dec %rax
    jmp .Lreverse_loop
.Lreverse_done:
    pop %rbx
    ret
cmd_shuffle_fn:
    # Mix the items into a random order (Fisher-Yates). The reference
    # uses its own random source, so the exact order differs; a shuffle
    # has no one right order. The seed here is the clock.
    push %rbx
    push %r12
    push %r13
    call now_sec
    mov %rax, %r12                # r12 = the seed (seconds)
    # Mix in the nanoseconds for a better seed.
    lea timespec_buf(%rip), %rax
    mov 8(%rax), %rax
    xor %rax, %r12
    test %r12, %r12
    jne .Lshuffle_seed_ok
    mov $0x9e3779b97f4a7c15, %r12
.Lshuffle_seed_ok:
    mov cur_count(%rip), %rbx
    cmp $2, %rbx
    jb .Lshuffle_done
    mov %rbx, %r13
    dec %r13                      # r13 = i, from the last index down
.Lshuffle_loop:
    cmp $0, %r13
    je .Lshuffle_done
    # A xorshift step, then j = seed % (i + 1).
    mov %r12, %rax
    shl $13, %rax
    xor %rax, %r12
    mov %r12, %rax
    shr $7, %rax
    xor %rax, %r12
    mov %r12, %rax
    shl $17, %rax
    xor %rax, %r12
    mov %r12, %rax
    xor %rdx, %rdx
    lea 1(%r13), %rcx
    div %rcx                      # rdx = j
    lea cur_items(%rip), %rax
    mov (%rax,%r13,8), %rdi
    mov (%rax,%rdx,8), %rsi
    mov %rsi, (%rax,%r13,8)
    mov %rdi, (%rax,%rdx,8)
    dec %r13
    jmp .Lshuffle_loop
.Lshuffle_done:
    pop %r13
    pop %r12
    pop %rbx
    ret
cmd_add_fn:
    # Add items to the list. The rest words become one entry.
    push %rbx
    push %r12
    push %r13
    mov d_nwords(%rip), %r12
    test %r12, %r12
    je .Ladd_done
    mov cur_count(%rip), %rax
    cmp $MAX_LIST, %rax
    jae .Ladd_done
    # Build an array of word values from the rest words.
    mov %r12, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbx                # rbx = items array
    xor %rcx, %rcx
.Ladd_loop:
    cmp %r12, %rcx
    jae .Ladd_build
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rcx,8), %rsi
    lea hist_added(%rip), %rdx
    push %rbx
    push %rcx
    push %r12
    call value_new_word
    pop %r12
    pop %rcx
    pop %rbx
    mov %rax, (%rbx,%rcx,8)
    inc %rcx
    jmp .Ladd_loop
.Ladd_build:
    mov %rbx, %rdi
    mov %r12, %rsi
    lea hist_added(%rip), %rdx
    call value_new_list
    # Append the new entry to the working list.
    lea cur_items(%rip), %rcx
    mov cur_count(%rip), %rdx
    mov %rax, (%rcx,%rdx,8)
    incq cur_count(%rip)
.Ladd_done:
    pop %r13
    pop %r12
    pop %rbx
    ret
# find_keyword: find a whole word among the rest words.
# In: rdi = word pointer, rsi = word length.
# Out: rax = its index, or -1 when the word is not there.
find_keyword:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12                # r12 = the word to find
    mov %rsi, %r13                # r13 = its length
    xor %rbx, %rbx                # rbx = word index
.Lfk_loop:
    cmp d_nwords(%rip), %rbx
    jae .Lfk_no
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    mov %r12, %rdx
    mov %r13, %rcx
    push %rbx
    call memeq
    pop %rbx
    test %rax, %rax
    jne .Lfk_found
    inc %rbx
    jmp .Lfk_loop
.Lfk_no:
    mov $-1, %rax
    jmp .Lfk_done
.Lfk_found:
    mov %rbx, %rax
.Lfk_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# separator_text: join the rest words from an index on with single
# spaces, into sep_buf. In: rdi = index of the first word.
# Out: rax = pointer, rdx = length, or rax = 0 when there are no
# words from that index on.
separator_text:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12                # r12 = first word index
    cmp d_nwords(%rip), %r12
    jae .Lst_none
    lea sep_buf(%rip), %r13       # r13 = where the next word goes
    mov %r12, %rbx                # rbx = word index
.Lst_loop:
    cmp d_nwords(%rip), %rbx
    jae .Lst_done
    cmp %r12, %rbx
    je .Lst_word
    movb $' ', (%r13)
    inc %r13
.Lst_word:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rdx
    mov %r13, %rdi
    call memcpy
    add %rdx, %r13
    inc %rbx
    jmp .Lst_loop
.Lst_done:
    movb $0, (%r13)
    lea sep_buf(%rip), %rax
    mov %r13, %rdx
    lea sep_buf(%rip), %rcx
    sub %rcx, %rdx
    jmp .Lst_ret
.Lst_none:
    xor %rax, %rax
    xor %rdx, %rdx
.Lst_ret:
    pop %r13
    pop %r12
    pop %rbx
    ret

# resolve_separator: turn the separator words into the separator
# itself. In: rdi = pointer, rsi = length (0 when there is none).
# Out: rax = pointer, rdx = length; rax = 0 when the separator is
# missing or empty (a failure: neither + a message).
#   space  -> one space
#   comma  -> comma + space
#   "text" -> the text inside the quotes
#   other  -> the words themselves, as they are
resolve_separator:
    test %rsi, %rsi
    je .Lrs_none
    # "space"?
    lea str_sep_space(%rip), %rdx
    mov $5, %rcx
    call memeq
    test %rax, %rax
    jne .Lrs_space
    # "comma"?
    lea str_sep_comma(%rip), %rdx
    mov $5, %rcx
    call memeq
    test %rax, %rax
    jne .Lrs_comma
    # Quoted: at least two long, starts and ends with a quote.
    cmp $2, %rsi
    jb .Lrs_as_is
    cmpb $'"', (%rdi)
    jne .Lrs_as_is
    movzbq -1(%rdi,%rsi,1), %rax
    cmp $'"', %rax
    jne .Lrs_as_is
    # Inside the quotes: empty means the separator is missing.
    cmp $2, %rsi
    je .Lrs_none
    lea 1(%rdi), %rax
    mov %rsi, %rdx
    sub $2, %rdx
    ret
.Lrs_as_is:
    mov %rdi, %rax
    mov %rsi, %rdx
    ret
.Lrs_space:
    lea str_one_space(%rip), %rax
    mov $1, %rdx
    ret
.Lrs_comma:
    lea str_comma_space(%rip), %rax
    mov $2, %rdx
    ret
.Lrs_none:
    xor %rax, %rax
    xor %rdx, %rdx
    ret

# join_items_text: join the working list's item texts with a
# separator, into a fresh heap buffer.
# In: rdi = separator pointer, rsi = separator length.
# Out: rax = pointer, rdx = length. The buffer is null-terminated.
join_items_text:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = separator pointer
    mov %rsi, %r13                # r13 = separator length
    # First pass: how long is the joined text?
    xor %r14, %r14                # r14 = total length
    xor %rbx, %rbx                # rbx = item index
.Ljit_len:
    cmp cur_count(%rip), %rbx
    jae .Ljit_alloc
    test %rbx, %rbx
    je .Ljit_len_item
    add %r13, %r14                # one separator between items
.Ljit_len_item:
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    add %rax, %r14
    inc %rbx
    jmp .Ljit_len
.Ljit_alloc:
    lea 1(%r14), %rdi
    call alloc
    mov %rax, %r15                # r15 = the buffer
    mov %rax, %r14                # r14 = where the next byte goes
    xor %rbx, %rbx                # rbx = item index
.Ljit_fill:
    cmp cur_count(%rip), %rbx
    jae .Ljit_done
    test %rbx, %rbx
    je .Ljit_fill_item
    # Copy the separator in.
    mov %r14, %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    call memcpy
    add %r13, %r14
.Ljit_fill_item:
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    mov %r14, %rdi
    call memcpy
    add %rdx, %r14
    inc %rbx
    jmp .Ljit_fill
.Ljit_done:
    movb $0, (%r14)
    mov %r15, %rax
    mov %r14, %rdx
    sub %r15, %rdx                # rdx = length written
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

cmd_join_fn:
    # Join words with a separator: the word "with" marks the new
    # form. Without "with", or with "with" as the last word,
    # joining two lists is not built yet, and nothing happens,
    # as before.
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    lea str_kw_with(%rip), %rdi
    mov $4, %rsi
    call find_keyword
    cmp $-1, %rax
    je .Lj_done
    lea 1(%rax), %rcx             # rcx = index after "with"
    cmp d_nwords(%rip), %rcx
    jae .Lj_done                  # "with" is the last word
    mov %rcx, %rdi
    call separator_text           # rax = words, rdx = length
    mov %rax, %rdi
    mov %rdx, %rsi
    call resolve_separator        # rax = separator, rdx = length
    test %rax, %rax
    je .Lj_bad
    mov %rax, %rdi
    mov %rdx, %rsi
    call join_items_text          # rax = joined text, rdx = length
    mov %rax, %rdi
    mov %rdx, %rsi
    lea hist_joined(%rip), %rdx
    call value_new_word           # rax = the joined text value
    lea cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
    mov %rax, last_ans(%rip)
    jmp .Lj_done
.Lj_bad:
    # A failed command returns neither AND prints its message.
    call set_last_answer_neither
    lea msg_no_understand_join(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
.Lj_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
# scratch3: a large scratch buffer for replaced text.
    .section .bss
    .align 8
scratch3:
    .skip 65536
    .section .text

# str_replace: replace every occurrence of one string with another.
# In: rdi = source pointer, rsi = source length, rdx = old pointer,
# rcx = old length, r8 = new pointer, r9 = new length,
# stack: destination buffer, destination size (pushed by caller as
# two extra arguments? No: r10 = destination, r11 = size.)
# Simpler calling convention: rdi = src, rsi = src len, rdx = old,
# rcx = old len, r8 = new, r9 = new len, r10 = dst, r11 = dst size.
# Out: rax = length written. The destination is null-terminated.
# When the old string is empty, the source is copied unchanged.
str_replace:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # src
    mov %rsi, %r13                # src len
    mov %rdx, %r14                # old
    mov %rcx, %r15                # old len
    # r8 = new, r9 = new len, r10 = dst, r11 = dst size (kept)
    xor %rbx, %rbx                # rbx = position in src
    xor %rax, %rax                # rax = length written
    test %r15, %r15
    je .Lsr_copy_all
.Lsr_loop:
    cmp %r13, %rbx
    jae .Lsr_done
    # Is there room for the old string here?
    mov %r13, %rcx
    sub %rbx, %rcx
    cmp %r15, %rcx
    jb .Lsr_copy_byte
    # Does old match at this position?
    lea (%r12,%rbx,1), %rdi
    mov %r15, %rsi
    mov %r14, %rdx
    mov %r15, %rcx
    push %rax                  # save the length written
    call memeq
    mov %rax, %rcx             # rcx = did it match? (save before restoring)
    pop %rax                   # restore the length written
    test %rcx, %rcx
    je .Lsr_copy_byte
    # Match: copy the new string to the destination.
    mov %r11, %rcx
    sub %rax, %rcx
    cmp %r9, %rcx
    jb .Lsr_done                  # no room: stop
    lea (%r10,%rax,1), %rdi
    mov %r8, %rsi
    mov %r9, %rdx
    push %rax
    push %rbx
    call memcpy
    pop %rbx
    pop %rax
    add %r9, %rax
    add %r15, %rbx
    jmp .Lsr_loop
.Lsr_copy_byte:
    mov %r11, %rcx
    sub %rax, %rcx
    cmp $2, %rcx
    jb .Lsr_done                  # need room for the byte and the null
    movzbq (%r12,%rbx,1), %rcx
    mov %cl, (%r10,%rax,1)
    inc %rax
    inc %rbx
    jmp .Lsr_loop
.Lsr_copy_all:
    # No old string: copy the source, capped at the destination size.
    mov %r13, %rcx
    mov %r11, %rdx
    dec %rdx
    cmp %rdx, %rcx
    cmovb %rdx, %rcx
    mov %r12, %rsi
    mov %r10, %rdi
    mov %rcx, %rdx
    call memcpy
    mov %rcx, %rax
.Lsr_done:
    movb $0, (%r10,%rax,1)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# rep_old_ptr/rep_old_len/rep_new_ptr/rep_new_len: the word being
# replaced and its replacement, kept in globals so the recursive
# replace_value does not have to carry them in registers.
    .section .bss
    .align 8
rep_old_ptr:
    .skip 8
rep_old_len:
    .skip 8
rep_new_ptr:
    .skip 8
rep_new_len:
    .skip 8
    .section .text

# replace_value: replace a word everywhere inside one value.
# In: rdi = the value. The word and its replacement come from the
# rep_old/rep_new globals (set by Replace before it calls this).
# Out: rax = the new value (history "replaced").
# Lists are rebuilt with replaced children; words get new text.
replace_value:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r14                # r14 = the value
    mov V_ITEMS(%r14), %rax
    test %rax, %rax
    je .Lrv_word
    # A list: replace each child, build a new list.
    mov %rax, %rbx                # rbx = items array
    mov V_COUNT(%r14), %r12       # r12 = count
    mov %r12, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %r13                # r13 = new items array
    xor %rcx, %rcx                # rcx = index
.Lrv_loop:
    cmp %r12, %rcx
    jae .Lrv_build
    mov (%rbx,%rcx,8), %rdi
    push %rcx                     # the index is not safe across the call
    call replace_value
    pop %rcx
    mov %rax, (%r13,%rcx,8)
    inc %rcx
    jmp .Lrv_loop
.Lrv_build:
    mov %r13, %rdi
    mov %r12, %rsi
    lea hist_replaced(%rip), %rdx
    call value_new_list
    jmp .Lrv_done
.Lrv_word:
    # A word: replace inside its text, using scratch3.
    mov V_TEXT(%r14), %rdi
    call strlen
    mov %rax, %rsi                # rsi = text length
    mov V_TEXT(%r14), %rdi        # rdi = text
    mov rep_old_ptr(%rip), %rdx
    mov rep_old_len(%rip), %rcx
    mov rep_new_ptr(%rip), %r8
    mov rep_new_len(%rip), %r9
    lea scratch3(%rip), %r10
    mov $65536, %r11
    call str_replace
    # rax = new length. Make a word value from scratch3.
    lea scratch3(%rip), %rdi
    mov %rax, %rsi
    lea hist_replaced(%rip), %rdx
    call value_new_word
.Lrv_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret


# str_upper: upper-case a string in place.
# In: rdi = pointer, rsi = length.
str_upper:
    xor %rcx, %rcx
.Lsu_loop:
    cmp %rsi, %rcx
    jae .Lsu_done
    movzbq (%rdi,%rcx,1), %rax
    cmp $'a', %rax
    jb .Lsu_next
    cmp $'z', %rax
    ja .Lsu_next
    sub $32, %rax
    mov %al, (%rdi,%rcx,1)
.Lsu_next:
    inc %rcx
    jmp .Lsu_loop
.Lsu_done:
    ret

# str_lower: lower-case a string in place.
# In: rdi = pointer, rsi = length.
str_lower:
    xor %rcx, %rcx
.Lsl_loop:
    cmp %rsi, %rcx
    jae .Lsl_done
    movzbq (%rdi,%rcx,1), %rax
    cmp $'A', %rax
    jb .Lsl_next
    cmp $'Z', %rax
    ja .Lsl_next
    add $32, %rax
    mov %al, (%rdi,%rcx,1)
.Lsl_next:
    inc %rcx
    jmp .Lsl_loop
.Lsl_done:
    ret

# word_in_array: is a word in a list of words?
# In: rdi = word pointer, rsi = word length, rdx = pointer array,
# rcx = length array, r8 = count. Out: rax = 1 if present, else 0.
word_in_array:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = the word
    mov %rsi, %r13                # r13 = the word length
    mov %rdx, %r14                # r14 = pointer array
    mov %rcx, %r15                # r15 = length array
    mov %r8, %rbx                 # rbx = count
    xor %r10, %r10                # r10 = index
.Lwa_loop:
    cmp %rbx, %r10
    jae .Lwa_no
    mov (%r14,%r10,8), %rdi
    mov (%r15,%r10,8), %rsi
    mov %r12, %rdx
    mov %r13, %rcx
    push %r10
    push %rbx
    call memeq
    pop %rbx
    pop %r10
    test %rax, %rax
    jne .Lwa_yes
    inc %r10
    jmp .Lwa_loop
.Lwa_no:
    xor %rax, %rax
    jmp .Lwa_done
.Lwa_yes:
    mov $1, %rax
.Lwa_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# value_words: the words inside a value, as word values.
# In: rdi = the value.
# Out: rdi = array of word values, rsi = count.
# A word gives just itself. A list of words gives its children.
# A list holding other lists is split from its plain text.
value_words:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12                # r12 = the value
    mov V_ITEMS(%r12), %rax
    test %rax, %rax
    je .Lvw_word
    # A list: are all the children words?
    mov %rax, %rbx                # rbx = items array
    mov V_COUNT(%r12), %r13       # r13 = count
    xor %r14, %r14                # r14 = index
.Lvw_check:
    cmp %r13, %r14
    jae .Lvw_all_words
    mov (%rbx,%r14,8), %rax
    mov V_ITEMS(%rax), %rax
    test %rax, %rax
    jne .Lvw_nested
    inc %r14
    jmp .Lvw_check
.Lvw_all_words:
    mov %rbx, %rdi
    mov %r13, %rsi
    jmp .Lvw_done
.Lvw_nested:
    # Split the plain text into words.
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    call split_words              # fills w_ptr/w_len/w_count
    mov w_count(%rip), %r13       # r13 = word count
    xor %r14, %r14                # r14 = index
.Lvw_build:
    cmp %r13, %r14
    jae .Lvw_built
    lea w_ptr(%rip), %rax
    mov (%rax,%r14,8), %rdi
    lea w_len(%rip), %rax
    mov (%rax,%r14,8), %rsi
    lea hist_words(%rip), %rdx
    push %r13
    push %r14
    call value_new_word
    pop %r14
    pop %r13
    lea vw_items(%rip), %rdx
    mov %rax, (%rdx,%r14,8)
    inc %r14
    jmp .Lvw_build
.Lvw_built:
    lea vw_items(%rip), %rdi
    mov %r13, %rsi
    jmp .Lvw_done
.Lvw_word:
    lea vw_items(%rip), %rax
    mov %r12, (%rax)
    lea vw_items(%rip), %rdi
    mov $1, %rsi
.Lvw_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# value_has_word: does a value contain a word (whole word)?
# In: rdi = the value, rsi = word pointer, rdx = word length.
# Out: rax = 1 if present, else 0.
# value_has_word: does a value contain a word, whole-word?
# In: rdi = value, rsi = word pointer, rdx = word length.
# Out: rax = 1/0.
# (The Python rule: take the value's plain text, split it on
# whitespace, and see if the word is among the pieces. So a word
# value holding "fake ozempic" contains both "fake" and "ozempic".)
value_has_word:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rsi, %r12                # r12 = the word
    mov %rdx, %r13                # r13 = the word length
    # Get the value's plain text into scratch1.
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    # Split the text into words (w_ptr/w_len/w_count).
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    call split_words
    mov w_count(%rip), %r14
    xor %rbx, %rbx
.Lvhw_loop:
    cmp %r14, %rbx
    jae .Lvhw_no
    lea w_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea w_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    mov %r12, %rdx
    mov %r13, %rcx
    push %rbx
    push %r12
    push %r13
    push %r14
    call memeq
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    jne .Lvhw_yes
    inc %rbx
    jmp .Lvhw_loop
.Lvhw_no:
    xor %rax, %rax
    jmp .Lvhw_done
.Lvhw_yes:
    mov $1, %rax
.Lvhw_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# item_has_found: does a value contain any found word?
# In: rdi = the value. Out: rax = 1 if it does, else 0.
item_has_found:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12                # r12 = the value
    xor %rbx, %rbx                # rbx = found-word index
.Lihf_loop:
    cmp d_nfound(%rip), %rbx
    jae .Lihf_no
    lea d_found_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea d_found_len(%rip), %rax
    mov (%rax,%rbx,8), %rdx
    mov %r12, %rdi
    push %rbx
    call value_has_word
    pop %rbx
    test %rax, %rax
    jne .Lihf_yes
    inc %rbx
    jmp .Lihf_loop
.Lihf_no:
    xor %rax, %rax
    jmp .Lihf_done
.Lihf_yes:
    mov $1, %rax
.Lihf_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# split_close_part: turn the items in tmp_items[0..r12) into a list
# value and append it to part_items. In: r12 = part size.
# Preserves rbx. On return, r12 is 0 (a fresh part starts).
split_close_part:
    push %rbx
    push %r12
    mov %r12, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rcx                # rcx = new items array
    xor %rdx, %rdx
.Lscp_copy:
    cmp %r12, %rdx
    jae .Lscp_built
    lea tmp_items(%rip), %rax
    mov (%rax,%rdx,8), %rax
    mov %rax, (%rcx,%rdx,8)
    inc %rdx
    jmp .Lscp_copy
.Lscp_built:
    mov %rcx, %rdi
    mov %r12, %rsi
    lea hist_split(%rip), %rdx
    call value_new_list
    mov part_count(%rip), %rdx
    lea part_items(%rip), %rcx
    mov %rax, (%rcx,%rdx,8)
    incq part_count(%rip)
    pop %r12
    pop %rbx
    xor %r12, %r12                # a fresh part starts
    ret

cmd_split_fn:
    # Split text by a separator: the word "by" marks the new form.
    # The words before it only name the text; the text itself comes
    # from the working list. Without "by", or with "by" as the last
    # word, split the list into parts at a found word (the old form).
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    lea str_kw_by(%rip), %rdi
    mov $2, %rsi
    call find_keyword
    cmp $-1, %rax
    je .Lsp_old
    lea 1(%rax), %rcx             # rcx = index after "by"
    cmp d_nwords(%rip), %rcx
    jae .Lsp_old                  # "by" is the last word
    mov %rcx, %rdi
    call separator_text           # rax = words, rdx = length
    mov %rax, %rdi
    mov %rdx, %rsi
    call resolve_separator        # rax = separator, rdx = length
    test %rax, %rax
    je .Lsp_bad
    mov %rax, %r12                # r12 = separator pointer
    mov %rdx, %r13                # r13 = separator length
    # The text to split: the items' texts joined with one space.
    lea str_one_space(%rip), %rdi
    mov $1, %rsi
    call join_items_text          # rax = text, rdx = length
    mov %rax, %r14                # r14 = text pointer
    mov %rdx, %r15                # r15 = text length
    # Split the text at every occurrence of the separator. Empty
    # pieces are kept, like Python's split: "a,,b" by "," gives
    # "a", "", "b". An empty text is one empty piece.
    sub $32, %rsp
    movq $0, 0(%rsp)              # piece start
    movq $0, 8(%rsp)              # piece count
    xor %rbx, %rbx                # rbx = scan position
.Lsp_scan:
    # Find the separator at or after the scan position.
    mov %r14, %rdi
    mov %r15, %rsi
    mov %r12, %rdx
    mov %r13, %rcx
    mov %rbx, %r8
    call find_substr              # rax = position, or -1
    cmp $-1, %rax
    je .Lsp_last_piece
    mov %rax, 16(%rsp)            # save the match position
    # The piece is the text from the piece start to the match.
    mov 0(%rsp), %rax             # rax = piece start
    lea (%r14,%rax,1), %rdi
    mov 16(%rsp), %rcx
    sub %rax, %rcx                # rcx = piece length
    mov %rcx, %rsi
    lea hist_split(%rip), %rdx
    call value_new_word           # rax = the piece value
    # Append it, unless the list is already full.
    cmpq $MAX_LIST, 8(%rsp)
    jae .Lsp_build
    mov 8(%rsp), %rdx
    lea tmp_items(%rip), %rcx
    mov %rax, (%rcx,%rdx,8)
    incq 8(%rsp)
    # The next piece starts after the separator.
    mov 16(%rsp), %rax
    add %r13, %rax
    mov %rax, 0(%rsp)
    mov %rax, %rbx                # scan from there
    jmp .Lsp_scan
.Lsp_last_piece:
    # The last piece: from the piece start to the end of the text.
    mov 0(%rsp), %rax             # rax = piece start
    lea (%r14,%rax,1), %rdi
    mov %r15, %rsi
    sub %rax, %rsi                # rsi = piece length
    lea hist_split(%rip), %rdx
    call value_new_word
    cmpq $MAX_LIST, 8(%rsp)
    jae .Lsp_build
    mov 8(%rsp), %rdx
    lea tmp_items(%rip), %rcx
    mov %rax, (%rcx,%rdx,8)
    incq 8(%rsp)
.Lsp_build:
    # The working list becomes the pieces.
    mov 8(%rsp), %rcx             # rcx = piece count
    xor %rdx, %rdx
.Lsp_copy:
    cmp %rcx, %rdx
    jae .Lsp_set
    lea tmp_items(%rip), %rax
    mov (%rax,%rdx,8), %rax
    lea cur_items(%rip), %rsi
    mov %rax, (%rsi,%rdx,8)
    inc %rdx
    jmp .Lsp_copy
.Lsp_set:
    mov %rcx, cur_count(%rip)
    # The last answer is the pieces as one list value. Copy them
    # to a fresh heap array first, so the scratch array can be
    # reused without changing the answer. alloc uses rcx as a
    # scratch register, so the piece count in rcx must be saved
    # across the call, or the copy below would run away.
    mov %rcx, %rdi
    shl $3, %rdi
    push %rcx
    call alloc
    pop %rcx
    mov %rax, %rbx                # rbx = the fresh array
    xor %rdx, %rdx
.Lsp_ans_copy:
    cmp %rcx, %rdx
    jae .Lsp_ans_built
    lea tmp_items(%rip), %rax
    mov (%rax,%rdx,8), %rax
    mov %rax, (%rbx,%rdx,8)
    inc %rdx
    jmp .Lsp_ans_copy
.Lsp_ans_built:
    mov %rbx, %rdi
    mov %rcx, %rsi
    lea hist_split(%rip), %rdx
    call value_new_list
    mov %rax, last_ans(%rip)
    add $32, %rsp
    jmp .Lsp_done
.Lsp_bad:
    # A failed command returns neither AND prints its message.
    call set_last_answer_neither
    lea msg_no_understand_split(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lsp_done
.Lsp_old:
    # Split the working list at items that contain a found word.
    # Separator items are dropped; the items between them become
    # parts, each part a list value.
    cmpq $0, d_nfound(%rip)
    je .Lsp_done
    movq $0, part_count(%rip)
    xor %rbx, %rbx                # rbx = source index
    xor %r12, %r12                # r12 = current part size
.Lsp_loop:
    cmp cur_count(%rip), %rbx
    jae .Lsp_finish
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    push %rbx
    push %r12
    call item_has_found           # rax = 1 when this item separates
    pop %r12
    pop %rbx
    test %rax, %rax
    jne .Lsp_separator
    # Not a separator: add it to the current part.
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rax
    lea tmp_items(%rip), %rdx
    mov %rax, (%rdx,%r12,8)
    inc %r12
    jmp .Lsp_next
.Lsp_separator:
    # A separator: close the current part, if any.
    test %r12, %r12
    je .Lsp_next
    call split_close_part
.Lsp_next:
    inc %rbx
    jmp .Lsp_loop
.Lsp_finish:
    # Close the last part, if any.
    test %r12, %r12
    je .Lsp_build_old
    call split_close_part
.Lsp_build_old:
    # Replace the working list with the parts.
    mov part_count(%rip), %rax
    test %rax, %rax
    je .Lsp_done
    mov %rax, %rcx                # rcx = count
    xor %rdx, %rdx                # rdx = index
.Lsp_copy_old:
    cmp %rcx, %rdx
    jae .Lsp_set_count_old
    lea part_items(%rip), %rax
    mov (%rax,%rdx,8), %rax
    lea cur_items(%rip), %rsi
    mov %rax, (%rsi,%rdx,8)
    inc %rdx
    jmp .Lsp_copy_old
.Lsp_set_count_old:
    mov %rcx, cur_count(%rip)
.Lsp_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
cmd_gather_fn:
    # Gather the first N items into one list; the rest stay after it.
    # N comes from a number among the rest words, or all the items.
    xor %r12, %r12                # r12 = N, or 0 for "all"
    xor %rbx, %rbx                # rbx = word index
.Lga_find_n:
    cmp d_nwords(%rip), %rbx
    jae .Lga_have_n
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    push %rbx
    push %r12
    call atoi_word
    pop %r12
    pop %rbx
    test %rdx, %rdx
    je .Lga_next_word
    mov %rax, %r12                # r12 = N
    jmp .Lga_have_n
.Lga_next_word:
    inc %rbx
    jmp .Lga_find_n
.Lga_have_n:
    test %r12, %r12
    jne .Lga_clamp
    mov cur_count(%rip), %r12     # no number: take them all
.Lga_clamp:
    mov cur_count(%rip), %rax
    cmp %rax, %r12
    cmova %rax, %r12              # N = min(N, count)
    # Copy the first N items to a fresh heap array.
    mov %r12, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %r13                # r13 = new items array
    xor %rcx, %rcx
.Lga_copy:
    cmp %r12, %rcx
    jae .Lga_built
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rax
    mov %rax, (%r13,%rcx,8)
    inc %rcx
    jmp .Lga_copy
.Lga_built:
    mov %r13, %rdi
    mov %r12, %rsi
    lea hist_gathered(%rip), %rdx
    call value_new_list
    mov %rax, %r14                # r14 = the gathered list value
    # Copy the remaining items aside, then put the list first.
    mov cur_count(%rip), %rax
    sub %r12, %rax                # rax = remaining = count - N
    mov %rax, %rcx                # rcx = remaining
    xor %rdx, %rdx
.Lga_rem:
    cmp %rcx, %rdx
    jae .Lga_rem_done
    lea cur_items(%rip), %rax
    mov %r12, %rsi
    add %rdx, %rsi                # rsi = N + index
    mov (%rax,%rsi,8), %rax
    lea tmp_items(%rip), %rsi
    mov %rax, (%rsi,%rdx,8)
    inc %rdx
    jmp .Lga_rem
.Lga_rem_done:
    lea cur_items(%rip), %rax
    mov %r14, (%rax)              # cur_items[0] = the gathered list
    xor %rdx, %rdx
.Lga_put:
    cmp %rcx, %rdx
    jae .Lga_put_done
    lea tmp_items(%rip), %rax
    mov (%rax,%rdx,8), %rax
    lea cur_items(%rip), %rsi
    lea 1(%rdx), %rdi             # rdi = index + 1
    mov %rax, (%rsi,%rdi,8)
    inc %rdx
    jmp .Lga_put
.Lga_put_done:
    mov %rcx, %rax
    inc %rax                      # new count = remaining + 1
    mov %rax, cur_count(%rip)
    ret
cmd_flatten_fn:
    # Flatten: each list item becomes its children; words stay.
    xor %rbx, %rbx                # rbx = source index
    xor %r12, %r12                # r12 = destination count
.Lfl_loop:
    cmp cur_count(%rip), %rbx
    jae .Lfl_build
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    mov V_ITEMS(%rdi), %rax
    test %rax, %rax
    je .Lfl_keep_word
    mov %rax, %r13                # r13 = items array
    mov V_COUNT(%rdi), %r14       # r14 = count
    xor %rcx, %rcx                # rcx = child index
.Lfl_inner:
    cmp %r14, %rcx
    jae .Lfl_next_src
    mov (%r13,%rcx,8), %rax
    lea tmp_items(%rip), %rdx
    mov %rax, (%rdx,%r12,8)
    inc %r12
    inc %rcx
    jmp .Lfl_inner
.Lfl_keep_word:
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rax
    lea tmp_items(%rip), %rdx
    mov %rax, (%rdx,%r12,8)
    inc %r12
.Lfl_next_src:
    inc %rbx
    jmp .Lfl_loop
.Lfl_build:
    mov %r12, %rcx                # rcx = count
    xor %rdx, %rdx                # rdx = index
.Lfl_copy:
    cmp %rcx, %rdx
    jae .Lfl_set_count
    lea tmp_items(%rip), %rax
    mov (%rax,%rdx,8), %rax
    lea cur_items(%rip), %rsi
    mov %rax, (%rsi,%rdx,8)
    inc %rdx
    jmp .Lfl_copy
.Lfl_set_count:
    mov %rcx, cur_count(%rip)
    ret
cmd_make_fn:
    # Make upper or lower: change every item's text case.
    # Look for "upper" or "lower" among the rest words.
    lea .Lstr_upper_word(%rip), %rdi
    mov $5, %rsi
    lea d_words_ptr(%rip), %rdx
    lea d_words_len(%rip), %rcx
    mov d_nwords(%rip), %r8
    call word_in_array
    test %rax, %rax
    jne .Lmk_upper
    lea .Lstr_lower_word(%rip), %rdi
    mov $5, %rsi
    lea d_words_ptr(%rip), %rdx
    lea d_words_len(%rip), %rcx
    mov d_nwords(%rip), %r8
    call word_in_array
    test %rax, %rax
    jne .Lmk_lower
    ret
.Lmk_upper:
    xor %rbx, %rbx                # rbx = index
.Lmk_u_loop:
    cmp cur_count(%rip), %rbx
    jae .Lmk_done
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    mov %rax, %r12                # r12 = length
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    push %rbx
    push %r12
    call str_upper
    pop %r12
    pop %rbx
    lea scratch1(%rip), %rdi
    mov %r12, %rsi
    lea hist_made(%rip), %rdx
    push %rbx
    call value_new_word
    mov %rax, %rcx                # rcx = the new value (save before lea)
    pop %rbx
    lea cur_items(%rip), %rax
    mov %rcx, (%rax,%rbx,8)
    inc %rbx
    jmp .Lmk_u_loop
.Lmk_lower:
    xor %rbx, %rbx                # rbx = index
.Lmk_l_loop:
    cmp cur_count(%rip), %rbx
    jae .Lmk_done
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    mov %rax, %r12                # r12 = length
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    push %rbx
    push %r12
    call str_lower
    pop %r12
    pop %rbx
    lea scratch1(%rip), %rdi
    mov %r12, %rsi
    lea hist_made(%rip), %rdx
    push %rbx
    call value_new_word
    mov %rax, %rcx                # rcx = the new value (save before lea)
    pop %rbx
    lea cur_items(%rip), %rax
    mov %rcx, (%rax,%rbx,8)
    inc %rbx
    jmp .Lmk_l_loop
.Lmk_done:
    ret
cmd_change_fn:
    # Change the items that contain a found word: the reference
    # does nothing. So do we.
    ret
cmd_replace_fn:
    # Replace the first rest word with the second, everywhere.
    cmpq $2, d_nwords(%rip)
    jb .Lrp_done
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rax
    mov %rax, rep_old_ptr(%rip)
    lea d_words_len(%rip), %rax
    mov (%rax), %rax
    mov %rax, rep_old_len(%rip)
    lea d_words_ptr(%rip), %rax
    mov 8(%rax), %rax
    mov %rax, rep_new_ptr(%rip)
    lea d_words_len(%rip), %rax
    mov 8(%rax), %rax
    mov %rax, rep_new_len(%rip)
    xor %rbx, %rbx                # rbx = index
.Lrp_loop:
    cmp cur_count(%rip), %rbx
    jae .Lrp_done
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    push %rbx
    call replace_value
    mov %rax, %rcx                # rcx = the new value (save before lea)
    pop %rbx
    lea cur_items(%rip), %rax
    mov %rcx, (%rax,%rbx,8)
    inc %rbx
    jmp .Lrp_loop
.Lrp_done:
    ret

    .section .rodata
.Lstr_upper_word:
    .ascii "upper"
.Lstr_lower_word:
    .ascii "lower"
    .section .text

# ------------------------------------------------------------------
# JSON reading (for Open and Load).
# The parser reads a JSON text and turns it into values, the way
# the Python interpreter does: a JSON array becomes a list value,
# each string becomes one word value (spaces and all), a JSON
# object becomes a list of "key value" words with history 'record'.
# ------------------------------------------------------------------

# json_text/len: the JSON text being read. json_pos: where we are.
    .section .bss
    .align 8
json_text:
    .skip 8
json_len:
    .skip 8
json_pos:
    .skip 8
# json_parse_depth: how deep the JSON reader is nested right now.
# Past the limit the parse fails cleanly instead of running out
# of heap (each nested array takes an 8 KB items array).
json_parse_depth:
    .skip 8
# json_str_buf: where a string is built while its escapes are read.
# It holds a whole JSON string, so it is as big as the biggest file
# Open reads (1 MB): a string longer than the old 64 KB buffer
# overwrote whatever followed it in memory.
json_str_buf:
    .skip 1048576
# open_json_buf: where Open reads a file's bytes. It is one static
# buffer, reused on every Open, not a fresh heap block each time:
# a fresh 1 MB block per Open leaked the heap (at most ~512 Opens
# per run), which stopped the compiler compiling itself. Reusing
# it is safe: every value the parse makes is a heap copy
# (value_new_word copies its text, json strings are built in
# json_str_buf first), so no value points into this buffer.
open_json_buf:
    .skip 1048576
    .section .text

# json_skip_ws: skip spaces, tabs, newlines and carriage returns.
json_skip_ws:
    mov json_pos(%rip), %rax
.Ljsw_loop:
    cmp json_len(%rip), %rax
    jae .Ljsw_done
    mov json_text(%rip), %rdx
    movzbq (%rdx,%rax,1), %rcx
    cmp $' ', %rcx
    je .Ljsw_next
    cmp $9, %rcx
    je .Ljsw_next
    cmp $10, %rcx
    je .Ljsw_next
    cmp $13, %rcx
    je .Ljsw_next
    jmp .Ljsw_done
.Ljsw_next:
    inc %rax
    jmp .Ljsw_loop
.Ljsw_done:
    mov %rax, json_pos(%rip)
    ret

# json_parse_value: read one JSON value (string, number, array,
# object, true, false, null). Out: rax = the new value, or 0 when
# the text does not hold a value here. The nesting depth is capped:
# each nested array takes an 8 KB items array, so very deep input
# ran the heap out and crashed instead of failing cleanly.
json_parse_value:
    push %rbx
    push %r12
    incq json_parse_depth(%rip)
    cmpq $256, json_parse_depth(%rip)
    ja .Ljpv_too_deep
    call json_skip_ws
    mov json_pos(%rip), %rax
    cmp json_len(%rip), %rax
    jae .Ljpv_none
    mov json_text(%rip), %rdx
    movzbq (%rdx,%rax,1), %rbx
    cmp $'"', %rbx
    je .Ljpv_string
    cmp $'[', %rbx
    je .Ljpv_array
    cmp $'{', %rbx
    je .Ljpv_object
    cmp $'t', %rbx
    je .Ljpv_literal
    cmp $'f', %rbx
    je .Ljpv_literal
    cmp $'n', %rbx
    je .Ljpv_literal
    # A number starts with a digit or a minus sign.
    cmp $'-', %rbx
    je .Ljpv_number
    cmp $'0', %rbx
    jb .Ljpv_none
    cmp $'9', %rbx
    ja .Ljpv_none
    jmp .Ljpv_number
.Ljpv_string:
    call json_parse_string
    jmp .Ljpv_done
.Ljpv_array:
    call json_parse_array
    jmp .Ljpv_done
.Ljpv_object:
    call json_parse_object
    jmp .Ljpv_done
.Ljpv_literal:
    call json_parse_literal
    jmp .Ljpv_done
.Ljpv_number:
    call json_parse_number
    jmp .Ljpv_done
.Ljpv_none:
    xor %rax, %rax
    decq json_parse_depth(%rip)
    pop %r12
    pop %rbx
    ret
.Ljpv_too_deep:
    decq json_parse_depth(%rip)
    xor %rax, %rax
    pop %r12
    pop %rbx
    ret
.Ljpv_done:
    decq json_parse_depth(%rip)
    pop %r12
    pop %rbx
    ret

# json_parse_string: read a quoted string, handling escapes.
# The text at json_pos must start with '"'. Out: rax = a word
# value holding the unescaped string, history 'stored'.
json_parse_string:
    push %rbx
    push %r12
    push %r13
    push %r14
    # Skip the opening quote.
    mov json_pos(%rip), %rax
    inc %rax
    mov %rax, json_pos(%rip)
    lea json_str_buf(%rip), %r12
    xor %r13, %r13                # r13 = length built so far
    mov json_text(%rip), %r14
.Ljps_loop:
    mov json_pos(%rip), %rax
    cmp json_len(%rip), %rax
    jae .Ljps_end
    movzbq (%r14,%rax,1), %rbx
    cmp $'"', %rbx
    je .Ljps_end
    cmp $'\\', %rbx
    je .Ljps_escape
    # An ordinary character: copy it.
    mov %bl, (%r12,%r13,1)
    inc %r13
    inc %rax
    mov %rax, json_pos(%rip)
    jmp .Ljps_loop
.Ljps_escape:
    # A backslash: read the next character.
    inc %rax
    cmp json_len(%rip), %rax
    jae .Ljps_end
    movzbq (%r14,%rax,1), %rbx
    cmp $'"', %rbx
    je .Ljps_q
    cmp $'\\', %rbx
    je .Ljps_q
    cmp $'/', %rbx
    je .Ljps_q
    cmp $'b', %rbx
    je .Ljps_b
    cmp $'f', %rbx
    je .Ljps_f
    cmp $'n', %rbx
    je .Ljps_n
    cmp $'r', %rbx
    je .Ljps_r
    cmp $'t', %rbx
    je .Ljps_t
    cmp $'u', %rbx
    je .Ljps_u
    # An unknown escape: keep the character as it is.
.Ljps_q:
    mov %bl, (%r12,%r13,1)
    inc %r13
    inc %rax
    mov %rax, json_pos(%rip)
    jmp .Ljps_loop
.Ljps_b:
    movb $8, (%r12,%r13,1)
    inc %r13
    inc %rax
    mov %rax, json_pos(%rip)
    jmp .Ljps_loop
.Ljps_f:
    movb $12, (%r12,%r13,1)
    inc %r13
    inc %rax
    mov %rax, json_pos(%rip)
    jmp .Ljps_loop
.Ljps_n:
    movb $10, (%r12,%r13,1)
    inc %r13
    inc %rax
    mov %rax, json_pos(%rip)
    jmp .Ljps_loop
.Ljps_r:
    movb $13, (%r12,%r13,1)
    inc %r13
    inc %rax
    mov %rax, json_pos(%rip)
    jmp .Ljps_loop
.Ljps_t:
    movb $9, (%r12,%r13,1)
    inc %r13
    inc %rax
    mov %rax, json_pos(%rip)
    jmp .Ljps_loop
.Ljps_u:
    # \uXXXX: read four hex digits and write the character as
    # UTF-8 (plain ASCII when it fits in one byte).
    inc %rax
    mov %rax, %rcx
    xor %rbx, %rbx
    mov $4, %rdx
.Ljps_hex:
    test %rdx, %rdx
    je .Ljps_hex_done
    mov json_len(%rip), %rax
    cmp %rax, %rcx
    jae .Ljps_hex_done
    movzbq (%r14,%rcx,1), %rax
    # (Turn the hex digit into a value 0-15.)
    cmp $'0', %rax
    jb .Ljps_hex_done
    cmp $'9', %rax
    jbe .Ljps_hex_digit
    cmp $'a', %rax
    jb .Ljps_hex_done
    cmp $'f', %rax
    jbe .Ljps_hex_lower
    cmp $'A', %rax
    jb .Ljps_hex_done
    cmp $'F', %rax
    ja .Ljps_hex_done
    sub $'A', %rax
    add $10, %rax
    jmp .Ljps_hex_add
.Ljps_hex_lower:
    sub $'a', %rax
    add $10, %rax
    jmp .Ljps_hex_add
.Ljps_hex_digit:
    sub $'0', %rax
.Ljps_hex_add:
    shl $4, %rbx
    add %rax, %rbx
    inc %rcx
    dec %rdx
    jmp .Ljps_hex
.Ljps_hex_done:
    # (rbx = the code point. Write it as UTF-8.)
    cmp $128, %rbx
    jae .Ljps_utf8
    mov %bl, (%r12,%r13,1)
    inc %r13
    jmp .Ljps_u_done
.Ljps_utf8:
    cmp $2048, %rbx
    jae .Ljps_utf8_3
    # Two bytes.
    mov %rbx, %rax
    shr $6, %rax
    or $192, %rax
    mov %al, (%r12,%r13,1)
    inc %r13
    mov %rbx, %rax
    and $63, %rax
    or $128, %rax
    mov %al, (%r12,%r13,1)
    inc %r13
    jmp .Ljps_u_done
.Ljps_utf8_3:
    mov %rbx, %rax
    shr $12, %rax
    or $224, %rax
    mov %al, (%r12,%r13,1)
    inc %r13
    mov %rbx, %rax
    shr $6, %rax
    and $63, %rax
    or $128, %rax
    mov %al, (%r12,%r13,1)
    inc %r13
    mov %rbx, %rax
    and $63, %rax
    or $128, %rax
    mov %al, (%r12,%r13,1)
    inc %r13
.Ljps_u_done:
    mov %rcx, json_pos(%rip)
    jmp .Ljps_loop
.Ljps_end:
    # Skip the closing quote when there is one.
    mov json_pos(%rip), %rax
    cmp json_len(%rip), %rax
    jae .Ljps_make
    mov json_text(%rip), %rdx
    cmpb $'"', (%rdx,%rax,1)
    jne .Ljps_make
    inc %rax
    mov %rax, json_pos(%rip)
.Ljps_make:
    lea json_str_buf(%rip), %rdi
    mov %r13, %rsi
    lea hist_stored(%rip), %rdx
    call value_new_word
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# json_parse_number: read a JSON number. Out: rax = a word value
# holding the number's text, history 'number' (so it stores back
# as a bare JSON number, like any other number).
json_parse_number:
    push %rbx
    push %r12
    push %r13
    mov json_pos(%rip), %r12
    mov %r12, %rbx
    mov json_text(%rip), %r13
.Ljpn_loop:
    cmp json_len(%rip), %rbx
    jae .Ljpn_done
    movzbq (%r13,%rbx,1), %rax
    cmp $'-', %rax
    je .Ljpn_next
    cmp $'+', %rax
    je .Ljpn_next
    cmp $'.', %rax
    je .Ljpn_next
    cmp $'e', %rax
    je .Ljpn_next
    cmp $'E', %rax
    je .Ljpn_next
    cmp $'0', %rax
    jb .Ljpn_done
    cmp $'9', %rax
    ja .Ljpn_done
.Ljpn_next:
    inc %rbx
    jmp .Ljpn_loop
.Ljpn_done:
    mov %rbx, json_pos(%rip)
    lea (%r13,%r12,1), %rdi      # the number's text: json_text + start
    mov %rbx, %rsi
    sub %r12, %rsi
    lea hist_number(%rip), %rdx
    call value_new_word
    pop %r13
    pop %r12
    pop %rbx
    ret

# json_parse_literal: read true, false or null. Out: rax = a word
# value holding the word, history 'stored'.
json_parse_literal:
    push %rbx
    push %r12
    mov json_pos(%rip), %r12
    mov json_text(%rip), %rbx
    movzbq (%rbx,%r12,1), %rax
    cmp $'t', %rax
    je .Ljpl_true
    cmp $'f', %rax
    je .Ljpl_false
    # null
    add $4, %r12
    mov %r12, json_pos(%rip)
    lea str_null(%rip), %rdi
    mov $4, %rsi
    lea hist_stored(%rip), %rdx
    call value_new_word
    jmp .Ljpl_done
.Ljpl_true:
    add $4, %r12
    mov %r12, json_pos(%rip)
    lea str_true(%rip), %rdi
    mov $4, %rsi
    lea hist_stored(%rip), %rdx
    call value_new_word
    jmp .Ljpl_done
.Ljpl_false:
    add $5, %r12
    mov %r12, json_pos(%rip)
    lea str_false(%rip), %rdi
    mov $5, %rsi
    lea hist_stored(%rip), %rdx
    call value_new_word
.Ljpl_done:
    pop %r12
    pop %rbx
    ret

# json_parse_array: read a JSON array. Out: rax = a list value
# holding the items, history 'stored'.
json_parse_array:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Skip the '['.
    mov json_pos(%rip), %rax
    inc %rax
    mov %rax, json_pos(%rip)
    # An items array on the heap (room for 1024 values).
    mov $8192, %rdi
    call alloc
    mov %rax, %r12                # r12 = items array
    xor %r13, %r13                # r13 = count
    call json_skip_ws
    mov json_pos(%rip), %rax
    cmp json_len(%rip), %rax
    jae .Ljpa_done
    mov json_text(%rip), %rdx
    cmpb $']', (%rdx,%rax,1)
    je .Ljpa_close
.Ljpa_loop:
    call json_parse_value
    test %rax, %rax
    je .Ljpa_done
    # The items array holds 1024 values. Past that the value is
    # still read (so the array stays well-formed) but not kept:
    # writing past the array corrupted the heap.
    cmp $1024, %r13
    jae .Ljpa_full
    mov %rax, (%r12,%r13,8)
    inc %r13
.Ljpa_full:
    call json_skip_ws
    mov json_pos(%rip), %rax
    cmp json_len(%rip), %rax
    jae .Ljpa_done
    mov json_text(%rip), %rdx
    cmpb $',', (%rdx,%rax,1)
    je .Ljpa_comma
    cmpb $']', (%rdx,%rax,1)
    je .Ljpa_close
    jmp .Ljpa_done
.Ljpa_comma:
    inc %rax
    mov %rax, json_pos(%rip)
    jmp .Ljpa_loop
.Ljpa_close:
    mov json_pos(%rip), %rax
    inc %rax
    mov %rax, json_pos(%rip)
.Ljpa_done:
    mov %r12, %rdi
    mov %r13, %rsi
    lea hist_stored(%rip), %rdx
    call value_new_list
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# json_parse_object: read a JSON object. Out: rax = a list value
# of "key value" words, history 'record' (the way the Python
# interpreter turns a dict into a value).
json_parse_object:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Skip the '{'.
    mov json_pos(%rip), %rax
    inc %rax
    mov %rax, json_pos(%rip)
    # An items array on the heap (room for 1024 values).
    mov $8192, %rdi
    call alloc
    mov %rax, %r12                # r12 = items array
    xor %r13, %r13                # r13 = count
    call json_skip_ws
    mov json_pos(%rip), %rax
    cmp json_len(%rip), %rax
    jae .Ljpo_done
    mov json_text(%rip), %rdx
    cmpb $'}', (%rdx,%rax,1)
    je .Ljpo_close
.Ljpo_loop:
    # The key is a string. Whitespace may follow a comma, so skip
    # it first: the string reader expects the quote right here.
    call json_skip_ws
    call json_parse_string
    test %rax, %rax
    je .Ljpo_done
    mov %rax, %r14                # r14 = key value
    call json_skip_ws
    mov json_pos(%rip), %rax
    cmp json_len(%rip), %rax
    jae .Ljpo_done
    mov json_text(%rip), %rdx
    cmpb $':', (%rdx,%rax,1)
    jne .Ljpo_done
    inc %rax
    mov %rax, json_pos(%rip)
    # The value.
    call json_parse_value
    test %rax, %rax
    je .Ljpo_done
    mov %rax, %r15                # r15 = value
    # The items array holds 1024 values. Past that the entry is
    # still read (so the object stays well-formed) but not kept:
    # writing past the array corrupted the heap.
    cmp $1024, %r13
    jae .Ljpo_next
    # Build "key value" as one word: key text, a space, value text.
    mov %r14, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %r12
    push %r13
    push %r14
    push %r15
    call value_text
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    # (rax = key length, scratch1 = key text.)
    mov %rax, %rbx                # rbx = key length
    # The key is copied into scratch2, so it is capped well inside
    # that buffer: the space and the value text still have to fit
    # after it.
    cmp $4096, %rbx
    jbe .Ljpo_key_ok
    mov $4096, %rbx
.Ljpo_key_ok:
    lea scratch2(%rip), %rdi      # destination: scratch2
    lea scratch1(%rip), %rsi      # source: scratch1
    mov %rbx, %rdx                # length: the key length
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    call memcpy
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    lea scratch2(%rip), %rax
    movb $' ', (%rax,%rbx,1)
    lea 1(%rbx), %rcx
    mov %r15, %rdi
    lea scratch2(%rip), %rax
    lea (%rax,%rcx,1), %rsi
    mov $SCRATCH_SIZE, %rdx
    sub %rcx, %rdx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rcx
    call value_text
    pop %rcx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    # (rax = value length; the word is scratch2, length rcx+rax.)
    add %rax, %rcx
    lea scratch2(%rip), %rdi
    mov %rcx, %rsi
    lea hist_stored(%rip), %rdx
    push %r12
    push %r13
    call value_new_word
    pop %r13
    pop %r12
    mov %rax, (%r12,%r13,8)
    inc %r13
.Ljpo_next:
    call json_skip_ws
    mov json_pos(%rip), %rax
    cmp json_len(%rip), %rax
    jae .Ljpo_done
    mov json_text(%rip), %rdx
    cmpb $',', (%rdx,%rax,1)
    je .Ljpo_comma
    cmpb $'}', (%rdx,%rax,1)
    je .Ljpo_close
    jmp .Ljpo_done
.Ljpo_comma:
    inc %rax
    mov %rax, json_pos(%rip)
    jmp .Ljpo_loop
.Ljpo_close:
    mov json_pos(%rip), %rax
    inc %rax
    mov %rax, json_pos(%rip)
.Ljpo_done:
    mov %r12, %rdi
    mov %r13, %rsi
    lea hist_record(%rip), %rdx
    call value_new_list
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .rodata
str_null:
    .asciz "null"
    .section .text

# json_write_value: write one value as JSON to the open file.
# In: rdi = the value, rsi = the file handle, rdx = indent level.
# A list is written as a JSON array, a word as a quoted string.
json_write_value:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov V_ITEMS(%r12), %rax
    test %rax, %rax
    je .Ljwv_word
    # A list: write "[\n", the items, then the closing bracket.
    mov %r13, %rdi
    lea str_bracket_open(%rip), %rsi
    mov $2, %rdx
    call write_str
    mov V_COUNT(%r12), %r15
    xor %rbx, %rbx
.Ljwv_loop:
    cmp %r15, %rbx
    jae .Ljwv_close
    # Indent: two spaces per level, one level deeper than this one.
    mov %r13, %rdi
    mov %r14, %rcx
    inc %rcx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call json_write_indent
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov V_ITEMS(%r12), %rax
    mov (%rax,%rbx,8), %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    inc %rdx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call json_write_value
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    # A comma after every item but the last, then a newline.
    mov %r13, %rdi
    lea 1(%rbx), %rax
    cmp %r15, %rax
    jae .Ljwv_nl
    lea str_comma(%rip), %rsi
    mov $1, %rdx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call write_str
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
.Ljwv_nl:
    mov %r13, %rdi
    lea str_newline(%rip), %rsi
    mov $1, %rdx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call write_str
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    inc %rbx
    jmp .Ljwv_loop
.Ljwv_close:
    test %r15, %r15
    je .Ljwv_close_empty
    mov %r13, %rdi
    mov %r14, %rcx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call json_write_indent
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
.Ljwv_close_empty:
    mov %r13, %rdi
    lea str_bracket_close(%rip), %rsi
    mov $1, %rdx
    call write_str
    jmp .Ljwv_done
.Ljwv_word:
    # A word: write its text as a quoted JSON string, unless it
    # is a number (history "number"), which is written bare.
    mov V_HIST(%r12), %rax
    lea hist_number(%rip), %rcx
    cmp %rcx, %rax
    je .Ljwv_number
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text
    # (rax = text length, scratch1 = text.)
    mov %rax, %r15
    mov %r13, %rdi
    lea str_quote(%rip), %rsi
    mov $1, %rdx
    push %r12
    push %r13
    push %r14
    push %r15
    call write_str
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    # Write the text, escaping quotes, backslashes and controls.
    xor %rbx, %rbx
.Ljwv_char:
    cmp %r15, %rbx
    jae .Ljwv_quote
    lea scratch1(%rip), %rax
    movzbq (%rax,%rbx,1), %rcx
    cmp $'"', %rcx
    je .Ljwv_esc_quote
    cmp $'\\', %rcx
    je .Ljwv_esc_back
    cmp $10, %rcx
    je .Ljwv_esc_n
    cmp $13, %rcx
    je .Ljwv_esc_r
    cmp $9, %rcx
    je .Ljwv_esc_t
    cmp $8, %rcx
    je .Ljwv_esc_b
    cmp $12, %rcx
    je .Ljwv_esc_f
    cmp $32, %rcx
    jb .Ljwv_esc_u
    # An ordinary character: write it.
    mov %r13, %rdi
    lea scratch1(%rip), %rsi
    add %rbx, %rsi
    mov $1, %rdx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call write_str
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    inc %rbx
    jmp .Ljwv_char
.Ljwv_esc_quote:
    mov %r13, %rdi
    lea str_esc_quote(%rip), %rsi
    mov $2, %rdx
    jmp .Ljwv_esc_write
.Ljwv_esc_back:
    mov %r13, %rdi
    lea str_esc_back(%rip), %rsi
    mov $2, %rdx
    jmp .Ljwv_esc_write
.Ljwv_esc_n:
    mov %r13, %rdi
    lea str_esc_n(%rip), %rsi
    mov $2, %rdx
    jmp .Ljwv_esc_write
.Ljwv_esc_r:
    mov %r13, %rdi
    lea str_esc_r(%rip), %rsi
    mov $2, %rdx
    jmp .Ljwv_esc_write
.Ljwv_esc_t:
    mov %r13, %rdi
    lea str_esc_t(%rip), %rsi
    mov $2, %rdx
    jmp .Ljwv_esc_write
.Ljwv_esc_b:
    mov %r13, %rdi
    lea str_esc_b(%rip), %rsi
    mov $2, %rdx
    jmp .Ljwv_esc_write
.Ljwv_esc_f:
    mov %r13, %rdi
    lea str_esc_f(%rip), %rsi
    mov $2, %rdx
    jmp .Ljwv_esc_write
.Ljwv_esc_u:
    # A control character: write \u00XX.
    mov %rcx, %rax
    shr $4, %rax
    and $15, %rax
    lea hex_digits(%rip), %rdx
    movzbq (%rdx,%rax,1), %rax
    mov %al, json_hex1(%rip)
    mov %rcx, %rax
    and $15, %rax
    lea hex_digits(%rip), %rdx
    movzbq (%rdx,%rax,1), %rax
    mov %al, json_hex2(%rip)
    mov %r13, %rdi
    lea str_esc_u(%rip), %rsi
    mov $4, %rdx
    push %rbx
    push %rcx
    push %r12
    push %r13
    push %r14
    push %r15
    call write_str
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rcx
    pop %rbx
    mov %r13, %rdi
    lea json_hex1(%rip), %rsi
    mov $2, %rdx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call write_str
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    inc %rbx
    jmp .Ljwv_char
.Ljwv_esc_write:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call write_str
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    inc %rbx
    jmp .Ljwv_char
.Ljwv_quote:
    mov %r13, %rdi
    lea str_quote(%rip), %rsi
    mov $1, %rdx
    call write_str
    jmp .Ljwv_done
.Ljwv_number:
    # A number: write its digits bare, no quotes.
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text
    mov %rax, %rdx
    mov %r13, %rdi
    lea scratch1(%rip), %rsi
    call write_str
.Ljwv_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# json_write_indent: write two spaces per indent level to a file.
# In: rdi = file handle, rcx = level.
json_write_indent:
    push %rbx
    push %r12
    mov %rdi, %r12
    mov %rcx, %rbx
    shl $1, %rbx
.Ljwi_loop:
    test %rbx, %rbx
    je .Ljwi_done
    mov %r12, %rdi
    lea str_space(%rip), %rsi
    mov $1, %rdx
    push %rbx
    push %r12
    call write_str
    pop %r12
    pop %rbx
    dec %rbx
    jmp .Ljwi_loop
.Ljwi_done:
    pop %r12
    pop %rbx
    ret

# write_str: write bytes to a file handle.
# In: rdi = file handle, rsi = pointer, rdx = length.
write_str:
    mov $SYS_WRITE, %rax
    syscall
    ret

    .section .bss
    .align 8
json_hex1:
    .skip 1
json_hex2:
    .skip 1
    .section .rodata
str_bracket_open:
    .asciz "[\n"
str_bracket_close:
    .asciz "]"
str_comma:
    .asciz ","
str_newline:
    .asciz "\n"
str_quote:
    .asciz "\""
str_space:
    .asciz " "
str_esc_quote:
    .asciz "\\\""
str_esc_back:
    .asciz "\\\\"
str_esc_n:
    .asciz "\\n"
str_esc_r:
    .asciz "\\r"
str_esc_t:
    .asciz "\\t"
str_esc_b:
    .asciz "\\b"
str_esc_f:
    .asciz "\\f"
str_esc_u:
    .asciz "\\u00"
hex_digits:
    .asciz "0123456789abcdef"
    .section .text

# cmd_open_fn: Open a JSON file. It becomes the working list.
# The file is read from the program's directory. When it does not
# exist, the list becomes empty.
cmd_open_fn:
    cmpq $0, d_nwords(%rip)
    je .Lopen_done
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    call open_json_file
.Lopen_done:
    ret

# cmd_load_fn: Load a list from a file (the same as Open).
cmd_load_fn:
    cmpq $0, d_nwords(%rip)
    je .Lload_done
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    call open_json_file
.Lload_done:
    ret

# open_json_file: read a JSON file and make it the working list.
# In: rdi = file name pointer, rsi = file name length.
open_json_file:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    # Build path_buf = prog_dir + "/" + name.
    lea path_buf(%rip), %rdi
    lea prog_dir(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    call memcpy
    lea path_buf(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $'/', (%rax,%rcx,1)
    inc %rcx
    lea (%rax,%rcx,1), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    # memcpy uses rcx as its counter, so the offset in rcx must be
    # saved across the copy.
    push %rcx
    call memcpy
    pop %rcx
    lea path_buf(%rip), %rax
    add %rcx, %rax
    add %r13, %rax
    movb $0, (%rax)
    # Open the file.
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lojf_empty                # no such file: empty list
    mov %rax, %r14                # r14 = file handle
    # Read it into the shared static buffer (reused on every
    # Open; see open_json_buf). A fresh heap block per Open
    # leaked the heap and stopped the compiler compiling itself.
    lea open_json_buf(%rip), %r15  # r15 = buffer
    mov %r14, %rdi
    mov %r15, %rsi
    mov $1048576, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Lojf_close_empty
    mov %rax, %rbx                # rbx = bytes read
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # Parse the JSON. The file is JSON only when it parses as one
    # value that uses the whole file and whose top level is a list
    # or an object. Anything else is plain text: a program file
    # starts with a list literal line and has more lines after it,
    # and a text file may start with a word like "true", so a
    # single parsed value is not enough to call it JSON.
    mov %r15, json_text(%rip)
    mov %rbx, json_len(%rip)
    movq $0, json_pos(%rip)
    call json_parse_value
    test %rax, %rax
    je .Lojf_text                 # no JSON value at all: plain text
    mov %rax, %r12                # r12 = the parsed value
    call json_skip_ws
    mov json_pos(%rip), %rax
    cmp json_len(%rip), %rax
    jne .Lojf_text                # trailing text after the value
    mov V_ITEMS(%r12), %rdx
    test %rdx, %rdx
    je .Lojf_text                 # a single string or number: text
    # The top level is a list (or an object, read as "key value"
    # words): its items become the list.
    # memcpy(dest, src, len): dest is cur_items, src is the
    # parsed list's items, len is count * 8.
    mov V_COUNT(%r12), %rcx
    lea cur_items(%rip), %rdi
    mov %rdx, %rsi
    mov %rcx, %rdx
    shl $3, %rdx
    push %rcx
    call memcpy
    pop %rcx
    mov %rcx, cur_count(%rip)
    jmp .Lojf_done
.Lojf_text:
    # Not JSON: the file is plain text. Each line becomes one
    # text item in the working list (history 'line').
    mov %r15, %rdi
    mov %rbx, %rsi
    call open_text_lines
    jmp .Lojf_done
.Lojf_close_empty:
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lojf_empty:
    movq $0, cur_count(%rip)
.Lojf_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# open_text_lines: turn a plain-text buffer into the working list.
# In: rdi = buffer pointer, rsi = byte length.
# Each line becomes one word value (history 'line'). A file that
# ends with a newline does not gain an extra empty line: the loop
# stops when the position reaches the end, so the piece after the
# last newline is never read as a line. An empty line in the middle
# is kept as an empty word: it is a line, and Run runs it as
# nothing. A carriage return at the end of a line is dropped, for
# files with Windows line endings. An empty file gives no items.
# A line longer than the scratch buffer is cut short when its text
# is read, the same way every other use of an item's text is.
# More lines than the working list can hold are skipped.
open_text_lines:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = buffer
    mov %rsi, %r13                # r13 = length
    xor %r14, %r14                # r14 = position in the buffer
    xor %r15, %r15                # r15 = how many lines so far
.Lotl_loop:
    cmp %r13, %r14
    jae .Lotl_done
    # Find the end of this line: the next newline, or the end.
    mov %r14, %rax
.Lotl_find_nl:
    cmp %r13, %rax
    jae .Lotl_line_end
    cmpb $10, (%r12,%rax,1)
    je .Lotl_line_end
    inc %rax
    jmp .Lotl_find_nl
.Lotl_line_end:
    # The line is [r14, rax). Its length is rax - r14.
    mov %rax, %rbx                # rbx = line end
    sub %r14, %rbx                # rbx = line length
    # The next line starts after this one, and after its newline
    # when there is one. Save it across the value call below.
    mov %rax, %rcx                # rcx = line end
    cmp %r13, %rax
    jae .Lotl_no_nl
    inc %rcx                      # skip the newline
.Lotl_no_nl:
    push %rcx
    # Drop a carriage return at the end of the line.
    test %rbx, %rbx
    je .Lotl_make
    lea (%r12,%r14,1), %rax
    movzbq -1(%rax,%rbx,1), %rax  # the last character of the line
    cmp $13, %rax
    jne .Lotl_make
    dec %rbx
.Lotl_make:
    # Make the word value, unless the list is already full.
    cmp $MAX_LIST, %r15
    jae .Lotl_next
    lea (%r12,%r14,1), %rdi
    mov %rbx, %rsi
    lea hist_line(%rip), %rdx
    push %r14
    push %r15
    call value_new_word
    pop %r15
    pop %r14
    lea cur_items(%rip), %rcx
    mov %rax, (%rcx,%r15,8)
    inc %r15
.Lotl_next:
    pop %rcx
    mov %rcx, %r14
    jmp .Lotl_loop
.Lotl_done:
    mov %r15, cur_count(%rip)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cmd_store_fn: Save the working list to a JSON file.
# `Store bytes [file]` writes the list's numbers as raw bytes
# instead, with the file executable, so a compiled program runs.
cmd_store_fn:
    cmpq $0, d_nwords(%rip)
    je .Lstore_done
    # Is the first word 'bytes' (either case)? Then the binary form.
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    lea str_bytes(%rip), %rdx
    mov $5, %rcx
    call memeq_ci
    test %rax, %rax
    jne .Lstore_bytes
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    call store_json_file
.Lstore_done:
    ret
.Lstore_bytes:
    call store_bytes_file
    jmp .Lstore_done

# store_bytes_file: write the working list's numbers as raw bytes.
# The file name is the second rest word. Every item must be a
# number 0-255; any other item is a failure (neither AND the
# message) and nothing is written. The file is executable (0755),
# even when it already existed. `Store bytes append [file]` adds
# the bytes to the end of the file instead of replacing it; then
# the name is the third rest word.
store_bytes_file:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    cmpq $2, d_nwords(%rip)
    jb .Lsb_no_file
    # Is the second word 'append'? Then the name is the third word
    # and the file is opened for appending, not replacing.
    xor %r15, %r15                # r15 = 0: replace; 1: append
    lea d_words_ptr(%rip), %rax
    mov 8(%rax), %rdi
    lea d_words_len(%rip), %rax
    mov 8(%rax), %rsi
    lea str_append(%rip), %rdx
    mov $6, %rcx
    call memeq_ci
    test %rax, %rax
    je .Lsb_name_plain
    mov $1, %r15
    cmpq $3, d_nwords(%rip)
    jb .Lsb_no_file
    jmp .Lsb_name_have
.Lsb_name_plain:
    # Plain form: the name is the second word (index 1).
.Lsb_name_have:
    # Validate every item first, building the bytes in scratch2,
    # so a bad item writes nothing. (value_to_int uses scratch1
    # for the item's text, so the bytes go in scratch2.)
    mov cur_count(%rip), %rbx     # rbx = item count
    cmp $SCRATCH_SIZE, %rbx
    ja .Lsb_big
    xor %rcx, %rcx                # rcx = index
.Lsb_check:
    cmp %rbx, %rcx
    jae .Lsb_write
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    push %rbx
    push %rcx
    call value_to_int             # rax = number, rdx = 1 or 0
    pop %rcx
    pop %rbx
    test %rdx, %rdx
    je .Lsb_bad
    cmp $0, %rax
    jl .Lsb_bad
    cmp $255, %rax
    ja .Lsb_bad
    lea scratch2(%rip), %rdx
    mov %al, (%rdx,%rcx,1)
    inc %rcx
    jmp .Lsb_check
.Lsb_write:
    # Build path_buf = prog_dir + "/" + name. The name is the
    # second word, or the third when appending.
    mov %r15, %rax
    inc %rax                      # rax = name index (1, or 2)
    lea d_words_ptr(%rip), %rcx
    mov (%rcx,%rax,8), %r12       # r12 = name pointer
    lea d_words_len(%rip), %rcx
    mov (%rcx,%rax,8), %r13       # r13 = name length
    lea path_buf(%rip), %rdi
    lea prog_dir(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    call memcpy
    lea path_buf(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $'/', (%rax,%rcx,1)
    inc %rcx
    lea (%rax,%rcx,1), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    # memcpy uses rcx as its counter, so the offset in rcx must be
    # saved across the copy.
    push %rcx
    call memcpy
    pop %rcx
    lea path_buf(%rip), %rax
    add %rcx, %rax
    add %r13, %rax
    movb $0, (%rax)
    # Open for writing (create it when it is not there). Plain
    # form empties it; append form adds to the end.
    lea path_buf(%rip), %rdi
    test %r15, %r15
    jne .Lsb_open_append
    mov $(O_WRONLY+O_CREAT+O_TRUNC), %rsi
    jmp .Lsb_open_do
.Lsb_open_append:
    mov $(O_WRONLY+O_CREAT+O_APPEND), %rsi
.Lsb_open_do:
    mov $0755, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lsb_done
    mov %rax, %r14                # r14 = file handle
    # Write the bytes from scratch2.
    mov %r14, %rdi
    lea scratch2(%rip), %rsi
    mov %rbx, %rdx
    mov $SYS_WRITE, %rax
    syscall
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # Make sure the file is executable even when it already existed.
    lea path_buf(%rip), %rdi
    mov $0755, %rsi
    mov $SYS_CHMOD, %rax
    syscall
    jmp .Lsb_done
.Lsb_no_file:
    call set_last_answer_neither
    lea msg_bytes_no_file(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lsb_done
.Lsb_big:
    call set_last_answer_neither
    lea msg_bytes_big(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lsb_done
.Lsb_bad:
    # The bad item is still in cur_items[rcx]. Print it, then fail.
    push %rcx
    call set_last_answer_neither
    lea msg_bytes_bad(%rip), %rsi
    call print_cstr
    pop %rcx
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    call print_str
    lea msg_not_byte(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lsb_done
.Lsb_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# store_json_file: write the working list as JSON (indent 2).
# In: rdi = file name pointer, rsi = file name length.
store_json_file:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    # Build path_buf = prog_dir + "/" + name.
    lea path_buf(%rip), %rdi
    lea prog_dir(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    call memcpy
    lea path_buf(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $'/', (%rax,%rcx,1)
    inc %rcx
    lea (%rax,%rcx,1), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    # memcpy uses rcx as its counter, so the offset in rcx must be
    # saved across the copy.
    push %rcx
    call memcpy
    pop %rcx
    lea path_buf(%rip), %rax
    add %rcx, %rax
    add %r13, %rax
    movb $0, (%rax)
    # Open for writing (create it when it is not there, empty it).
    lea path_buf(%rip), %rdi
    mov $(O_WRONLY+O_CREAT+O_TRUNC), %rsi
    mov $0644, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lsjf_done
    mov %rax, %r14                # r14 = file handle
    # Write the list as a JSON array at indent level 0.
    # Build a list value holding the working list, then write it.
    lea cur_items(%rip), %rdi
    mov cur_count(%rip), %rsi
    lea hist_stored(%rip), %rdx
    call value_new_list
    mov %rax, %rdi
    mov %r14, %rsi
    xor %rdx, %rdx
    call json_write_value
    # A final newline, like Python's json.dump does not add one,
    # so do not add one. (Python's json.dump writes no trailing
    # newline.) Leave the file exactly as written.
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lsjf_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cmd_copy_fn: copy a file's bytes onto the end of another file:
# Copy [source] to [destination]. Byte-level, so it works for
# binary files and for files too big to hold as a list. It appends
# to the destination (creating it, mode 0755), so a program can
# build a file piece by piece. A missing source, or no word 'to',
# is a failure (neither AND the message).
cmd_copy_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Find the word 'to' (either case) among the rest words.
    xor %r12, %r12                # r12 = index of 'to', or -1
    mov $-1, %r12
    xor %rbx, %rbx                # rbx = word index
.Lcp_find:
    cmp d_nwords(%rip), %rbx
    jae .Lcp_found
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea str_to(%rip), %rdx
    mov $2, %rcx
    push %rbx
    push %r12
    call memeq_ci
    pop %r12
    pop %rbx
    test %rax, %rax
    je .Lcp_next
    mov %rbx, %r12
    jmp .Lcp_found
.Lcp_next:
    inc %rbx
    jmp .Lcp_find
.Lcp_found:
    cmp $0, %r12
    jle .Lcp_bad
    mov d_nwords(%rip), %rax
    dec %rax
    cmp %r12, %rax
    je .Lcp_bad
    # Build the source path in path_buf: prog_dir + "/" + the
    # words before 'to', joined with single spaces.
    lea path_buf(%rip), %rdi
    lea prog_dir(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    call memcpy
    lea path_buf(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $'/', (%rax,%rcx,1)
    inc %rcx
    mov %rcx, %r13                # r13 = length so far
    xor %r14, %r14                # r14 = word index
.Lcp_src:
    cmp %r12, %r14
    jae .Lcp_src_done
    test %r14, %r14
    je .Lcp_src_word
    lea path_buf(%rip), %rax
    movb $' ', (%rax,%r13,1)
    inc %r13
.Lcp_src_word:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%r14,8), %rsi
    lea d_words_len(%rip), %rax
    mov (%rax,%r14,8), %rdx
    push %r13
    push %r14
    lea path_buf(%rip), %rax
    lea (%rax,%r13,1), %rdi
    call memcpy
    pop %r14
    pop %r13
    add %rdx, %r13
    inc %r14
    jmp .Lcp_src
.Lcp_src_done:
    lea path_buf(%rip), %rax
    movb $0, (%rax,%r13,1)
    # Build the destination path in scratch2 the same way, from
    # the words after 'to'.
    lea scratch2(%rip), %rdi
    lea prog_dir(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    call memcpy
    lea scratch2(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $'/', (%rax,%rcx,1)
    inc %rcx
    mov %rcx, %r15                # r15 = length so far
    mov %r12, %r14
    inc %r14                      # r14 = first word after 'to'
.Lcp_dst:
    cmp d_nwords(%rip), %r14
    jae .Lcp_dst_done
    cmp %r12, %r14
    je .Lcp_dst_word
    # A space before every word after the first.
    mov %r12, %rax
    inc %rax
    cmp %r14, %rax
    je .Lcp_dst_word
    lea scratch2(%rip), %rax
    movb $' ', (%rax,%r15,1)
    inc %r15
.Lcp_dst_word:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%r14,8), %rsi
    lea d_words_len(%rip), %rax
    mov (%rax,%r14,8), %rdx
    push %r14
    push %r15
    lea scratch2(%rip), %rax
    lea (%rax,%r15,1), %rdi
    call memcpy
    pop %r15
    pop %r14
    add %rdx, %r15
    inc %r14
    jmp .Lcp_dst
.Lcp_dst_done:
    lea scratch2(%rip), %rax
    movb $0, (%rax,%r15,1)
    # Open the source for reading.
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lcp_no_src
    mov %rax, %rbx                # rbx = source handle
    # Open the destination for appending (create it).
    lea scratch2(%rip), %rdi
    mov $(O_WRONLY+O_CREAT+O_APPEND), %rsi
    mov $0755, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lcp_no_dst
    mov %rax, %r14                # r14 = destination handle
    # Copy in chunks of 8192 bytes (scratch1).
.Lcp_loop:
    mov %rbx, %rdi
    lea scratch1(%rip), %rsi
    mov $8192, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Lcp_close
    mov %rax, %r15                # r15 = bytes read
    mov %r14, %rdi
    lea scratch1(%rip), %rsi
    mov %r15, %rdx
    mov $SYS_WRITE, %rax
    syscall
    jmp .Lcp_loop
.Lcp_close:
    mov %rbx, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # Make sure the destination is executable even when it
    # already existed.
    lea scratch2(%rip), %rdi
    mov $0755, %rsi
    mov $SYS_CHMOD, %rax
    syscall
    jmp .Lcp_done
.Lcp_no_dst:
    mov %rbx, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    jmp .Lcp_done
.Lcp_no_src:
    call set_last_answer_neither
    lea msg_no_copy_src(%rip), %rsi
    call print_cstr
    # Print the source path (after prog_dir + "/").
    lea path_buf(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    add $1, %rdx
    lea (%rsi,%rdx,1), %rsi
    mov %r13, %rdx
    sub prog_dir_len(%rip), %rdx
    sub $1, %rdx
    call print_str
    call print_newline
    jmp .Lcp_done
.Lcp_bad:
    call set_last_answer_neither
    lea msg_no_understand_copy(%rip), %rsi
    call print_cstr
    call print_newline
.Lcp_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
# find_substr: find a needle in a haystack, starting at a position.
# In: rdi = haystack pointer, rsi = haystack length,
# rdx = needle pointer, rcx = needle length, r8 = start position.
# Out: rax = position of the first match, or -1.
find_substr:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx                # rbx = position
.Lfs_loop:
    mov %r13, %rax
    sub %rbx, %rax
    cmp %r15, %rax
    jb .Lfs_no
    lea (%r12,%rbx,1), %rdi
    mov %r15, %rsi
    mov %r14, %rdx
    mov %r15, %rcx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call memeq
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    jne .Lfs_found
    inc %rbx
    jmp .Lfs_loop
.Lfs_found:
    mov %rbx, %rax
    jmp .Lfs_done
.Lfs_no:
    mov $-1, %rax
.Lfs_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# link_a_ptr/link_a_len, link_b_ptr/link_b_len, link_q_ptr/link_q_len:
# the three parts of a Link line, kept in globals while it is parsed.
    .section .bss
    .align 8
link_a_ptr:
    .skip 8
link_a_len:
    .skip 8
link_b_ptr:
    .skip 8
link_b_len:
    .skip 8
link_q_ptr:
    .skip 8
link_q_len:
    .skip 8
    .section .text

cmd_link_fn:
    # Link A to B as Q. The text is d_rest (the rest words joined).
    # Find " to " first, then " as " after it.
    lea d_rest(%rip), %rdi
    mov d_rest_len(%rip), %rsi
    lea .Lstr_to(%rip), %rdx
    mov $4, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Llk_no_understand
    mov %rax, %r12                # r12 = position of " to "
    lea d_rest(%rip), %rdi
    mov d_rest_len(%rip), %rsi
    lea .Lstr_as(%rip), %rdx
    mov $4, %rcx
    lea 4(%r12), %r8              # start after " to "
    call find_substr
    cmp $-1, %rax
    je .Llk_no_understand
    mov %rax, %r13                # r13 = position of " as "
    # A = d_rest[0..r12), B = [r12+4, r13), Q = [r13+4, end).
    # Trim each; any empty part means the link does not match.
    lea d_rest(%rip), %rdi
    mov %r12, %rsi
    call trim
    test %rdx, %rdx
    je .Llk_no_understand
    mov %rax, link_a_ptr(%rip)
    mov %rdx, link_a_len(%rip)
    lea d_rest(%rip), %rdi
    lea 4(%r12), %rax
    add %rdi, %rax
    mov %rax, %rdi
    mov %r13, %rsi
    sub %r12, %rsi
    sub $4, %rsi
    call trim
    test %rdx, %rdx
    je .Llk_no_understand
    mov %rax, link_b_ptr(%rip)
    mov %rdx, link_b_len(%rip)
    lea d_rest(%rip), %rdi
    lea 4(%r13), %rax
    add %rdi, %rax
    mov %rax, %rdi
    mov d_rest_len(%rip), %rsi
    sub %r13, %rsi
    sub $4, %rsi
    call trim
    test %rdx, %rdx
    je .Llk_no_understand
    mov %rax, link_q_ptr(%rip)
    mov %rdx, link_q_len(%rip)
    # Store copies of the three parts as one link.
    mov link_count(%rip), %rax
    cmp $MAX_LINKS, %rax
    jae .Llk_done
    mov link_a_ptr(%rip), %rdi
    mov link_a_len(%rip), %rsi
    call dup_str
    mov link_count(%rip), %rdx
    lea links_from(%rip), %rcx
    mov %rax, (%rcx,%rdx,8)
    mov link_b_ptr(%rip), %rdi
    mov link_b_len(%rip), %rsi
    call dup_str
    mov link_count(%rip), %rdx
    lea links_to(%rip), %rcx
    mov %rax, (%rcx,%rdx,8)
    mov link_q_ptr(%rip), %rdi
    mov link_q_len(%rip), %rsi
    call dup_str
    mov link_count(%rip), %rdx
    lea links_qual(%rip), %rcx
    mov %rax, (%rcx,%rdx,8)
    incq link_count(%rip)
.Llk_done:
    ret
.Llk_no_understand:
    call set_last_answer_neither
    lea msg_no_understand_link(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
    ret

# starts_with: does a text start with a word?
# In: rdi = text pointer, rsi = text length, rdx = word pointer,
# rcx = word length. Out: rax = 1 if it starts with the word, else 0.
starts_with:
    cmp %rcx, %rsi
    jb .Lsw2_no
    mov %rcx, %rsi                # compare only the word's length
    call memeq
    ret
.Lsw2_no:
    xor %rax, %rax
    ret

cmd_linked_fn:
    # Linked to X as Q, or Linked from X as Q. The text is d_rest.
    # "to X as Q" gives every B linked from X; "from X as Q" gives
    # every A linked to X.
    lea d_rest(%rip), %rdi
    mov d_rest_len(%rip), %rsi
    lea .Lstr_to_word(%rip), %rdx
    mov $3, %rcx
    call starts_with
    test %rax, %rax
    jne .Lkd_to
    lea d_rest(%rip), %rdi
    mov d_rest_len(%rip), %rsi
    lea .Lstr_from_word(%rip), %rdx
    mov $5, %rcx
    call starts_with
    test %rax, %rax
    jne .Lkd_from
    jmp .Lkd_no_understand
.Lkd_to:
    # "to X as Q": X = d_rest[3..as_pos), Q = after " as ".
    lea d_rest(%rip), %rdi
    mov d_rest_len(%rip), %rsi
    lea .Lstr_as(%rip), %rdx
    mov $4, %rcx
    mov $3, %r8
    call find_substr
    cmp $-1, %rax
    je .Lkd_no_understand
    mov %rax, %r12                # r12 = position of " as "
    # X = trim(d_rest[3..r12)), Q = trim(d_rest[r12+4..end)).
    lea d_rest(%rip), %rdi
    lea 3(%rdi), %rdi
    mov %r12, %rsi
    sub $3, %rsi
    call trim
    mov %rax, %r13                # r13 = X pointer
    mov %rdx, %r14                # r14 = X length
    lea d_rest(%rip), %rdi
    lea 4(%r12), %rax
    add %rdi, %rax
    mov %rax, %rdi
    mov d_rest_len(%rip), %rsi
    sub %r12, %rsi
    sub $4, %rsi
    push %r13
    push %r14
    call trim
    pop %r14
    pop %r13
    mov %rax, %r15                # r15 = Q pointer
    # (Q length is in rdx; save it.)
    push %rdx
    # Print the matching "to" names: links where from == X and qual == Q.
    mov $'[', %rdi
    call print_char
    xor %rbx, %rbx                # rbx = link index
    xor %r12, %r12                # r12 = printed count (memeq keeps it)
.Lkd_to_loop:
    cmp link_count(%rip), %rbx
    jae .Lkd_to_close
    lea links_from(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    call strlen
    mov %rax, %rsi
    lea links_from(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    mov %r13, %rdx
    mov %r14, %rcx
    call memeq
    test %rax, %rax
    je .Lkd_to_next
    lea links_qual(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    call strlen
    mov %rax, %rsi
    lea links_qual(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    mov %r15, %rdx
    mov (%rsp), %rcx              # Q length
    call memeq
    test %rax, %rax
    je .Lkd_to_next
    # A match: print the "to" name.
    test %r12, %r12
    je .Lkd_to_no_sep
    mov $',', %rdi
    call print_char
    mov $' ', %rdi
    call print_char
.Lkd_to_no_sep:
    lea links_to(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    call print_cstr
    inc %r12
.Lkd_to_next:
    inc %rbx
    jmp .Lkd_to_loop
.Lkd_to_close:
    add $8, %rsp
    mov $']', %rdi
    call print_char
    call print_newline
    ret
.Lkd_from:
    # "from X as Q": X = d_rest[5..as_pos), Q = after " as ".
    lea d_rest(%rip), %rdi
    mov d_rest_len(%rip), %rsi
    lea .Lstr_as(%rip), %rdx
    mov $4, %rcx
    mov $5, %r8
    call find_substr
    cmp $-1, %rax
    je .Lkd_no_understand
    mov %rax, %r12                # r12 = position of " as "
    lea d_rest(%rip), %rdi
    lea 5(%rdi), %rdi
    mov %r12, %rsi
    sub $5, %rsi
    call trim
    mov %rax, %r13                # r13 = X pointer
    mov %rdx, %r14                # r14 = X length
    lea d_rest(%rip), %rdi
    lea 4(%r12), %rax
    add %rdi, %rax
    mov %rax, %rdi
    mov d_rest_len(%rip), %rsi
    sub %r12, %rsi
    sub $4, %rsi
    push %r13
    push %r14
    call trim
    pop %r14
    pop %r13
    mov %rax, %r15                # r15 = Q pointer
    push %rdx                      # Q length
    mov $'[', %rdi
    call print_char
    xor %rbx, %rbx                # rbx = link index
    xor %r12, %r12                # r12 = printed count (memeq keeps it)
.Lkd_from_loop:
    cmp link_count(%rip), %rbx
    jae .Lkd_from_close
    lea links_to(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    call strlen
    mov %rax, %rsi
    lea links_to(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    mov %r13, %rdx
    mov %r14, %rcx
    call memeq
    test %rax, %rax
    je .Lkd_from_next
    lea links_qual(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    call strlen
    mov %rax, %rsi
    lea links_qual(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    mov %r15, %rdx
    mov (%rsp), %rcx              # Q length
    call memeq
    test %rax, %rax
    je .Lkd_from_next
    test %r12, %r12
    je .Lkd_from_no_sep
    mov $',', %rdi
    call print_char
    mov $' ', %rdi
    call print_char
.Lkd_from_no_sep:
    lea links_from(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    call print_cstr
    inc %r12
.Lkd_from_next:
    inc %rbx
    jmp .Lkd_from_loop
.Lkd_from_close:
    add $8, %rsp
    mov $']', %rdi
    call print_char
    call print_newline
    ret
.Lkd_no_understand:
    call set_last_answer_neither
    lea msg_no_understand_linked(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
    ret

    .section .rodata
.Lstr_to:
    .ascii " to "
.Lstr_as:
    .ascii " as "
.Lstr_to_word:
    .ascii "to "
.Lstr_from_word:
    .ascii "from "
    .section .text
cmd_show_fn:
    call show_current_text
    ret
cmd_say_fn:
    # Say prints the rest words, or the list when there are none.
    cmpq $0, d_nwords(%rip)
    je .Lsay_list
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
    ret
.Lsay_list:
    call show_current_text
    ret
# logic_rank: the knowledge rank of a logic word, or -1.
# In: rdi = word pointer, rsi = word length.
# Out: rax = 0 (neither), 1 (false), 2 (true), 3 (both), or -1.
logic_rank:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    lea str_neither(%rip), %rdx
    mov $7, %rcx
    call memeq
    test %rax, %rax
    jne .Llr_neither
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_false(%rip), %rdx
    mov $5, %rcx
    call memeq
    test %rax, %rax
    jne .Llr_false
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_true(%rip), %rdx
    mov $4, %rcx
    call memeq
    test %rax, %rax
    jne .Llr_true
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_both(%rip), %rdx
    mov $4, %rcx
    call memeq
    test %rax, %rax
    jne .Llr_both
    mov $-1, %rax
    jmp .Llr_done
.Llr_neither:
    xor %rax, %rax
    jmp .Llr_done
.Llr_false:
    mov $1, %rax
    jmp .Llr_done
.Llr_true:
    mov $2, %rax
    jmp .Llr_done
.Llr_both:
    mov $3, %rax
.Llr_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# logic_words: the four logic words, in knowledge order.
    .section .rodata
    .align 8
logic_words:
    .quad str_neither
    .quad str_false
    .quad str_true
    .quad str_both
    .section .text

# rank_to_word: the logic word for a knowledge rank.
# In: rdi = rank (0-3). Out: rax = pointer to the word.
rank_to_word:
    lea logic_words(%rip), %rax
    mov (%rax,%rdi,8), %rax
    ret

# logic_word_len: the length of a logic word for a rank.
# In: rdi = rank (0-3). Out: rax = length.
logic_word_len:
    cmp $0, %rdi
    je .Llwl_neither
    cmp $1, %rdi
    je .Llwl_false
    cmp $2, %rdi
    je .Llwl_true
    mov $4, %rax
    ret
.Llwl_neither:
    mov $7, %rax
    ret
.Llwl_false:
    mov $5, %rax
    ret
.Llwl_true:
    mov $4, %rax
    ret

cmd_not_fn:
    # NOT every logic value in the list; keep the rest.
    xor %rbx, %rbx                # rbx = index
.Lnt_loop:
    cmp cur_count(%rip), %rbx
    jae .Lnt_done
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %rbx
    call value_text               # rax = length, scratch1 = text
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    call logic_rank               # rax = rank, or -1
    pop %rbx
    test %rax, %rax
    js .Lnt_next                  # -1: not a logic value, keep it
    # NOT rank = 3 - rank.
    mov $3, %rcx
    sub %rax, %rcx                # rcx = NOT rank
    mov %rcx, %rdi
    push %rbx
    call rank_to_word             # rax = word pointer
    mov %rax, %r12                # r12 = word pointer
    mov %rcx, %rdi
    call logic_word_len           # rax = word length
    mov %rax, %rsi
    mov %r12, %rdi
    lea hist_not(%rip), %rdx
    call value_new_word
    mov %rax, %rcx                # rcx = the new value
    pop %rbx
    lea cur_items(%rip), %rax
    mov %rcx, (%rax,%rbx,8)
.Lnt_next:
    inc %rbx
    jmp .Lnt_loop
.Lnt_done:
    ret
cmd_and_fn:
    # AND the first two logic values; print the answer.
    # AND is the maximum knowledge of the two.
    movq $-1, %r12                # r12 = first rank, or -1
    movq $-1, %r13                # r13 = second rank, or -1
    xor %rbx, %rbx                # rbx = index
.Lan_loop:
    cmp cur_count(%rip), %rbx
    jae .Lan_answer
    cmpq $-1, %r13
    jne .Lan_answer               # already have two
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %rbx
    push %r12
    push %r13
    call value_text
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    call logic_rank
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    js .Lan_next
    cmpq $-1, %r12
    je .Lan_first
    mov %rax, %r13                # second rank
    jmp .Lan_next
.Lan_first:
    mov %rax, %r12                # first rank
.Lan_next:
    inc %rbx
    jmp .Lan_loop
.Lan_answer:
    cmpq $-1, %r12
    je .Lan_done                  # no logic values: print nothing
    cmpq $-1, %r13
    je .Lan_one
    mov %r12, %rax
    cmp %r13, %rax
    cmovb %r13, %rax              # rax = max(first, second)
    jmp .Lan_print
.Lan_one:
    mov %r12, %rax                # just the one value
.Lan_print:
    mov %rax, %rdi
    call rank_to_word
    mov %rax, %rsi
    call print_cstr
    call print_newline
.Lan_done:
    ret
cmd_or_fn:
    # OR the first two logic values; print the answer.
    # OR is the minimum knowledge of the two.
    movq $-1, %r12                # r12 = first rank, or -1
    movq $-1, %r13                # r13 = second rank, or -1
    xor %rbx, %rbx                # rbx = index
.Lor_loop:
    cmp cur_count(%rip), %rbx
    jae .Lor_answer
    cmpq $-1, %r13
    jne .Lor_answer               # already have two
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %rbx
    push %r12
    push %r13
    call value_text
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    call logic_rank
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    js .Lor_next
    cmpq $-1, %r12
    je .Lor_first
    mov %rax, %r13                # second rank
    jmp .Lor_next
.Lor_first:
    mov %rax, %r12                # first rank
.Lor_next:
    inc %rbx
    jmp .Lor_loop
.Lor_answer:
    cmpq $-1, %r12
    je .Lor_done                  # no logic values: print nothing
    cmpq $-1, %r13
    je .Lor_one
    mov %r12, %rax
    cmp %r13, %rax
    cmova %r13, %rax              # rax = min(first, second)
    jmp .Lor_print
.Lor_one:
    mov %r12, %rax                # just the one value
.Lor_print:
    mov %rax, %rdi
    call rank_to_word
    mov %rax, %rsi
    call print_cstr
    call print_newline
.Lor_done:
    ret
# ==================================================================
# Web serving: a real HTTP server on plain sockets.
#
# Listen opens a TCP port. Accept waits for a visitor and reads
# their request: the request line, the headers, and the body the
# headers promise. The request becomes the working list: [method,
# path, key value, ...], so Find, Keep, Count and Match can work on
# it. Write sends the page back: a status line, Content-Type and
# Content-Length headers, and the body, which is the list's text.
# Close ends the visit. Serve loops over visitors, and routes by
# links: a link from a path to a .t file, qualified "route", names
# the transformation that answers that path. A page is never printed
# to stdout here; it goes to the visitor.
#
# Serve snapshots the working list when it starts, so each visitor
# starts from the same list, and restores it when it returns, so a
# batch program that mentions Serve still runs to completion. When
# no visitor arrives within one second, Serve returns and the
# program goes on; a program that IS a server repeats Serve with
# Loop. The headers are fixed and carry no Date, so the bytes are
# the same every time.
# ==================================================================

# The server's state. server_fd and conn_fd are -1 when there is
# none; http_status is 200, 400, or 404.
    .section .bss
    .align 8
server_fd:
    .skip 8
conn_fd:
    .skip 8
http_status:
    .skip 8
# The working list as it was when Serve started, and the request
# items of the visitor being answered.
snap_items:
    .skip MAX_LIST * 8
snap_count:
    .skip 8
req_items:
    .skip MAX_LIST * 8
req_count:
    .skip 8
# The raw request bytes, and where its headers end.
req_buf:
    .skip REQ_BUF_SIZE
# req_probe: one byte, for peeking past a request that exactly
# fills req_buf: if a byte is already waiting, the request is over
# the cap; if not, it is exactly at the cap and is answered.
req_probe:
    .skip 8
req_len:
    .skip 8
req_head_len:
    .skip 8
# req_deadline: the second the current request must finish by.
# A visitor gets ten seconds from accept: one that dribbles a
# byte at a time must not hold the server forever.
req_deadline:
    .skip 8
# The server limits, as Set leaves them. Each run starts at the
# defaults (request size 65536, connections waiting 8, field size
# 4095, request time 10); Set writes them, Serve and Listen read
# them. The .equ constants above stay the defaults and ceilings.
lim_req_size:
    .skip 8
lim_max_conn:
    .skip 8
lim_field:
    .skip 8
lim_req_time:
    .skip 8
# set_name_buf: the limit name Set is given, lowercased and joined
# with single spaces, so it can be matched and printed as one name.
set_name_buf:
    .skip 8192
# The page body being built, and the whole response being sent.
body_buf:
    .skip BODY_BUF_SIZE
resp_buf:
    .skip RESP_BUF_SIZE
resp_pos:
    .skip 8
# The address bound by Listen, and the pollfd used while waiting.
srv_addr:
    .skip 16
poll_item:
    .skip 8
# The visitor's address, as accept() reports it, and the visitor's
# IP as text ("ip 1.2.3.4"), for the request list.
peer_addr:
    .skip 16
peer_addr_len:
    .skip 8
peer_ip_buf:
    .skip 32
peer_ip_len:
    .skip 8
# heap_mark: where the heap stood when Serve started. Each request
# is answered from a fresh heap: values made while answering one
# visitor are garbage once the snapshot is restored, so the heap
# is wound back to this mark before the next visitor. Without it
# the heap runs out after about 300 home pages and the server
# dies. Links made while answering a request do not survive the
# rewind; links made before Serve do.
heap_mark:
    .skip 8
# The decoded path of the request, and the pieces of one field.
req_path_buf:
    .skip 4096
field_key_buf:
    .skip 4096
field_key_len:
    .skip 8
field_val_buf:
    .skip 4096
field_val_len:
    .skip 8
field_buf:
    .skip 8192
    .section .text

# htons: turn a host-order port into network order (big-endian).
# In: rdi = port. Out: rax = the port with its bytes swapped.
htons:
    mov %rdi, %rax
    and $0xFF, %rax
    shl $8, %rax
    mov %rdi, %rcx
    shr $8, %rcx
    and $0xFF, %rcx
    or %rcx, %rax
    ret

# do_listen: open a TCP socket, bind it to a port, and listen.
# In: rdi = port. Out: rax = the socket, or -1 when it failed.
# A failure closes any socket already opened.
do_listen:
    push %rbx
    push %r12
    mov %rdi, %r12                # r12 = port
    # socket(AF_INET, SOCK_STREAM, 0).
    mov $AF_INET, %rdi
    mov $SOCK_STREAM, %rsi
    xor %rdx, %rdx
    mov $SYS_SOCKET, %rax
    syscall
    cmp $0, %rax
    jl .Ldl_fail
    mov %rax, %rbx                # rbx = socket
    # setsockopt(socket, SOL_SOCKET, SO_REUSEADDR, 1): let the port
    # be bound again right after a restart. A failure here is not
    # fatal: go on without it.
    mov %rbx, %rdi
    mov $SOL_SOCKET, %rsi
    mov $SO_REUSEADDR, %rdx
    lea so_reuse_val(%rip), %r10
    mov $4, %r8
    mov $SYS_SETSOCKOPT, %rax
    syscall
    # Build the address: family 2, port in network order, any address.
    mov %r12, %rdi
    call htons
    mov %rax, %r12                # r12 = port in network order
    lea srv_addr(%rip), %rcx
    movw $AF_INET, (%rcx)
    mov %r12w, 2(%rcx)
    movl $0, 4(%rcx)
    movq $0, 8(%rcx)
    mov %rbx, %rdi
    lea srv_addr(%rip), %rsi
    mov $16, %rdx
    mov $SYS_BIND, %rax
    syscall
    cmp $0, %rax
    jl .Ldl_close_fail
    # listen(socket, lim_max_conn): at most that many connections
    # wait to be accepted. Past that the kernel refuses new ones,
    # and the server itself holds only one at a time, each bounded
    # by the request-time limit, so a crowd cannot stall it.
    # Set before Listen writes lim_max_conn; Listen reads it here.
    mov %rbx, %rdi
    mov lim_max_conn(%rip), %rsi
    mov $SYS_LISTEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldl_close_fail
    mov %rbx, %rax
    pop %r12
    pop %rbx
    ret
.Ldl_close_fail:
    mov %rbx, %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Ldl_fail:
    mov $-1, %rax
    pop %r12
    pop %rbx
    ret

# write_all: write every byte to a file, in a loop (a write can send
# only part of the bytes). In: rdi = fd, rsi = pointer, rdx = length.
# Out: rax = 0 when all went out, -1 on error.
write_all:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %rbx                # rbx = bytes left
.Lwra_loop:
    test %rbx, %rbx
    je .Lwra_ok
    mov %r12, %rdi
    mov %r13, %rsi
    mov %rbx, %rdx
    mov $SYS_WRITE, %rax
    syscall
    cmp $0, %rax
    jle .Lwra_fail                # 0 (closed) or an error
    add %rax, %r13
    sub %rax, %rbx
    jmp .Lwra_loop
.Lwra_ok:
    xor %rax, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lwra_fail:
    mov $-1, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret

cmd_listen_fn:
    # Listen on a port: the port is the first rest word that is a
    # whole number, so "Listen 8080" and "Listen on port 8080" mean
    # the same. A missing or out-of-range port is a failure.
    push %rbx
    push %r12
    push %r13
    xor %rbx, %rbx                # rbx = word index
    mov $-1, %r12                 # r12 = port, or -1
.Lli_scan:
    cmp d_nwords(%rip), %rbx
    jae .Lli_no_port
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    call atoi_word                # rax = number, rdx = 1 when whole
    test %rdx, %rdx
    je .Lli_next
    mov %rax, %r12
    jmp .Lli_have_port
.Lli_next:
    inc %rbx
    jmp .Lli_scan
.Lli_have_port:
    cmp $1, %r12
    jb .Lli_no_port
    cmp $65535, %r12
    ja .Lli_no_port
    # Close an old listener first, if there is one.
    cmpq $-1, server_fd(%rip)
    je .Lli_open
    mov server_fd(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, server_fd(%rip)
.Lli_open:
    mov %r12, %rdi
    call do_listen
    cmp $0, %rax
    jl .Lli_fail
    mov %rax, server_fd(%rip)
    lea msg_listening(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lli_done
.Lli_fail:
    call set_last_answer_neither
    lea msg_no_listen(%rip), %rsi
    call print_cstr
    mov %r12, %rdi
    lea num_buf(%rip), %rsi
    call int_to_str               # rax = pointer, rdx = length
    mov %rax, %rsi
    call print_str
    call print_newline
    jmp .Lli_done
.Lli_no_port:
    call set_last_answer_neither
    lea msg_no_understand_listen(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
.Lli_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

cmd_set_fn:
    # Set [limit] to [number]: set one server limit. The word
    # "to" marks the form: the limit name is the words before
    # "to" (lowercased, joined with single spaces), the value is
    # the first whole-number word after "to". A failure gives
    # neither AND its message, and the limit stays as it was:
    # no "to", no name, or nothing after "to" says "I do not
    # understand the set: Set <line>"; an unknown name says "I
    # do not know the limit: <name>"; a non-number says "<word>
    # is not a number"; below 1 says "<name> must be at least 1";
    # above the ceiling says "<name> cannot be more than <top>".
    # On success the limit is set and nothing is printed; Serve
    # and Listen read it. The match is case-insensitive, the
    # same as the Python interpreter.
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Find "to" among the rest words, ignoring case.
    xor %rbx, %rbx                 # rbx = word index
.Lset_find_to:
    cmp d_nwords(%rip), %rbx
    jae .Lset_bad_form
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea str_kw_to(%rip), %rdx
    mov $2, %rcx
    call memeq_ci
    test %rax, %rax
    jne .Lset_found_to
    inc %rbx
    jmp .Lset_find_to
.Lset_found_to:
    mov %rbx, %r12                 # r12 = index of "to"
    test %r12, %r12
    je .Lset_bad_form              # no name before "to"
    mov d_nwords(%rip), %rax
    dec %rax
    cmp %r12, %rax
    je .Lset_bad_form              # nothing after "to"
    # Build the name: the words before "to", lowercased, joined
    # with single spaces, into set_name_buf.
    lea set_name_buf(%rip), %r15   # r15 = write cursor
    xor %rbx, %rbx                 # rbx = word index
.Lset_name:
    cmp %r12, %rbx
    jae .Lset_name_done
    test %rbx, %rbx
    je .Lset_name_word
    movb $' ', (%r15)
    inc %r15
.Lset_name_word:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    mov %r15, %rdx
    push %rbx
    push %r12
    call lower_copy                # word, lowercased, into the buffer
    pop %r12
    pop %rbx
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    add %rsi, %r15
    inc %rbx
    jmp .Lset_name
.Lset_name_done:
    movb $0, (%r15)
    # Match the name. r13 = ceiling, r14 = the limit's address.
    lea set_name_buf(%rip), %rdi
    lea str_name_req_size(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lset_req_size
    lea set_name_buf(%rip), %rdi
    lea str_name_conn(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lset_conn
    lea set_name_buf(%rip), %rdi
    lea str_name_field(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lset_field
    lea set_name_buf(%rip), %rdi
    lea str_name_req_time(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lset_req_time
    jmp .Lset_no_limit
.Lset_req_size:
    lea lim_req_size(%rip), %r14
    mov $65536, %r13
    jmp .Lset_value
.Lset_conn:
    lea lim_max_conn(%rip), %r14
    mov $128, %r13
    jmp .Lset_value
.Lset_field:
    lea lim_field(%rip), %r14
    mov $4095, %r13
    jmp .Lset_value
.Lset_req_time:
    lea lim_req_time(%rip), %r14
    mov $60, %r13
    jmp .Lset_value
.Lset_value:
    # The value is the first whole-number word after "to".
    lea 1(%r12), %rbx
.Lset_scan:
    cmp d_nwords(%rip), %rbx
    jae .Lset_not_number
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    call atoi_word                 # rax = number, rdx = 1 when whole
    test %rdx, %rdx
    je .Lset_next
    cmp $1, %rax
    jl .Lset_too_small             # zero or negative: no switching off
    cmp %r13, %rax
    jg .Lset_too_big               # above the ceiling
    mov %rax, (%r14)
    jmp .Lset_done
.Lset_next:
    inc %rbx
    jmp .Lset_scan
.Lset_bad_form:
    # No "to", no name, or nothing after "to".
    call set_last_answer_neither
    lea msg_no_understand_set(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lset_done
.Lset_no_limit:
    # An unknown limit name.
    call set_last_answer_neither
    lea msg_set_no_limit(%rip), %rsi
    call print_cstr
    lea set_name_buf(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lset_done
.Lset_not_number:
    # No whole number after "to": the first word after "to" is
    # not a number.
    call set_last_answer_neither
    lea msg_set_prefix(%rip), %rsi
    call print_cstr
    lea d_words_ptr(%rip), %rax
    lea 1(%r12), %rbx
    mov (%rax,%rbx,8), %rsi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rdx
    call print_str
    lea str_is_not_number(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lset_done
.Lset_too_small:
    # Below 1.
    call set_last_answer_neither
    lea msg_set_prefix(%rip), %rsi
    call print_cstr
    lea set_name_buf(%rip), %rsi
    call print_cstr
    lea str_at_least_1(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lset_done
.Lset_too_big:
    # Above the ceiling.
    call set_last_answer_neither
    lea msg_set_prefix(%rip), %rsi
    call print_cstr
    lea set_name_buf(%rip), %rsi
    call print_cstr
    lea str_no_more_than(%rip), %rsi
    call print_cstr
    mov %r13, %rdi
    lea num_buf(%rip), %rsi
    call int_to_str                # rax = pointer, rdx = length
    mov %rax, %rsi
    call print_str
    call print_newline
.Lset_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

cmd_accept_fn:
    # Accept a visitor: wait forever for one, read their request,
    # and make it the working list.
    cmpq $-1, server_fd(%rip)
    je .Lac_no_server
    mov $-1, %rdi                # wait forever
    call accept_request
    ret
.Lac_no_server:
    call set_last_answer_neither
    lea msg_no_accept(%rip), %rsi
    call print_cstr
    call print_newline
    ret

cmd_write_fn:
    # Write a response to the visitor: status 200, the working list
    # as the page. The page goes to the visitor, never to stdout.
    movq $200, http_status(%rip)
    call send_response
    ret

cmd_close_fn:
    # Close the connection with the visitor, if there is one.
    cmpq $-1, conn_fd(%rip)
    je .Lcl_done
    mov conn_fd(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, conn_fd(%rip)
.Lcl_done:
    ret

# field_key: the key of one request field item, and whether it
# carries a value. A "key value" item is a list whose first word is
# the key and whose second word starts the value; a bare word is a
# key with no value (an empty form field decodes to just its key).
# In: rdi = the field item value. Out: rax = the key text
# (null-terminated), rdx = key length, rcx = 1 when the field has a
# value, 0 when it is bare.
field_key:
    push %rbx
    mov V_ITEMS(%rdi), %rax
    test %rax, %rax
    je .Lfk_word
    # A list: the first item is the key, a second item is the value.
    mov (%rax), %rbx
    mov V_TEXT(%rbx), %rbx        # rbx = key text
    mov V_COUNT(%rdi), %rcx
    cmp $2, %rcx
    jae .Lfk_have
    xor %rcx, %rcx
    jmp .Lfk_len
.Lfk_have:
    mov $1, %rcx
    jmp .Lfk_len
.Lfk_word:
    # A bare word: the word itself is the key, with no value.
    mov V_TEXT(%rdi), %rbx        # rbx = key text
    xor %rcx, %rcx
.Lfk_len:
    mov %rbx, %rdi
    push %rcx
    push %rbx
    call strlen
    pop %rbx
    pop %rcx
    mov %rax, %rdx                # rdx = key length
    mov %rbx, %rax                # rax = key text
    pop %rbx
    ret

# validate_submission: is this request a report submission, and if
# so is it well-formed? A POST to /report must carry every required
# field (phone, name, corner, asked, got, description) exactly once
# and non-empty, and no field at all may appear twice. Anything else
# is not a submission and passes. Out: rax = 0 when the request may
# go on to the program, 1 when it is a bad submission: the caller
# answers 400 and stores nothing. The check runs on the decoded
# request items in req_items, so it sees the values as the program
# would, and it runs before any route file, so a bad submission
# never reaches the program at all.
validate_submission:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Only a request with a method and a path can be a submission.
    cmpq $2, req_count(%rip)
    jb .Lvs_ok
    # The method must be POST (any case).
    lea req_items(%rip), %rax
    mov (%rax), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = method length
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    lea str_post_lower(%rip), %rdx
    mov $4, %rcx
    call memeq_ci
    test %rax, %rax
    je .Lvs_ok
    # The path must be /report.
    lea req_items(%rip), %rax
    mov 8(%rax), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text
    lea scratch1(%rip), %rdi
    lea str_report_path(%rip), %rsi
    call streq
    test %rax, %rax
    je .Lvs_ok
    # It is a submission. Check each required field: present once,
    # with a value.
    xor %r12, %r12                # r12 = required-field index
.Lvs_req:
    cmp $6, %r12
    jae .Lvs_dup
    lea submit_fields(%rip), %rax
    mov (%rax,%r12,8), %r13       # r13 = required name
    xor %r14, %r14                # r14 = times seen
    xor %r15, %r15                # r15 = 1 when a bare one was seen
    xor %rbx, %rbx                # rbx = item index
    jmp .Lvs_req_scan
.Lvs_req_next:
    inc %rbx
.Lvs_req_scan:
    cmp req_count(%rip), %rbx
    jae .Lvs_req_done
    cmp $2, %rbx
    jb .Lvs_req_next              # skip method and path
    lea req_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call field_key                # rax = key, rcx = has value
    mov %rax, %rdi
    mov %r13, %rsi
    push %rcx                     # streq clobbers rcx: save it
    call streq
    pop %rcx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    je .Lvs_req_next
    inc %r14
    test %rcx, %rcx
    jne .Lvs_req_next
    mov $1, %r15                 # bare: present but empty
    jmp .Lvs_req_next
.Lvs_req_done:
    cmp $1, %r14
    jne .Lvs_bad                  # missing (0) or repeated (2+)
    test %r15, %r15
    jne .Lvs_bad                  # empty
    inc %r12
    jmp .Lvs_req
.Lvs_dup:
    # No field name may appear twice, required or not.
    mov $2, %rbx                  # rbx = first item index
.Lvs_dup_outer:
    cmp req_count(%rip), %rbx
    jae .Lvs_ok
    lea req_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    push %rbx
    call field_key
    pop %rbx
    mov %rax, %r12                # r12 = this key
    mov %rbx, %r13
    inc %r13                      # r13 = later item index
.Lvs_dup_inner:
    cmp req_count(%rip), %r13
    jae .Lvs_dup_next
    lea req_items(%rip), %rax
    mov (%rax,%r13,8), %rdi
    push %rbx
    push %r12
    push %r13
    call field_key
    mov %rax, %rdi
    mov %r12, %rsi
    call streq
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    jne .Lvs_bad
    inc %r13
    jmp .Lvs_dup_inner
.Lvs_dup_next:
    inc %rbx
    jmp .Lvs_dup_outer
.Lvs_bad:
    mov $1, %rax
    jmp .Lvs_out
.Lvs_ok:
    xor %rax, %rax
.Lvs_out:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

cmd_serve_fn:
    # Serve the site: accept a visitor, answer, close, again.
    # The answer is driven by routing, not hardcoded: the request
    # path is looked up among the links qualified "route", and the
    # linked transformation (.t file) is run to build the page.
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Save the answer and the heap mark: Serve restores both
    # when it returns, and each request starts from a fresh heap.
    # Both are saved on the stack, so a Serve inside a route
    # file (a nested Serve) does not lose the outer mark.
    mov last_ans(%rip), %rax
    push %rax
    mov heap_mark(%rip), %rax
    push %rax
    mov heap_ptr(%rip), %rax
    mov %rax, heap_mark(%rip)
    lea msg_serving(%rip), %rsi
    call print_cstr
    call print_newline
    cmpq $-1, server_fd(%rip)
    je .Lsrv_done                 # nothing is listening: nothing to serve
    # Snapshot the working list: each visitor starts from it.
    mov cur_count(%rip), %rax
    mov %rax, snap_count(%rip)
    xor %rbx, %rbx
.Lsrv_snap:
    cmp snap_count(%rip), %rbx
    jae .Lsrv_loop
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    lea snap_items(%rip), %rax
    mov %rcx, (%rax,%rbx,8)
    inc %rbx
    jmp .Lsrv_snap
.Lsrv_loop:
    # Restore the snapshot: the list as it was before serving.
    call restore_snapshot
    # Wind the heap back to where it stood when Serve started:
    # values made while answering the last visitor are garbage.
    mov heap_mark(%rip), %rax
    mov %rax, heap_ptr(%rip)
    # Wait one second for a visitor. None in time: Serve returns
    # and the program goes on.
    mov $1000, %rdi
    call accept_request
    cmp $1, %rax
    je .Lsrv_done                 # timeout: no visitor, return
    cmp $2, %rax
    je .Lsrv_loop                 # a bad request: carry on serving
    # A request is ready: the working list is the request. Save it.
    mov cur_count(%rip), %rax
    mov %rax, req_count(%rip)
    xor %rbx, %rbx
.Lsrv_save_req:
    cmp req_count(%rip), %rbx
    jae .Lsrv_validate
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    lea req_items(%rip), %rax
    mov %rcx, (%rax,%rbx,8)
    inc %rbx
    jmp .Lsrv_save_req
.Lsrv_validate:
    # A bad report submission is answered here, before any route
    # file runs: 400, a plain message, nothing stored.
    call validate_submission
    test %rax, %rax
    je .Lsrv_route
    movq $400, http_status(%rip)
    lea str_400_page(%rip), %rdi
    call strlen
    mov %rax, %rsi
    lea str_400_page(%rip), %rdi
    lea hist_word(%rip), %rdx
    call value_new_word
    lea cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
    jmp .Lsrv_answer
.Lsrv_route:
    # The path is the second item of the request.
    cmpq $2, req_count(%rip)
    jb .Lsrv_404
    lea req_items(%rip), %rax
    mov 8(%rax), %rdi             # the path value
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = path length, scratch1 = path
    mov %rax, %r13
    lea scratch1(%rip), %rdi
    mov %r13, %rsi
    call find_route
    test %rax, %rax
    je .Lsrv_404
    mov %rax, %r14                # r14 = route name
    # The working list is the snapshot plus the fresh request.
    call serve_list_setup
    # The route file must exist, or it is a 404.
    mov %r14, %rdi
    call strlen
    mov %rax, %rsi
    mov %r14, %rdi
    push %rsi
    push %r14
    call route_file_exists
    pop %r14
    pop %rsi
    test %rax, %rax
    je .Lsrv_404
    movq $200, http_status(%rip)
    mov %r14, %rdi
    mov %rsi, %rsi
    call read_t_file              # builds the page in the working list
    jmp .Lsrv_answer
.Lsrv_404:
    # No route, or the route file is missing: a plain 404 page.
    movq $404, http_status(%rip)
    lea str_404_page(%rip), %rdi
    call strlen
    mov %rax, %rsi
    lea str_404_page(%rip), %rdi
    lea hist_word(%rip), %rdx
    call value_new_word
    lea cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
.Lsrv_answer:
    call send_response
    # Close the visit, then serve the next one.
    cmpq $-1, conn_fd(%rip)
    je .Lsrv_loop
    mov conn_fd(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, conn_fd(%rip)
    jmp .Lsrv_loop
.Lsrv_done:
    # Leave the working list as it was before serving.
    call restore_snapshot
    # Wind the heap back to the mark, and put the answer and the
    # heap mark from before Serve back.
    mov heap_mark(%rip), %rax
    mov %rax, heap_ptr(%rip)
    pop %rax
    mov %rax, heap_mark(%rip)
    pop %rax
    mov %rax, last_ans(%rip)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# restore_snapshot: make the working list the snapshot taken when
# Serve started, so each visitor starts from the same list.
restore_snapshot:
    push %rbx
    mov snap_count(%rip), %rax
    mov %rax, cur_count(%rip)
    xor %rbx, %rbx
.Lrst_loop:
    cmp snap_count(%rip), %rbx
    jae .Lrst_done
    lea snap_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    lea cur_items(%rip), %rax
    mov %rcx, (%rax,%rbx,8)
    inc %rbx
    jmp .Lrst_loop
.Lrst_done:
    pop %rbx
    ret

# serve_list_setup: make the working list the snapshot plus the fresh
# request items, so the route transformation starts from the list as
# it was before serving, with the visitor's request joined to it.
serve_list_setup:
    call restore_snapshot
    push %rbx
    xor %rbx, %rbx
.Lsls_loop:
    cmp req_count(%rip), %rbx
    jae .Lsls_done
    mov cur_count(%rip), %rax
    cmp $MAX_LIST, %rax
    jae .Lsls_done               # no room: stop (the list is capped)
    lea req_items(%rip), %rcx
    mov (%rcx,%rbx,8), %rcx
    lea cur_items(%rip), %rdx
    mov %rcx, (%rdx,%rax,8)
    incq cur_count(%rip)
    inc %rbx
    jmp .Lsls_loop
.Lsls_done:
    pop %rbx
    ret

cmd_match_fn:
    # Match [word]: keep the items that share a word with the item
    # containing [word]. That item is a "key value" field, like
    # "q ozempic" from a visitor's request; the words after the
    # first are the value words, and every item except the field
    # itself that contains one of them is kept. This is Find with a
    # word that only exists at runtime: the word comes from the
    # list, not from the program text, so a search can filter by
    # the word a visitor asked for. When the key names no field at
    # all, nothing matches and the list becomes empty. When no word
    # is given at all, the command fails.
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    cmpq $0, d_nwords(%rip)
    je .Lmt_no_word
    cmpq $0, d_nfound(%rip)
    je .Lmt_empty                 # the key names no field: nothing matches
    # key = d_found[0].
    lea d_found_ptr(%rip), %rax
    mov (%rax), %r12              # r12 = key pointer
    lea d_found_len(%rip), %rax
    mov (%rax), %r13              # r13 = key length
    # Find the first item containing the key word.
    xor %rbx, %rbx                # rbx = index
.Lmt_find:
    cmp cur_count(%rip), %rbx
    jae .Lmt_empty                # no item carries the key: nothing matches
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    push %rbx
    call value_has_word
    pop %rbx
    test %rax, %rax
    jne .Lmt_found
    inc %rbx
    jmp .Lmt_find
.Lmt_found:
    mov %rbx, %r14                # r14 = the pattern item's index
    # The pattern item's text, split into words. The words point
    # into scratch1, so nothing called from here may write to it:
    # the check below uses text_has_word, which reads only.
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    call split_words
    cmp $2, %rax
    jb .Lmt_empty                 # one word or none: no value words
    # Keep the items (except the pattern) that contain any value
    # word (w_ptr[1] and on). Each item's text goes in scratch2.
    xor %rbx, %rbx                # rbx = item index
    xor %r15, %r15                # r15 = kept count
.Lmt_keep_loop:
    cmp cur_count(%rip), %rbx
    jae .Lmt_keep_done
    cmp %rbx, %r14
    je .Lmt_keep_next             # skip the pattern item itself
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch2(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %rbx
    push %r14
    push %r15
    call value_text               # rax = this item's text length
    pop %r15
    pop %r14
    pop %rbx
    mov %rax, %r12                # r12 = this item's text length
    # Does it contain any value word?
    mov $1, %r13                  # r13 = word index (skip the key)
.Lmt_word_loop:
    cmp w_count(%rip), %r13
    jae .Lmt_keep_next
    lea scratch2(%rip), %rdi
    mov %r12, %rsi
    lea w_ptr(%rip), %rax
    mov (%rax,%r13,8), %rdx
    lea w_len(%rip), %rax
    mov (%rax,%r13,8), %rcx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call text_has_word
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    jne .Lmt_keep_it
    inc %r13
    jmp .Lmt_word_loop
.Lmt_keep_it:
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    lea tmp_items(%rip), %rax
    mov %rcx, (%rax,%r15,8)
    inc %r15
.Lmt_keep_next:
    inc %rbx
    jmp .Lmt_keep_loop
.Lmt_keep_done:
    # Copy the kept items back into the working list.
    xor %rbx, %rbx
.Lmt_copy:
    cmp %r15, %rbx
    jae .Lmt_copy_done
    lea tmp_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    lea cur_items(%rip), %rax
    mov %rcx, (%rax,%rbx,8)
    inc %rbx
    jmp .Lmt_copy
.Lmt_copy_done:
    mov %r15, cur_count(%rip)
    jmp .Lmt_done
.Lmt_empty:
    movq $0, cur_count(%rip)
    jmp .Lmt_done
.Lmt_no_word:
    call set_last_answer_neither
    lea msg_no_understand_match(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
.Lmt_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cmd_run_fn: Run the next line on the target list. This is Stage 1's
# primitive: the interpreter in Ipsum reads a program as a list of
# lines and runs each line on the program's own list. The working
# list holds the target list as one nested item at the front, then
# the remaining lines as text items: [target, line, line, ...].
# Run takes the next line, runs it on the target's items, and puts
# the new target back at the front. When there is no target yet (the
# first item is a text item, not a list), the target starts empty.
# When there is no line left (only the target, or nothing at all),
# Run does nothing. The line is run exactly as one program line: a
# list literal, a directive, a question, a Loop, an If. A line that
# fails gives neither AND prints its message, like any failure,
# because run_line does that already. A comment line is skipped,
# and the comment state is kept in run_comment_state between Runs,
# so a comment can span lines.
#
# How to tell the target from a line: a list value has no text
# (V_TEXT is 0) and a word value always has text, even an empty
# word, so the first item is the target exactly when its V_TEXT
# is 0. The target's values are never flattened to text: a word
# list prints with brackets, and flattening it would change what
# Show prints. The swap is by pointer: the target's items are
# copied into the working list, the line runs, and the result is
# wrapped in a fresh list value.
cmd_run_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Nothing to run when the list is empty.
    mov cur_count(%rip), %rax
    test %rax, %rax
    je .Lrun_done
    # Is the first item a list (V_TEXT == 0)? Then it is the
    # target, and the line is the second item. A word first item
    # is itself the line, and the target starts empty.
    lea cur_items(%rip), %rax
    mov (%rax), %r12              # r12 = first item
    mov V_TEXT(%r12), %rax
    test %rax, %rax
    jne .Lrun_no_target
    # Target first: need a second item, the line.
    cmpq $2, cur_count(%rip)
    jb .Lrun_done                 # only the target: nothing to run
    mov V_ITEMS(%r12), %r13       # r13 = target items array
    mov V_COUNT(%r12), %r14       # r14 = target count
    lea cur_items(%rip), %rax
    mov 8(%rax), %r15             # r15 = the line item
    mov $2, %rbx                  # rbx = the rest starts at index 2
    jmp .Lrun_have_line
.Lrun_no_target:
    # No target yet: the line is the first item, the target is empty.
    xor %r13, %r13                # r13 = no target items array
    xor %r14, %r14                # r14 = target count 0
    mov %r12, %r15                # r15 = the line item
    mov $1, %rbx                  # rbx = the rest starts at index 1
.Lrun_have_line:
    # Save the remaining lines on the heap: a Run inside this one
    # (a target line that is itself a Run) saves its own rest on
    # the heap too, so the outer Run's rest survives. The block
    # pointer and the count stay on the stack across the run.
    # r12 (the first item) is no longer needed: reuse it for the block.
    mov cur_count(%rip), %rax
    sub %rbx, %rax                # rax = how many rest items
    mov %rax, %rcx                # rcx = rest count
    # alloc uses rcx as a scratch register, so the rest count in
    # rcx must be saved across the call, or the save below would
    # run away.
    mov %rax, %rdi
    shl $3, %rdi
    push %rcx
    call alloc                    # rax = fresh block for the rest
    pop %rcx
    mov %rax, %r12                # r12 = rest block
    xor %rdx, %rdx                # rdx = rest index
.Lrun_save:
    cmp %rcx, %rdx
    jae .Lrun_saved
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rax
    mov %rax, (%r12,%rdx,8)
    inc %rbx
    inc %rdx
    jmp .Lrun_save
.Lrun_saved:
    push %r12                     # save the rest block
    push %rcx                     # save the rest count
    # Swap the target in as the working list.
    test %r14, %r14
    je .Lrun_target_empty
    lea cur_items(%rip), %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    shl $3, %rdx
    call memcpy
    mov %r14, cur_count(%rip)
    jmp .Lrun_execute
.Lrun_target_empty:
    movq $0, cur_count(%rip)
.Lrun_execute:
    # The line's text, copied onto the heap: the words of a line
    # point into it, and a Run inside this one copies its own line
    # onto the heap too, so this line's text survives. Its text
    # first lands in scratch1, which commands overwrite.
    mov %r15, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = line length, in scratch1
    mov %rax, %rsi                # rsi = length, for dup_str
    lea scratch1(%rip), %rdi
    push %rsi                     # save the length across dup_str
    call dup_str                  # rax = heap copy of the line
    mov %rax, %rdi                # rdi = heap line, for run_one_line
    pop %rsi                      # rsi = line length
    mov run_comment_state(%rip), %rbx
    call run_one_line
    mov %rbx, run_comment_state(%rip)
    # The result is the new target. Wrap it in a fresh list value:
    # value_new_list keeps the array pointer it is given, so copy
    # the working list into a fresh heap array first.
    mov cur_count(%rip), %rax     # rax = new target count
    mov %rax, %rdi
    shl $3, %rdi
    call alloc                    # rax = fresh array (valid even for 0)
    mov %rax, %r12                # r12 = fresh array
    mov %r12, %rdi                # dest = the fresh array
    lea cur_items(%rip), %rsi     # src = the working list
    mov cur_count(%rip), %rdx
    shl $3, %rdx
    call memcpy
    mov %r12, %rdi
    mov cur_count(%rip), %rsi
    lea hist_target(%rip), %rdx
    call value_new_list           # rax = the new target value
    mov %rax, %r14                # r14 = the new target value
    # Rebuild the working list: the new target first, then the
    # remaining lines from the heap block. The count is on top
    # of the stack, the block under it.
    pop %rcx                      # rcx = rest count
    pop %r13                      # r13 = rest block
    lea cur_items(%rip), %rax
    mov %r14, (%rax)
    xor %rbx, %rbx                # rbx = rest index
.Lrun_restore:
    cmp %rcx, %rbx
    jae .Lrun_restored
    mov (%r13,%rbx,8), %rax
    lea cur_items(%rip), %rdx
    lea 1(%rbx), %rsi
    mov %rax, (%rdx,%rsi,8)
    inc %rbx
    jmp .Lrun_restore
.Lrun_restored:
    mov %rcx, %rax
    inc %rax
    mov %rax, cur_count(%rip)
.Lrun_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# hex_val: the value of one hex digit, or -1 when it is not one.
# In: rdi = the byte. Out: rax = 0..15, or -1.
hex_val:
    cmp $'0', %rdi
    jb .Lhv_no
    cmp $'9', %rdi
    jbe .Lhv_digit
    cmp $'a', %rdi
    jb .Lhv_upper
    cmp $'f', %rdi
    ja .Lhv_no
    mov %rdi, %rax
    sub $'a', %rax
    add $10, %rax
    ret
.Lhv_upper:
    cmp $'A', %rdi
    jb .Lhv_no
    cmp $'F', %rdi
    ja .Lhv_no
    mov %rdi, %rax
    sub $'A', %rax
    add $10, %rax
    ret
.Lhv_digit:
    mov %rdi, %rax
    sub $'0', %rax
    ret
.Lhv_no:
    mov $-1, %rax
    ret

# url_decode: decode a URL piece: '+' becomes a space (only when
# asked), '%XY' becomes the byte XY, anything else is copied as it
# is. A '%' that is not followed by two hex digits is copied as it
# is. In: rdi = source, rsi = source length, rdx = destination,
# rcx = 1 to turn '+' into a space, 0 to keep it, r8 = most bytes
# to write. The output is capped: a longer piece is cut short at
# the cap, but the whole input is still read, so the caller goes
# on correctly. Without the cap a long query value or form body
# overwrote the small buffers it was decoded into and killed the
# server. Out: rax = length written.
url_decode:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15                # r15 = decode '+'?
    xor %rbx, %rbx                # rbx = position in the source
    xor %r10, %r10                # r10 = length written
.Lud_loop:
    cmp %r13, %rbx
    jae .Lud_done
    movzbq (%r12,%rbx,1), %rcx
    cmp $'+', %rcx
    jne .Lud_not_plus
    test %r15, %r15
    je .Lud_copy
    cmp %r8, %r10                 # at the cap: skip the write
    jae .Lud_plus_skip
    movb $' ', (%r14,%r10,1)
    inc %r10
.Lud_plus_skip:
    inc %rbx
    jmp .Lud_loop
.Lud_not_plus:
    cmp $'%', %rcx
    jne .Lud_copy
    # Need two more bytes, both hex digits.
    mov %r13, %rcx
    sub %rbx, %rcx
    cmp $3, %rcx
    jb .Lud_copy
    movzbq 1(%r12,%rbx,1), %rdi
    push %r10
    push %rbx
    call hex_val
    pop %rbx
    pop %r10
    cmp $-1, %rax
    je .Lud_copy
    mov %rax, %rcx                # high nibble
    movzbq 2(%r12,%rbx,1), %rdi
    push %rcx
    push %r10
    push %rbx
    call hex_val
    pop %rbx
    pop %r10
    pop %rcx
    cmp $-1, %rax
    je .Lud_copy
    shl $4, %rcx
    or %rax, %rcx
    cmp %r8, %r10                 # at the cap: skip the write
    jae .Lud_hex_skip
    mov %cl, (%r14,%r10,1)
    inc %r10
.Lud_hex_skip:
    add $3, %rbx
    jmp .Lud_loop
.Lud_copy:
    movzbq (%r12,%rbx,1), %rcx
    cmp %r8, %r10                 # at the cap: skip the write
    jae .Lud_copy_skip
    mov %cl, (%r14,%r10,1)
    inc %r10
.Lud_copy_skip:
    inc %rbx
    jmp .Lud_loop
.Lud_done:
    mov %r10, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# make_words_value: make a value from a text: one word is a word
# value, several words are a list of word values (history "words").
# In: rdi = text pointer, rsi = text length. Out: rax = the value.
make_words_value:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    mov %r12, %rdi
    mov %r13, %rsi
    call split_words              # fills w_ptr/w_len/w_count
    mov w_count(%rip), %rax
    cmp $1, %rax
    je .Lmwv_one
    cmp $0, %rax
    je .Lmwv_empty
    # Several words: build a list of word values.
    mov %rax, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbx                # rbx = items array
    mov w_count(%rip), %r13       # r13 = count
    xor %r12, %r12                # r12 = index
.Lmwv_loop:
    cmp %r13, %r12
    jae .Lmwv_build
    lea w_ptr(%rip), %rax
    mov (%rax,%r12,8), %rdi
    lea w_len(%rip), %rax
    mov (%rax,%r12,8), %rsi
    lea hist_word(%rip), %rdx
    push %rbx
    push %r12
    push %r13
    call value_new_word
    pop %r13
    pop %r12
    pop %rbx
    mov %rax, (%rbx,%r12,8)
    inc %r12
    jmp .Lmwv_loop
.Lmwv_build:
    mov %rbx, %rdi
    mov %r13, %rsi
    lea hist_words(%rip), %rdx
    call value_new_list
    jmp .Lmwv_done
.Lmwv_one:
    lea w_ptr(%rip), %rax
    mov (%rax), %rdi
    lea w_len(%rip), %rax
    mov (%rax), %rsi
    lea hist_word(%rip), %rdx
    call value_new_word
    jmp .Lmwv_done
.Lmwv_empty:
    lea scratch1(%rip), %rdi
    movb $0, (%rdi)
    xor %rsi, %rsi
    lea hist_word(%rip), %rdx
    call value_new_word
.Lmwv_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# parse_fields: read "key=value&key=value" pairs and add one item
# per pair to the working list: a "key value" item (a list of word
# values, the same shape as a dealer record), or just the key when
# there is no value. In: rdi = text pointer, rsi = text length.
# The text is the raw query string or form body: it is split on
# '&' first, then on the first '=', and only then is each key and
# value URL-decoded, so a '&' or '=' inside a value stays put.
parse_fields:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = text
    mov %rsi, %r13                # r13 = text length
    xor %rbx, %rbx                # rbx = position
.Lpf_next:
    cmp %r13, %rbx
    jae .Lpf_done
    # Find the next '&' from here, or the end of the text.
    mov %r12, %rdi
    mov %r13, %rsi
    mov $'&', %rdx
    mov %rbx, %rcx
    call find_char
    cmp $-1, %rax
    je .Lpf_no_amp
    mov %rax, %r14                # r14 = end of this part
    jmp .Lpf_have_end
.Lpf_no_amp:
    mov %r13, %r14
.Lpf_have_end:
    # An empty part (two '&' in a row, or a trailing one) is skipped.
    cmp %rbx, %r14
    je .Lpf_advance
    # Find the first '=' inside this part, if there is one.
    mov %r12, %rdi
    mov %r14, %rsi                # search only up to the part's end
    mov $'=', %rdx
    mov %rbx, %rcx                # start at the part's start
    call find_char
    cmp $-1, %rax
    je .Lpf_no_eq
    mov %rax, %r15                # r15 = position of '='
    # key = [rbx, r15), value = [r15+1, r14). Decode both.
    lea (%r12,%rbx,1), %rdi
    mov %r15, %rsi
    sub %rbx, %rsi
    lea field_key_buf(%rip), %rdx
    mov $1, %rcx                  # '+' becomes a space
    mov lim_field(%rip), %r8           # the key is capped at the field-size limit
    call url_decode
    mov %rax, field_key_len(%rip)
    lea (%r12,%r15,1), %rax
    lea 1(%rax), %rdi
    mov %r14, %rsi
    sub %r15, %rsi
    dec %rsi
    lea field_val_buf(%rip), %rdx
    mov $1, %rcx
    mov lim_field(%rip), %r8           # the value is capped at the field-size limit
    call url_decode
    mov %rax, field_val_len(%rip)
    jmp .Lpf_build
.Lpf_no_eq:
    # No '=': the whole part is the key, the value is empty.
    lea (%r12,%rbx,1), %rdi
    mov %r14, %rsi
    sub %rbx, %rsi
    lea field_key_buf(%rip), %rdx
    mov $1, %rcx
    mov lim_field(%rip), %r8           # the key is capped at the field-size limit
    call url_decode
    mov %rax, field_key_len(%rip)
    movq $0, field_val_len(%rip)
.Lpf_build:
    # field_buf = key, then " " + value when the value is not empty.
    lea field_buf(%rip), %rdi
    lea field_key_buf(%rip), %rsi
    mov field_key_len(%rip), %rdx
    call memcpy
    mov field_key_len(%rip), %rax # rax = length so far
    cmpq $0, field_val_len(%rip)
    je .Lpf_make
    lea field_buf(%rip), %rdi
    movb $' ', (%rdi,%rax,1)
    inc %rax
    lea (%rdi,%rax,1), %rdi
    lea field_val_buf(%rip), %rsi
    mov field_val_len(%rip), %rdx
    # memcpy uses rax as its byte scratch, so the running length
    # in rax must be saved across the copy.
    push %rax
    call memcpy
    pop %rax
    add field_val_len(%rip), %rax
.Lpf_make:
    lea field_buf(%rip), %rdi
    mov %rax, %rsi
    push %rbx
    push %r14
    call make_words_value
    pop %r14
    pop %rbx
    # Append the item to the working list, when there is room.
    mov cur_count(%rip), %rcx
    cmp $MAX_LIST, %rcx
    jae .Lpf_advance
    lea cur_items(%rip), %rdx
    mov %rax, (%rdx,%rcx,8)
    incq cur_count(%rip)
.Lpf_advance:
    mov %r14, %rbx
    cmp %r13, %rbx
    jae .Lpf_done
    inc %rbx
    jmp .Lpf_next
.Lpf_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# find_header_ci: find a header by name, ignoring case, in the
# request headers. In: rdi = name pointer (lowercase, without the
# colon), rsi = name length. Out: rax = pointer to the value in
# req_buf, rdx = the value's length (up to the end of the line),
# or rax = 0 when the header is not there.
find_header_ci:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    # Copy the headers into scratch2, lowercased, so the search is
    # case-insensitive. Only the first 8192 bytes are searched: the
    # headers that matter are near the top.
    mov req_head_len(%rip), %rax
    cmp $SCRATCH_SIZE, %rax
    jbe .Lfh_len_ok
    mov $SCRATCH_SIZE, %rax
.Lfh_len_ok:
    mov %rax, %r14                # r14 = bytes to search
    lea req_buf(%rip), %rsi
    lea scratch2(%rip), %rdi
    mov %rax, %rdx
    call memcpy
    lea scratch2(%rip), %rdi
    mov %r14, %rsi
    call str_lower
    # Build the search string in scratch1: the name, then ':'.
    lea scratch1(%rip), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    call memcpy
    lea scratch1(%rip), %rax
    movb $':', (%rax,%r13,1)
    # Find it in the lowercased headers.
    lea scratch2(%rip), %rdi
    mov %r14, %rsi
    lea scratch1(%rip), %rdx
    mov %r13, %rcx
    inc %rcx                      # the name plus the colon
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lfh_no
    mov %rax, %r15                # r15 = position of the header
    # The value starts after the name and colon, in the original
    # (not lowercased) headers. Skip spaces and tabs.
    lea req_buf(%rip), %rax
    add %r15, %rax
    add %r13, %rax
    inc %rax                      # past the colon
    mov %rax, %r12                # r12 = value start
    mov req_head_len(%rip), %rbx
    lea req_buf(%rip), %rax
    mov %r12, %rcx
    sub %rax, %rcx                # rcx = offset of the value start
    mov %rcx, %r15                # r15 = value start offset
.Lfh_skip:
    cmp %rbx, %rcx
    jae .Lfh_end
    movzbq (%r12), %rax
    cmp $' ', %rax
    je .Lfh_skip_next
    cmp $9, %rax
    je .Lfh_skip_next
    jmp .Lfh_scan
.Lfh_skip_next:
    inc %r12
    inc %rcx
    mov %rcx, %r15
    jmp .Lfh_skip
.Lfh_scan:
    cmp %rbx, %rcx
    jae .Lfh_end
    lea req_buf(%rip), %rax
    movzbq (%rax,%rcx,1), %rax
    cmp $13, %rax
    je .Lfh_end
    cmp $10, %rax
    je .Lfh_end
    inc %rcx
    jmp .Lfh_scan
.Lfh_end:
    mov %rcx, %rax
    sub %r15, %rax                # rax = value length
    mov %rax, %rdx
    mov %r12, %rax                # rax = value pointer
    jmp .Lfh_done
.Lfh_no:
    xor %rax, %rax
    xor %rdx, %rdx
.Lfh_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# req_headers_complete: have the headers arrived? Out: rax = 1 when
# the blank line ending the headers is there (req_head_len is set to
# just past it), 0 when not.
req_headers_complete:
    lea req_buf(%rip), %rdi
    mov req_len(%rip), %rsi
    lea .Lrh_crlf2(%rip), %rdx
    mov $4, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    jne .Lrh_found4
    lea req_buf(%rip), %rdi
    mov req_len(%rip), %rsi
    lea .Lrh_lf2(%rip), %rdx
    mov $2, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lrh_no
    add $2, %rax
    mov %rax, req_head_len(%rip)
    mov $1, %rax
    ret
.Lrh_found4:
    add $4, %rax
    mov %rax, req_head_len(%rip)
    mov $1, %rax
    ret
.Lrh_no:
    xor %rax, %rax
    ret
    .section .rodata
.Lrh_crlf2:
    .ascii "\r\n\r\n"
.Lrh_lf2:
    .ascii "\n\n"
    .section .text

# req_body_needed: how many more body bytes are wanted? The headers
# promise a length (Content-Length); the body so far is what arrived
# past the headers. Out: rax = bytes still wanted (0 when the body
# is complete, or when there is no body).
req_body_needed:
    push %rbx
    push %r12
    lea str_content_length_name(%rip), %rdi
    mov $14, %rsi                 # "content-length" is 14 bytes
    call find_header_ci           # rax = value pointer, rdx = length
    test %rax, %rax
    je .Lbn_none                  # no such header: no body
    # Skip spaces, then read the digits.
    mov %rax, %r12                # r12 = value pointer
    mov %rdx, %rbx                # rbx = value length
    xor %rcx, %rcx                # rcx = position
.Lbn_skip:
    cmp %rbx, %rcx
    jae .Lbn_none
    movzbq (%r12,%rcx,1), %rax
    cmp $' ', %rax
    je .Lbn_next
    cmp $9, %rax
    je .Lbn_next
    jmp .Lbn_digits
.Lbn_next:
    inc %rcx
    jmp .Lbn_skip
.Lbn_digits:
    xor %rax, %rax                # rax = the promised length
.Lbn_digit_loop:
    cmp %rbx, %rcx
    jae .Lbn_have
    movzbq (%r12,%rcx,1), %rdx
    cmp $'0', %rdx
    jb .Lbn_have
    cmp $'9', %rdx
    ja .Lbn_have
    imul $10, %rax
    sub $'0', %rdx
    add %rdx, %rax
    inc %rcx
    jmp .Lbn_digit_loop
.Lbn_have:
    # The body so far is req_len - req_head_len.
    mov req_len(%rip), %rdx
    sub req_head_len(%rip), %rdx
    sub %rdx, %rax                # rax = still wanted
    cmp $0, %rax
    jge .Lbn_done
    xor %rax, %rax
    jmp .Lbn_done
.Lbn_none:
    xor %rax, %rax
.Lbn_done:
    pop %r12
    pop %rbx
    ret

# parse_request: turn the bytes in req_buf into the working list:
# [method, path, key value, ...]. The method and the path come from
# the request line; the fields come from the query string, and from
# a form body when the method is POST. Out: rax = 0 when the request
# parsed, -1 when it is malformed (no method or no target).
parse_request:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # The request line ends at the first newline.
    lea req_buf(%rip), %r12       # r12 = request text
    mov %r12, %rdi
    mov req_len(%rip), %rsi
    mov $10, %rdx
    xor %rcx, %rcx
    call find_char
    cmp $-1, %rax
    je .Lpr_bad
    mov %rax, %r14                # r14 = request line length (up to '\n')
    test %r14, %r14
    je .Lpr_bad
    cmpb $13, -1(%r12,%r14,1)     # a trailing '\r'?
    jne .Lpr_line
    dec %r14
    test %r14, %r14
    je .Lpr_bad
.Lpr_line:
    # Split the request line into words.
    mov %r12, %rdi
    mov %r14, %rsi
    call split_words
    cmp $2, %rax
    jb .Lpr_bad                   # fewer than two words: no target
    # The working list starts empty; the request items are added.
    movq $0, cur_count(%rip)
    # Add the method as a word value.
    lea w_ptr(%rip), %rax
    mov (%rax), %rdi
    lea w_len(%rip), %rax
    mov (%rax), %rsi
    lea hist_word(%rip), %rdx
    call value_new_word
    lea cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
    # The target is the second word: split it at '?', decode the path.
    lea w_ptr(%rip), %rax
    mov 8(%rax), %r12             # r12 = target pointer
    lea w_len(%rip), %rax
    mov 8(%rax), %r13             # r13 = target length
    mov %r12, %rdi
    mov %r13, %rsi
    mov $'?', %rdx
    xor %rcx, %rcx
    call find_char
    cmp $-1, %rax
    je .Lpr_no_query
    mov %rax, %r14                # r14 = position of '?'
    # path = target[0..r14), decoded without '+'.
    mov %r12, %rdi
    mov %r14, %rsi
    lea req_path_buf(%rip), %rdx
    xor %rcx, %rcx                # '+' stays a plus in a path
    mov lim_field(%rip), %r8           # the path is capped at the field-size limit
    call url_decode
    mov %rax, %r15                # r15 = decoded path length
    lea req_path_buf(%rip), %rdi
    mov %r15, %rsi
    lea hist_word(%rip), %rdx
    call value_new_word
    lea cur_items(%rip), %rcx
    mov %rax, 8(%rcx)
    movq $2, cur_count(%rip)
    # query = target[r14+1..end). Parse its fields.
    lea (%r12,%r14,1), %rax
    lea 1(%rax), %rdi
    mov %r13, %rsi
    sub %r14, %rsi
    dec %rsi
    call parse_fields
    jmp .Lpr_body
.Lpr_no_query:
    # The whole target is the path.
    mov %r12, %rdi
    mov %r13, %rsi
    lea req_path_buf(%rip), %rdx
    xor %rcx, %rcx
    mov lim_field(%rip), %r8           # the path is capped at the field-size limit
    call url_decode
    mov %rax, %r15
    lea req_path_buf(%rip), %rdi
    mov %r15, %rsi
    lea hist_word(%rip), %rdx
    call value_new_word
    lea cur_items(%rip), %rcx
    mov %rax, 8(%rcx)
    movq $2, cur_count(%rip)
.Lpr_body:
    # A POST form body is read the same way as a query string, but
    # only when the body is a form (or says nothing about its type).
    # The method is the first item of the list.
    lea cur_items(%rip), %rax
    mov (%rax), %rax
    mov V_TEXT(%rax), %rdi
    call strlen
    mov %rax, %rsi
    lea str_post(%rip), %rdx
    mov $4, %rcx
    call memeq
    test %rax, %rax
    je .Lpr_done                  # not POST: no body fields
    # Is there a body?
    mov req_len(%rip), %rax
    sub req_head_len(%rip), %rax
    cmp $0, %rax
    jle .Lpr_done
    # What does the Content-Type say?
    lea str_content_type_name(%rip), %rdi
    mov $12, %rsi                 # "content-type" is 12 bytes
    call find_header_ci
    test %rax, %rax
    je .Lpr_parse_body            # no header: assume a form
    # Lowercase the value (up to 256 bytes) and look for the form type.
    mov %rax, %r12
    mov %rdx, %r13
    cmp $256, %r13
    jbe .Lpr_ct_len
    mov $256, %r13
.Lpr_ct_len:
    lea scratch1(%rip), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    call memcpy
    lea scratch1(%rip), %rdi
    mov %r13, %rsi
    call str_lower
    lea scratch1(%rip), %rdi
    mov %r13, %rsi
    lea str_form_type(%rip), %rdx
    mov $33, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lpr_done                  # not a form: leave the body alone
.Lpr_parse_body:
    lea req_buf(%rip), %rax
    add req_head_len(%rip), %rax
    mov %rax, %rdi
    mov req_len(%rip), %rsi
    sub req_head_len(%rip), %rsi
    call parse_fields
.Lpr_done:
    xor %rax, %rax
    jmp .Lpr_out
.Lpr_bad:
    mov $-1, %rax
.Lpr_out:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# insert_peer_ip: put the visitor's IP into the working list, as the
# third item: [method, path, ip 1.2.3.4, key value, ...]. The address
# is the real peer address from accept(), never a header the visitor
# can forge. It goes right after the path, before the fields, so the
# report pipeline (which splits the flattened request at the field
# names and drops everything before the first field) is unchanged:
# the ip words land in the dropped head part, never in a field value.
# The item counts toward the list cap like any other item: when the
# list is already full it is left out. The text is "ip " plus at most
# 15 dotted digits, far inside the field-size limit. Only IPv4 is
# formatted: the listener is IPv4-only, so the peer always is; any
# other family leaves the list without an ip item.
insert_peer_ip:
    push %rbx
    push %r12
    push %r13
    push %r14
    # Only an IPv4 peer has a dotted address.
    movzwq peer_addr(%rip), %rax
    cmp $AF_INET, %rax
    jne .Lipi_done
    # Build "ip " + dotted quad in peer_ip_buf.
    lea peer_ip_buf(%rip), %r12       # r12 = write position
    movb $'i', (%r12)
    movb $'p', 1(%r12)
    movb $' ', 2(%r12)
    lea 3(%r12), %r12
    xor %rbx, %rbx                # rbx = byte index 0..3
.Lipi_byte:
    cmp $4, %rbx
    jae .Lipi_make
    # The bytes are in network order, which is the order they print.
    lea peer_addr+4(%rip), %rax
    movzbq (%rax,%rbx,1), %rdi
    lea num_buf(%rip), %rsi
    push %rbx
    push %r12
    call int_to_str               # rax = digits, rdx = length
    pop %r12
    pop %rbx
    mov %r12, %rdi                # dest = write position
    mov %rax, %rsi                # src = digits
    push %rbx
    push %r12
    call memcpy                   # rdx (the length) survives
    pop %r12
    pop %rbx
    add %rdx, %r12                # advance past the digits
    cmp $3, %rbx
    jae .Lipi_next
    movb $'.', (%r12)
    inc %r12
.Lipi_next:
    inc %rbx
    jmp .Lipi_byte
.Lipi_make:
    # The length of the text, then the value.
    lea peer_ip_buf(%rip), %rax
    mov %r12, %rdx
    sub %rax, %rdx                # rdx = length
    mov %rdx, peer_ip_len(%rip)
    lea peer_ip_buf(%rip), %rdi
    mov %rdx, %rsi
    call make_words_value         # rax = the ip item
    # The list cap counts this item like any other: full means out.
    mov cur_count(%rip), %rcx
    cmp $2, %rcx
    jb .Lipi_done
    cmp $MAX_LIST, %rcx
    jae .Lipi_done
    push %rax                     # keep the value across the shift
    # Shift items 2..count-1 one place right, from the end down.
    mov cur_count(%rip), %rcx
.Lipi_shift:
    cmp $2, %rcx
    jbe .Lipi_shift_done
    lea cur_items(%rip), %rdx
    mov -8(%rdx,%rcx,8), %rax     # item rcx-1
    mov %rax, (%rdx,%rcx,8)       # to slot rcx
    dec %rcx
    jmp .Lipi_shift
.Lipi_shift_done:
    pop %rax
    lea cur_items(%rip), %rdx
    mov %rax, 16(%rdx)            # slot 2
    incq cur_count(%rip)
.Lipi_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# accept_request: wait for a visitor, read their request, and make it
# the working list. In: rdi = timeout in milliseconds, or -1 to wait
# forever. Out: rax = 0 when a request is ready (the working list is
# the request and conn_fd is open), 1 when no visitor arrived in time,
# 2 when it failed (neither is set and the message is printed, and
# the connection is closed).
accept_request:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r15                # r15 = timeout
    movq $-1, conn_fd(%rip)       # no visitor yet
    # poll the listening socket for a visitor.
    lea poll_item(%rip), %rax
    mov server_fd(%rip), %rcx
    mov %ecx, (%rax)              # fd
    movw $POLLIN, 4(%rax)         # events
    movw $0, 6(%rax)              # revents
    lea poll_item(%rip), %rdi
    mov $1, %rsi
    mov %r15, %rdx
    mov $SYS_POLL, %rax
    syscall
    cmp $0, %rax
    je .Lac_timeout               # 0: no visitor in time
    jl .Lac_accept_fail           # error: cannot accept
    # accept the visitor, keeping the peer address: the request
    # list carries the visitor's real IP, from the connection,
    # never from a header the visitor can forge.
    mov server_fd(%rip), %rdi
    movq $16, peer_addr_len(%rip)
    lea peer_addr(%rip), %rsi
    lea peer_addr_len(%rip), %rdx
    mov $SYS_ACCEPT, %rax
    syscall
    cmp $0, %rax
    jl .Lac_accept_fail
    mov %rax, conn_fd(%rip)
    # The request has lim_req_time seconds from here to arrive in full.
    call now_sec
    add lim_req_time(%rip), %rax
    mov %rax, req_deadline(%rip)
    # Read the request into req_buf, until the headers are complete
    # and the body the headers promise has arrived, or the buffer
    # fills, or the visitor goes quiet (5 seconds) or goes away.
    movq $0, req_len(%rip)
    movq $0, req_head_len(%rip)
.Lac_read_loop:
    mov req_len(%rip), %rax
    cmp lim_req_size(%rip), %rax
    jae .Lac_buf_full             # full: over the cap, or exactly at it
    # Ten seconds from accept is all a request gets: a visitor
    # that dribbles one byte at a time must not hold the server.
    call now_sec
    cmp req_deadline(%rip), %rax
    jae .Lac_too_slow
    # poll the connection for 5 seconds before each read.
    lea poll_item(%rip), %rax
    mov conn_fd(%rip), %rcx
    mov %ecx, (%rax)
    movw $POLLIN, 4(%rax)
    movw $0, 6(%rax)
    lea poll_item(%rip), %rdi
    mov $1, %rsi
    # Wait at most five seconds for the next bytes, or the
    # request-time limit when it is shorter, so a tight limit
    # really closes the connection in time: the deadline is only
    # checked when the poll comes back.
    mov lim_req_time(%rip), %rax
    imul $1000, %rax
    cmp $5000, %rax
    jbe .Lac_poll_set
    mov $5000, %rax
.Lac_poll_set:
    mov %rax, %rdx
    mov $SYS_POLL, %rax
    syscall
    cmp $0, %rax
    jg .Lac_do_read                # bytes waiting: read them
    # The poll timed out, or errored: past the deadline the
    # visitor was too slow, so cut it off with the slow message;
    # otherwise take what has arrived so far.
    call now_sec
    cmp req_deadline(%rip), %rax
    jae .Lac_too_slow
    jmp .Lac_have_request
.Lac_do_read:
    # read what is there.
    mov conn_fd(%rip), %rdi
    lea req_buf(%rip), %rax
    add req_len(%rip), %rax
    mov %rax, %rsi
    mov lim_req_size(%rip), %rdx
    sub req_len(%rip), %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Lac_have_request         # closed or error: take what we have
    add %rax, req_len(%rip)
    # Are the headers complete? Look for the blank line.
    call req_headers_complete
    test %rax, %rax
    je .Lac_read_loop             # not yet: keep reading
    # The headers are complete. Is the body complete?
    call req_body_needed
    test %rax, %rax
    je .Lac_have_request
    jmp .Lac_read_loop
.Lac_buf_full:
    # The buffer is full, so the request is at least the
    # request-size limit bytes. Headers alone filling it, or a body
    # promise that has not all arrived, means it is over the cap.
    call req_headers_complete
    test %rax, %rax
    je .Lac_too_big
    call req_body_needed
    test %rax, %rax
    jne .Lac_too_big
    # No Content-Length, or the promised body is all here: the
    # request may be exactly at the cap. Peek for one more byte:
    # poll briefly, and if a byte is already waiting, there is
    # more request than the cap allows.
    lea poll_item(%rip), %rax
    mov conn_fd(%rip), %rcx
    mov %ecx, (%rax)
    movw $POLLIN, 4(%rax)
    movw $0, 6(%rax)
    lea poll_item(%rip), %rdi
    mov $1, %rsi
    mov $100, %rdx
    mov $SYS_POLL, %rax
    syscall
    cmp $0, %rax
    jle .Lac_have_request         # quiet: exactly at the cap, answer it
    mov conn_fd(%rip), %rdi
    lea req_probe(%rip), %rsi
    mov $1, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Lac_have_request         # closed: exactly at the cap, answer it
    jmp .Lac_too_big
.Lac_too_big:
    # Answer 413 with the fixed page, close, and carry on serving.
    cmpq $-1, conn_fd(%rip)
    je .Lac_big_msg
    lea str_413_response(%rip), %rdi
    call strlen                    # rax = length of the fixed answer
    mov %rax, %rdx
    mov conn_fd(%rip), %rdi
    lea str_413_response(%rip), %rsi
    call write_all
    mov conn_fd(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, conn_fd(%rip)
.Lac_big_msg:
    call set_last_answer_neither
    lea msg_request_too_big(%rip), %rsi
    call print_cstr
    call print_newline
    mov $2, %rax
    jmp .Lac_done
.Lac_have_request:
    # Parse the request into the working list.
    call parse_request
    test %rax, %rax
    jne .Lac_malformed
    # Then put the visitor's IP in, as the third item.
    call insert_peer_ip
    xor %rax, %rax                # 0: a request is ready
    jmp .Lac_done
.Lac_timeout:
    mov $1, %rax
    jmp .Lac_done
.Lac_accept_fail:
    call set_last_answer_neither
    lea msg_no_accept(%rip), %rsi
    call print_cstr
    call print_newline
    mov $2, %rax
    jmp .Lac_done
.Lac_malformed:
    # Close the connection: a malformed request gets no answer.
    mov conn_fd(%rip), %rdi
    cmp $-1, %rdi
    je .Lac_malformed_msg
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, conn_fd(%rip)
.Lac_malformed_msg:
    call set_last_answer_neither
    lea msg_no_request(%rip), %rsi
    call print_cstr
    call print_newline
    mov $2, %rax
    jmp .Lac_done
.Lac_too_slow:
    # Close the connection: a visitor that never finishes its
    # request gets no answer, and the server moves on.
    mov conn_fd(%rip), %rdi
    cmp $-1, %rdi
    je .Lac_slow_msg
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, conn_fd(%rip)
.Lac_slow_msg:
    call set_last_answer_neither
    lea msg_slow_visitor(%rip), %rsi
    call print_cstr
    call print_newline
    mov $2, %rax
.Lac_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# find_route: find the transformation linked to a path, qualified
# "route". In: rdi = path pointer, rsi = path length.
# Out: rax = the transformation name (a null-terminated string), or
# 0 when no link names a route for this path.
find_route:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12                # r12 = path
    mov %rsi, %r13                # r13 = path length
    xor %rbx, %rbx                # rbx = link index
.Lfr_loop:
    cmp link_count(%rip), %rbx
    jae .Lfr_no
    lea links_from(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    call strlen
    mov %rax, %rsi
    lea links_from(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    mov %r12, %rdx
    mov %r13, %rcx
    call memeq
    test %rax, %rax
    je .Lfr_next
    lea links_qual(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    call strlen
    mov %rax, %rsi
    lea links_qual(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea str_route(%rip), %rdx
    mov $5, %rcx
    call memeq
    test %rax, %rax
    je .Lfr_next
    lea links_to(%rip), %rax
    mov (%rax,%rbx,8), %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lfr_next:
    inc %rbx
    jmp .Lfr_loop
.Lfr_no:
    xor %rax, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret

# route_file_exists: does the route's .t file exist in the program's
# directory? In: rdi = name pointer (null-terminated), rsi = length.
# Out: rax = 1 when it exists, 0 when not. The name gets ".t" added
# when it does not end with ".t", the same as Read does.
route_file_exists:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12
    mov %rsi, %r13
    # Does it end with ".t"?
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_dot_t(%rip), %rdx
    mov $2, %rcx
    call ends_with
    test %rax, %rax
    jne .Lrfe_have_name
    lea scratch1(%rip), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    call memcpy
    lea scratch1(%rip), %rax
    movb $'.', (%rax,%r13,1)
    movb $'t', 1(%rax,%r13,1)
    movb $0, 2(%rax,%r13,1)
    lea scratch1(%rip), %r12
    add $2, %r13
.Lrfe_have_name:
    # Build path_buf = prog_dir + "/" + name.
    lea path_buf(%rip), %rdi
    lea prog_dir(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    call memcpy
    lea path_buf(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $'/', (%rax,%rcx,1)
    inc %rcx
    lea (%rax,%rcx,1), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    # memcpy uses rcx as its counter, so the offset in rcx must be
    # saved across the copy.
    push %rcx
    call memcpy
    pop %rcx
    lea path_buf(%rip), %rax
    add %rcx, %rax
    add %r13, %rax
    movb $0, (%rax)
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lrfe_no
    mov %rax, %r14
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov $1, %rax
    jmp .Lrfe_done
.Lrfe_no:
    xor %rax, %rax
.Lrfe_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# resp_put: append bytes to the response buffer.
# In: rdi = pointer, rsi = length. Uses resp_pos. The caller keeps
# the response within RESP_BUF_SIZE: the body is capped at MAX_BODY
# and the header is under 512 bytes, so it always fits.
resp_put:
    push %rbx
    push %r12
    mov %rdi, %rbx
    mov %rsi, %r12
    mov resp_pos(%rip), %rax
    lea resp_buf(%rip), %rdi
    add %rax, %rdi                # rdi = destination
    mov %rbx, %rsi                # rsi = source
    mov %r12, %rdx                # rdx = length
    call memcpy
    add %r12, resp_pos(%rip)
    pop %r12
    pop %rbx
    ret

# resp_put_cstr: append a null-terminated string to the response.
# In: rdi = pointer.
resp_put_cstr:
    push %rdi
    call strlen
    mov %rax, %rsi
    pop %rdi
    call resp_put
    ret

# resp_put_num: append a number as decimal text to the response.
# In: rdi = the number.
resp_put_num:
    lea num_buf(%rip), %rsi
    call int_to_str               # rax = pointer, rdx = length
    mov %rax, %rdi
    mov %rdx, %rsi
    call resp_put
    ret

# send_response: send the working list as an HTTP response on the
# accepted connection. The status comes from http_status (200, 400,
# or 404). The body is the list's text: the items' texts joined with
# single spaces, the way a list reads. The headers are fixed and
# carry no Date, so the bytes are the same every time.
# Out: rax = 0 when the page went out, -1 on error (neither is set
# and the message is printed).
send_response:
    push %rbx
    push %r12
    push %r13
    push %r14
    # Build the body into body_buf.
    xor %rbx, %rbx                # rbx = body length
    xor %r12, %r12                # r12 = item index
.Lsn_body_loop:
    cmp cur_count(%rip), %r12
    jae .Lsn_body_done
    cmp $MAX_BODY, %rbx
    jae .Lsn_too_big              # the page is too big for the buffer
    test %r12, %r12
    je .Lsn_no_space
    # A space between items, when there is room for it.
    mov $BODY_BUF_SIZE, %rax
    sub %rbx, %rax
    cmp $2, %rax
    jb .Lsn_too_big
    lea body_buf(%rip), %rax
    movb $' ', (%rax,%rbx,1)
    inc %rbx
.Lsn_no_space:
    lea cur_items(%rip), %rax
    mov (%rax,%r12,8), %rdi
    lea body_buf(%rip), %rax
    add %rbx, %rax
    mov %rax, %rsi
    mov $BODY_BUF_SIZE, %rdx
    sub %rbx, %rdx
    push %rbx
    push %r12
    call value_text
    pop %r12
    pop %rbx
    add %rax, %rbx
    inc %r12
    jmp .Lsn_body_loop
.Lsn_body_done:
    mov %rbx, %r13                # r13 = body length
    # Build the response in resp_buf: the header, then the body.
    movq $0, resp_pos(%rip)
    lea str_http_11(%rip), %rdi
    call resp_put_cstr
    cmpq $200, http_status(%rip)
    je .Lsn_200
    cmpq $400, http_status(%rip)
    je .Lsn_400
    lea str_404(%rip), %rdi
    call resp_put_cstr
    jmp .Lsn_status_done
.Lsn_400:
    lea str_400(%rip), %rdi
    call resp_put_cstr
    jmp .Lsn_status_done
.Lsn_200:
    lea str_200(%rip), %rdi
    call resp_put_cstr
.Lsn_status_done:
    lea str_crlf(%rip), %rdi
    call resp_put_cstr
    lea str_content_type(%rip), %rdi
    call resp_put_cstr
    lea str_crlf(%rip), %rdi
    call resp_put_cstr
    lea str_content_length(%rip), %rdi
    call resp_put_cstr
    mov %r13, %rdi
    call resp_put_num
    lea str_crlf(%rip), %rdi
    call resp_put_cstr
    lea str_connection_close(%rip), %rdi
    call resp_put_cstr
    lea str_crlf2(%rip), %rdi
    call resp_put_cstr
    # Then the body.
    lea body_buf(%rip), %rdi
    mov %r13, %rsi
    call resp_put
    # Send it all, or fail when there is no visitor at all.
    cmpq $-1, conn_fd(%rip)
    je .Lsn_no_conn
    mov conn_fd(%rip), %rdi
    lea resp_buf(%rip), %rsi
    mov resp_pos(%rip), %rdx
    call write_all
    cmp $0, %rax
    jne .Lsn_write_fail
    xor %rax, %rax
    jmp .Lsn_done
.Lsn_too_big:
    call set_last_answer_neither
    lea msg_page_too_big(%rip), %rsi
    call print_cstr
    call print_newline
    mov $-1, %rax
    jmp .Lsn_done
.Lsn_no_conn:
    call set_last_answer_neither
    lea msg_no_write(%rip), %rsi
    call print_cstr
    call print_newline
    mov $-1, %rax
    jmp .Lsn_done
.Lsn_write_fail:
    call set_last_answer_neither
    lea msg_no_write(%rip), %rsi
    call print_cstr
    call print_newline
    mov $-1, %rax
.Lsn_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# read_t_file: read a .t file and run its commands.
# In: rdi = file name pointer, rsi = file name length.
# The name gets ".t" added when it does not end with ".t".
# The file is read from the program's directory. When it does not
# exist, nothing happens. The file is read into a fresh heap buffer
# (up to 64 KB), so a nested Read does not clobber it.
read_t_file:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    # Does it end with ".t"?
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_dot_t(%rip), %rdx
    mov $2, %rcx
    call ends_with
    test %rax, %rax
    jne .Lrt_have_name
    # No ".t": append it, using scratch1 for the longer name.
    lea scratch1(%rip), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    call memcpy
    lea scratch1(%rip), %rax
    movb $'.', (%rax,%r13,1)
    movb $'t', 1(%rax,%r13,1)
    movb $0, 2(%rax,%r13,1)
    lea scratch1(%rip), %r12
    add $2, %r13
.Lrt_have_name:
    # Build path_buf = prog_dir + "/" + name.
    lea path_buf(%rip), %rdi
    lea prog_dir(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    call memcpy
    lea path_buf(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $'/', (%rax,%rcx,1)
    inc %rcx
    lea (%rax,%rcx,1), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    # memcpy uses rcx as its counter, so the offset in rcx must be
    # saved across the copy.
    push %rcx
    call memcpy
    pop %rcx
    lea path_buf(%rip), %rax
    add %rcx, %rax
    add %r13, %rax
    movb $0, (%rax)
    # Open the file.
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lrt_done                  # no such file: nothing happens
    mov %rax, %r14                # r14 = file handle
    # Read it into a fresh heap buffer (64 KB).
    mov $65536, %rdi
    call alloc
    mov %rax, %rbx                # rbx = buffer
    mov %r14, %rdi
    mov %rbx, %rsi
    mov $65536, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Lrt_close                # empty or error
    mov %rax, %r12                # r12 = bytes read
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # Run the text.
    mov %rbx, %rdi
    mov %r12, %rsi
    call run_program
    jmp .Lrt_done
.Lrt_close:
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lrt_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

cmd_read_fn:
    # Read a .t file (a saved transformation) and do its commands.
    cmpq $0, d_nwords(%rip)
    je .Lrd_done
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    call read_t_file
.Lrd_done:
    ret

# ------------------------------------------------------------------
# Questions.
# ------------------------------------------------------------------

# ask: answer a question. In: rdi = text (the line without '?'),
# rsi = length. The first word decides: which, what, where, how,
# ymd, year, month, day, or anything else shows the whole list.
ask:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12
    mov %rsi, %r13
    call trim
    mov %rax, %r12
    mov %rdx, %r13
    test %r13, %r13
    je .Lask_done
    mov %r12, %rdi
    mov %r13, %rsi
    call split_words
    cmp $0, %rax
    je .Lask_done
    # Lowercase the first word into cmd_buf for comparing.
    lea w_ptr(%rip), %rax
    mov (%rax), %rdi
    lea w_len(%rip), %rax
    mov (%rax), %rsi
    lea cmd_buf(%rip), %rdx
    call lower_copy
    lea cmd_buf(%rip), %rdi
    lea str_which(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lask_which
    lea cmd_buf(%rip), %rdi
    lea str_what(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lask_show
    lea cmd_buf(%rip), %rdi
    lea str_where(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lask_where
    lea cmd_buf(%rip), %rdi
    lea str_how(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lask_how
    lea cmd_buf(%rip), %rdi
    lea str_ymd(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lask_ymd
    lea cmd_buf(%rip), %rdi
    lea str_year(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lask_year
    lea cmd_buf(%rip), %rdi
    lea str_month(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lask_month
    lea cmd_buf(%rip), %rdi
    lea str_day(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lask_day
    # Any other question shows the whole list.
.Lask_show:
    call show_current
    jmp .Lask_done
.Lask_which:
    # Which red? gives the items that contain a found word.
    call ask_found_words
    call ask_show_matches
    jmp .Lask_done
.Lask_how:
    # How many red? counts the items that contain a found word.
    call ask_found_words
    call ask_count_matches
    jmp .Lask_done
.Lask_where:
    # Where? gives each value's history, one per line.
    mov cur_count(%rip), %r14
    test %r14, %r14
    je .Lask_where_empty
    xor %rbx, %rbx
.Lask_where_loop:
    cmp %r14, %rbx
    jae .Lask_done
    lea cur_items(%rip), %rax
    mov (%rax,%rbx,8), %r12
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text
    lea scratch1(%rip), %rsi
    call print_cstr
    lea str_colon_space(%rip), %rsi
    call print_cstr
    mov V_HIST(%r12), %rsi
    call print_cstr
    call print_newline
    inc %rbx
    jmp .Lask_where_loop
.Lask_where_empty:
    call print_newline
    jmp .Lask_done
.Lask_ymd:
    call ask_date
    test %rax, %rax
    je .Lask_neither
    mov date_year(%rip), %rdi
    call print_4digit
    mov $'-', %rdi
    call print_char
    mov date_month(%rip), %rdi
    call print_2digit
    mov $'-', %rdi
    call print_char
    mov date_day(%rip), %rdi
    call print_2digit
    call print_newline
    jmp .Lask_done
.Lask_year:
    call ask_date
    test %rax, %rax
    je .Lask_neither
    mov date_year(%rip), %rdi
    call print_int
    call print_newline
    jmp .Lask_done
.Lask_month:
    call ask_date
    test %rax, %rax
    je .Lask_neither
    mov date_month(%rip), %rdi
    call print_int
    call print_newline
    jmp .Lask_done
.Lask_day:
    call ask_date
    test %rax, %rax
    je .Lask_neither
    mov date_day(%rip), %rdi
    call print_int
    call print_newline
    jmp .Lask_done
.Lask_neither:
    lea str_neither(%rip), %rsi
    call print_cstr
    call print_newline
.Lask_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# ask_found_words: from the question's words (in w_ptr/w_len,
# word 0 is the question word), keep the ones found in the list.
# Fills d_found_ptr/d_found_len/d_nfound.
ask_found_words:
    push %rbx
    push %r12
    xor %r12, %r12                # r12 = found count
    mov w_count(%rip), %rbx
    mov $1, %rcx                  # start at word 1
.Lafw_loop:
    cmp %rbx, %rcx
    jae .Lafw_done
    lea w_ptr(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    lea w_len(%rip), %rax
    mov (%rax,%rcx,8), %rsi
    push %rbx
    push %rcx
    push %r12
    call word_in_list
    pop %r12
    pop %rcx
    pop %rbx
    test %rax, %rax
    je .Lafw_next
    lea w_ptr(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    lea d_found_ptr(%rip), %rax
    mov %rdi, (%rax,%r12,8)
    lea w_len(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    lea d_found_len(%rip), %rax
    mov %rdi, (%rax,%r12,8)
    inc %r12
.Lafw_next:
    inc %rcx
    jmp .Lafw_loop
.Lafw_done:
    mov %r12, d_nfound(%rip)
    pop %r12
    pop %rbx
    ret

# ask_show_matches: print the items that contain any found word,
# as a list. Uses d_found_ptr/d_found_len/d_nfound.
ask_show_matches:
    push %rbx
    push %r14
    mov $'[', %rdi
    call print_char
    mov cur_count(%rip), %rbx
    xor %r14, %r14                # r14 = index
    xor %rcx, %rcx                # rcx = printed so far (for separators)
.Lasm_loop:
    cmp %rbx, %r14
    jae .Lasm_close
    lea cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    push %rbx
    push %rcx
    push %r14
    call ask_item_matches
    pop %r14
    pop %rcx
    pop %rbx
    test %rax, %rax
    je .Lasm_next
    test %rcx, %rcx
    je .Lasm_no_sep
    mov $',', %rdi
    call print_char
    mov $' ', %rdi
    call print_char
.Lasm_no_sep:
    lea cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    call show_value
    inc %rcx
.Lasm_next:
    inc %r14
    jmp .Lasm_loop
.Lasm_close:
    mov $']', %rdi
    call print_char
    call print_newline
    pop %r14
    pop %rbx
    ret

# ask_item_matches: does this value contain any found word?
# In: rdi = value. Out: rax = 1/0.
ask_item_matches:
    push %rbx
    push %r12
    mov %rdi, %r12
    mov d_nfound(%rip), %rbx
    xor %rcx, %rcx
.Laim_loop:
    cmp %rbx, %rcx
    jae .Laim_no
    lea d_found_ptr(%rip), %rax
    mov (%rax,%rcx,8), %rsi
    lea d_found_len(%rip), %rax
    mov (%rax,%rcx,8), %rdx
    mov %r12, %rdi
    push %rbx
    push %rcx
    push %r12
    call value_has_word
    pop %r12
    pop %rcx
    pop %rbx
    test %rax, %rax
    jne .Laim_yes
    inc %rcx
    jmp .Laim_loop
.Laim_no:
    xor %rax, %rax
    pop %r12
    pop %rbx
    ret
.Laim_yes:
    mov $1, %rax
    pop %r12
    pop %rbx
    ret

# ask_count_matches: print how many items contain any found word.
ask_count_matches:
    push %rbx
    push %r14
    mov cur_count(%rip), %rbx
    xor %r14, %r14                # r14 = count
    xor %rcx, %rcx                # rcx = index
.Lacm_loop:
    cmp %rbx, %rcx
    jae .Lacm_done
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    push %rbx
    push %rcx
    push %r14
    call ask_item_matches
    pop %r14
    pop %rcx
    pop %rbx
    test %rax, %rax
    je .Lacm_next
    inc %r14
.Lacm_next:
    inc %rcx
    jmp .Lacm_loop
.Lacm_done:
    mov %r14, %rdi
    call print_int
    call print_newline
    # The count is also the last answer, so Take answer can use it.
    mov %r14, %rdi
    call set_last_answer_int
    pop %r14
    pop %rbx
    ret

# ask_date: work out the date of the first value's time link.
# Out: rax = 1 when there is a first value, 0 when the list is
# empty. Sets date_year, date_month, date_day.
ask_date:
    mov cur_count(%rip), %rax
    test %rax, %rax
    je .Lad_empty
    lea cur_items(%rip), %rax
    mov (%rax), %rax
    mov V_MADE(%rax), %rdi
    # Days since the epoch: seconds / 86400.
    mov %rdi, %rax
    xor %rdx, %rdx
    mov $86400, %rcx
    div %rcx
    mov %rax, %rdi
    call civil_from_days
    mov $1, %rax
    ret
.Lad_empty:
    xor %rax, %rax
    ret

# math_op, math_a_int, math_a_float, math_b_int, math_b_float,
# math_a_dbl, math_b_dbl: the operator and operands for ask_math,
# kept in globals so no stack juggling is needed.
    .section .bss
    .align 8
math_op:
    .skip 8
math_a_int:
    .skip 8
math_a_float:
    .skip 8
math_b_int:
    .skip 8
math_b_float:
    .skip 8
math_a_dbl:
    .skip 8
math_b_dbl:
    .skip 8
    .section .text

# ask_math: an arithmetic or comparison question.
# In: rdi = expression pointer, rsi = expression length.
# The expression is "number op number": 1+7, 8>6, 10/3.
# Numbers are non-negative, with an optional decimal point.
# Prints the answer, or "I do not understand: <expr>=?" when the
# expression does not match.
ask_math:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = expression
    mov %rsi, %r13                # r13 = expression length
    # Find the operator: the first operator character.
    xor %rbx, %rbx                # rbx = position
.Lam_scan:
    cmp %r13, %rbx
    jae .Lam_no_understand
    movzbq (%r12,%rbx,1), %rax
    cmp $'+', %rax
    je .Lam_found_op
    cmp $'-', %rax
    je .Lam_found_op
    cmp $'*', %rax
    je .Lam_found_op
    cmp $'/', %rax
    je .Lam_found_op
    cmp $'%', %rax
    je .Lam_found_op
    cmp $'>', %rax
    je .Lam_found_op
    cmp $'<', %rax
    je .Lam_found_op
    cmp $'=', %rax
    je .Lam_found_op
    cmp $'!', %rax
    je .Lam_found_op
    inc %rbx
    jmp .Lam_scan
.Lam_found_op:
    # rbx = operator position. Work out the operator code and length.
    # Codes: 0=+, 1=-, 2=*, 3=/, 4=%, 5=>, 6=<, 7=>=, 8=<=, 9== or =,
    # 10=!=. The code and length go in math_op and a stack slot.
    movzbq (%r12,%rbx,1), %rax
    cmp $'+', %rax
    je .Lam_op_add
    cmp $'-', %rax
    je .Lam_op_sub
    cmp $'*', %rax
    je .Lam_op_mul
    cmp $'/', %rax
    je .Lam_op_div
    cmp $'%', %rax
    je .Lam_op_mod
    cmp $'>', %rax
    je .Lam_op_gt
    cmp $'<', %rax
    je .Lam_op_lt
    cmp $'=', %rax
    je .Lam_op_eq
    cmp $'!', %rax
    je .Lam_op_ne
    jmp .Lam_no_understand
.Lam_op_add:
    movq $0, math_op(%rip)
    mov $1, %r15
    jmp .Lam_have_op
.Lam_op_sub:
    movq $1, math_op(%rip)
    mov $1, %r15
    jmp .Lam_have_op
.Lam_op_mul:
    movq $2, math_op(%rip)
    mov $1, %r15
    jmp .Lam_have_op
.Lam_op_div:
    movq $3, math_op(%rip)
    mov $1, %r15
    jmp .Lam_have_op
.Lam_op_mod:
    movq $4, math_op(%rip)
    mov $1, %r15
    jmp .Lam_have_op
.Lam_op_gt:
    lea 1(%rbx), %rax
    cmp %r13, %rax
    jae .Lam_gt_only
    cmpb $'=', 1(%r12,%rbx,1)
    jne .Lam_gt_only
    movq $7, math_op(%rip)
    mov $2, %r15
    jmp .Lam_have_op
.Lam_gt_only:
    movq $5, math_op(%rip)
    mov $1, %r15
    jmp .Lam_have_op
.Lam_op_lt:
    lea 1(%rbx), %rax
    cmp %r13, %rax
    jae .Lam_lt_only
    cmpb $'=', 1(%r12,%rbx,1)
    jne .Lam_lt_only
    movq $8, math_op(%rip)
    mov $2, %r15
    jmp .Lam_have_op
.Lam_lt_only:
    movq $6, math_op(%rip)
    mov $1, %r15
    jmp .Lam_have_op
.Lam_op_eq:
    lea 1(%rbx), %rax
    cmp %r13, %rax
    jae .Lam_eq_only
    cmpb $'=', 1(%r12,%rbx,1)
    jne .Lam_eq_only
    movq $9, math_op(%rip)
    mov $2, %r15
    jmp .Lam_have_op
.Lam_eq_only:
    movq $9, math_op(%rip)
    mov $1, %r15
    jmp .Lam_have_op
.Lam_op_ne:
    lea 1(%rbx), %rax
    cmp %r13, %rax
    jae .Lam_no_understand
    cmpb $'=', 1(%r12,%rbx,1)
    jne .Lam_no_understand
    movq $10, math_op(%rip)
    mov $2, %r15
    jmp .Lam_have_op
.Lam_have_op:
    # Left number: expr[0..rbx), trimmed.
    mov %r12, %rdi
    mov %rbx, %rsi
    push %rbx
    push %r15
    call trim
    pop %r15
    pop %rbx
    mov %rax, %rdi
    mov %rdx, %rsi
    test %rsi, %rsi
    je .Lam_no_understand
    push %rbx
    push %r15
    call parse_math_num
    pop %r15
    pop %rbx
    cmp $-1, %rdx
    je .Lam_no_understand
    mov %rax, math_a_int(%rip)
    mov %rdx, math_a_float(%rip)
    movsd %xmm0, math_a_dbl(%rip)
    # Right number: expr[rbx+r15..end), trimmed.
    lea (%r12,%rbx,1), %rax
    add %r15, %rax
    mov %rax, %rdi
    mov %r13, %rsi
    sub %rbx, %rsi
    sub %r15, %rsi
    push %rbx
    push %r15
    call trim
    pop %r15
    pop %rbx
    mov %rax, %rdi
    mov %rdx, %rsi
    test %rsi, %rsi
    je .Lam_no_understand
    push %rbx
    push %r15
    call parse_math_num
    pop %r15
    pop %rbx
    cmp $-1, %rdx
    je .Lam_no_understand
    mov %rax, math_b_int(%rip)
    mov %rdx, math_b_float(%rip)
    movsd %xmm0, math_b_dbl(%rip)
    # Dispatch on the operator code.
    mov math_op(%rip), %rax
    cmp $0, %rax
    je .Lam_do_add
    cmp $1, %rax
    je .Lam_do_sub
    cmp $2, %rax
    je .Lam_do_mul
    cmp $3, %rax
    je .Lam_do_div
    cmp $4, %rax
    je .Lam_do_mod
    # Comparisons: 5=>, 6=<, 7=>=, 8=<=, 9== or =, 10=!=.
    jmp .Lam_do_cmp
.Lam_do_add:
    cmpq $0, math_a_float(%rip)
    jne .Lam_add_float
    cmpq $0, math_b_float(%rip)
    jne .Lam_add_float
    mov math_a_int(%rip), %rax
    add math_b_int(%rip), %rax
    push %rax
    mov %rax, %rdi
    call print_int
    call print_newline
    pop %rdi
    call set_last_answer_int
    jmp .Lam_done
.Lam_add_float:
    movsd math_a_dbl(%rip), %xmm0
    addsd math_b_dbl(%rip), %xmm0
    sub $16, %rsp
    movsd %xmm0, (%rsp)
    call print_double
    call print_newline
    movsd (%rsp), %xmm0
    add $16, %rsp
    call set_last_answer_dbl
    jmp .Lam_done
.Lam_do_sub:
    cmpq $0, math_a_float(%rip)
    jne .Lam_sub_float
    cmpq $0, math_b_float(%rip)
    jne .Lam_sub_float
    mov math_a_int(%rip), %rax
    sub math_b_int(%rip), %rax
    push %rax
    mov %rax, %rdi
    call print_int
    call print_newline
    pop %rdi
    call set_last_answer_int
    jmp .Lam_done
.Lam_sub_float:
    movsd math_a_dbl(%rip), %xmm0
    subsd math_b_dbl(%rip), %xmm0
    sub $16, %rsp
    movsd %xmm0, (%rsp)
    call print_double
    call print_newline
    movsd (%rsp), %xmm0
    add $16, %rsp
    call set_last_answer_dbl
    jmp .Lam_done
.Lam_do_mul:
    cmpq $0, math_a_float(%rip)
    jne .Lam_mul_float
    cmpq $0, math_b_float(%rip)
    jne .Lam_mul_float
    mov math_a_int(%rip), %rax
    imul math_b_int(%rip), %rax
    push %rax
    mov %rax, %rdi
    call print_int
    call print_newline
    pop %rdi
    call set_last_answer_int
    jmp .Lam_done
.Lam_mul_float:
    movsd math_a_dbl(%rip), %xmm0
    mulsd math_b_dbl(%rip), %xmm0
    sub $16, %rsp
    movsd %xmm0, (%rsp)
    call print_double
    call print_newline
    movsd (%rsp), %xmm0
    add $16, %rsp
    call set_last_answer_dbl
    jmp .Lam_done
.Lam_do_div:
    # Float division; division by zero gives 0.
    movsd math_b_dbl(%rip), %xmm1
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    je .Lam_div_zero
    movsd math_a_dbl(%rip), %xmm0
    divsd %xmm1, %xmm0
    sub $16, %rsp
    movsd %xmm0, (%rsp)
    call print_double
    call print_newline
    movsd (%rsp), %xmm0
    add $16, %rsp
    call set_last_answer_dbl
    jmp .Lam_done
.Lam_div_zero:
    xor %rdi, %rdi
    push %rdi
    call print_int
    call print_newline
    pop %rdi
    call set_last_answer_int
    jmp .Lam_done
.Lam_do_mod:
    cmpq $0, math_a_float(%rip)
    jne .Lam_mod_float
    cmpq $0, math_b_float(%rip)
    jne .Lam_mod_float
    mov math_b_int(%rip), %rax
    test %rax, %rax
    je .Lam_mod_zero
    mov math_a_int(%rip), %rax
    xor %rdx, %rdx
    mov math_b_int(%rip), %rcx
    div %rcx
    push %rdx
    mov %rdx, %rdi
    call print_int
    call print_newline
    pop %rdi
    call set_last_answer_int
    jmp .Lam_done
.Lam_mod_zero:
    xor %rdi, %rdi
    push %rdi
    call print_int
    call print_newline
    pop %rdi
    call set_last_answer_int
    jmp .Lam_done
.Lam_mod_float:
    # Float modulo: a - floor(a/b) * b. Division by zero gives 0.
    movsd math_b_dbl(%rip), %xmm1
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    je .Lam_mod_zero
    movsd math_a_dbl(%rip), %xmm0
    divsd %xmm1, %xmm0            # xmm0 = a / b
    call math_floor               # xmm0 = floor(a / b)
    mulsd %xmm1, %xmm0            # floor(a/b) * b
    movsd math_a_dbl(%rip), %xmm1
    subsd %xmm0, %xmm1            # xmm1 = a - floor(a/b)*b
    movsd %xmm1, %xmm0
    sub $16, %rsp
    movsd %xmm0, (%rsp)
    call print_double
    call print_newline
    movsd (%rsp), %xmm0
    add $16, %rsp
    call set_last_answer_dbl
    jmp .Lam_done
.Lam_do_cmp:
    # Compare the doubles; print true or false.
    movsd math_a_dbl(%rip), %xmm0
    movsd math_b_dbl(%rip), %xmm1
    mov math_op(%rip), %rax
    cmp $5, %rax
    je .Lam_cmp_gt
    cmp $6, %rax
    je .Lam_cmp_lt
    cmp $7, %rax
    je .Lam_cmp_ge
    cmp $8, %rax
    je .Lam_cmp_le
    cmp $9, %rax
    je .Lam_cmp_eq
    # 10: !=
    comisd %xmm1, %xmm0
    jne .Lam_print_true
    jmp .Lam_print_false
.Lam_cmp_gt:
    comisd %xmm1, %xmm0
    ja .Lam_print_true
    jmp .Lam_print_false
.Lam_cmp_lt:
    comisd %xmm1, %xmm0
    jb .Lam_print_true
    jmp .Lam_print_false
.Lam_cmp_ge:
    comisd %xmm1, %xmm0
    jae .Lam_print_true
    jmp .Lam_print_false
.Lam_cmp_le:
    comisd %xmm1, %xmm0
    jbe .Lam_print_true
    jmp .Lam_print_false
.Lam_cmp_eq:
    comisd %xmm1, %xmm0
    je .Lam_print_true
    jmp .Lam_print_false
.Lam_print_true:
    lea str_true(%rip), %rsi
    call print_cstr
    call print_newline
    # The answer is also the last answer, so Take answer can use it.
    lea str_true(%rip), %rdi
    mov $4, %rsi
    lea hist_logic(%rip), %rdx
    call value_new_word
    mov %rax, last_ans(%rip)
    jmp .Lam_done
.Lam_print_false:
    lea str_false(%rip), %rsi
    call print_cstr
    call print_newline
    lea str_false(%rip), %rdi
    mov $5, %rsi
    lea hist_logic(%rip), %rdx
    call value_new_word
    mov %rax, last_ans(%rip)
    jmp .Lam_done
.Lam_no_understand:
    call set_last_answer_neither
    push %r12
    push %r13
    lea msg_no_understand(%rip), %rsi
    call print_cstr
    pop %r13
    pop %r12
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    lea str_eq_q(%rip), %rsi
    call print_cstr
    call print_newline
.Lam_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# math_floor: the floor of a double (the largest integer <= it).
# In: xmm0 = the value. Out: xmm0 = floor(value).
# Uses roundsd with the floor mode.
math_floor:
    roundsd $1, %xmm0, %xmm0
    ret

# print_double: print a double. Whole numbers print as integers;
# others print with a decimal point and up to 15 digits.
# In: xmm0 = the value.
print_double:
    push %rbx
    push %r12
    cvttsd2si %xmm0, %rax
    cvtsi2sd %rax, %xmm1
    comisd %xmm1, %xmm0
    je .Lpd_whole
    # Not whole: print the integer part, then '.', then digits.
    mov %rax, %r12                # r12 = integer part
    mov %rax, %rdi
    push %r12
    call print_int
    pop %r12
    cvtsi2sd %r12, %xmm1
    subsd %xmm1, %xmm0            # xmm0 = fractional part
    mov $'.', %rdi
    call print_char
    xor %rcx, %rcx                # rcx = digit count
    movsd dbl_ten(%rip), %xmm1    # xmm1 = 10.0
.Lpd_frac:
    cmp $15, %rcx
    jae .Lpd_frac_done
    mulsd %xmm1, %xmm0            # fraction *= 10
    cvttsd2si %xmm0, %rax         # rax = next digit
    add $'0', %rax
    push %rax
    push %rcx
    mov %rax, %rdi
    call print_char
    pop %rcx
    pop %rax
    sub $'0', %rax
    cvtsi2sd %rax, %xmm2
    subsd %xmm2, %xmm0            # fraction -= digit
    inc %rcx
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    je .Lpd_frac_done
    jmp .Lpd_frac
.Lpd_frac_done:
    pop %r12
    pop %rbx
    ret
.Lpd_whole:
    mov %rax, %rdi
    call print_int
    pop %r12
    pop %rbx
    ret

# parse_math_num: parse a non-negative number (digits, optional '.').
# In: rdi = pointer, rsi = length.
# Out: rax = integer value (whole part), rdx = 1 when it has a
# decimal point, 0 when it is a plain integer, -1 when not a number.
# xmm0 = the value as a double.
parse_math_num:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12
    mov %rsi, %r13
    xor %rbx, %rbx                # rbx = position
    xor %r14, %r14                # r14 = has decimal? 0/1
    xor %rax, %rax                # rax = integer part
    xorpd %xmm0, %xmm0            # xmm0 = double value
.Lpm_int:
    cmp %r13, %rbx
    jae .Lpm_done
    movzbq (%r12,%rbx,1), %rcx
    cmp $'.', %rcx
    je .Lpm_frac
    mov %rcx, %rdi
    push %rax
    push %rbx
    call is_digit
    mov %rax, %rcx              # rcx = is it a digit? (the byte is spent)
    pop %rbx
    pop %rax                    # restore the value built so far
    test %rcx, %rcx
    je .Lpm_bad
    movzbq (%r12,%rbx,1), %rcx
    sub $'0', %rcx
    imul $10, %rax
    add %rcx, %rax
    inc %rbx
    jmp .Lpm_int
.Lpm_frac:
    mov $1, %r14                  # has a decimal point
    inc %rbx
    cvtsi2sd %rax, %xmm0          # the integer part as a double
    mov $10, %rax
    cvtsi2sd %rax, %xmm1          # xmm1 = divisor (10, 100, ...)
.Lpm_frac_loop:
    cmp %r13, %rbx
    jae .Lpm_done
    movzbq (%r12,%rbx,1), %rcx
    mov %rcx, %rdi
    push %rax
    push %rbx
    call is_digit
    mov %rax, %rcx              # rcx = is it a digit? (the byte is spent)
    pop %rbx
    pop %rax
    test %rcx, %rcx
    je .Lpm_bad
    movzbq (%r12,%rbx,1), %rcx
    sub $'0', %rcx
    cvtsi2sd %rcx, %xmm2
    divsd %xmm1, %xmm2            # digit / divisor
    addsd %xmm2, %xmm0
    movsd dbl_ten(%rip), %xmm2
    mulsd %xmm2, %xmm1            # divisor *= 10
    inc %rbx
    jmp .Lpm_frac_loop
.Lpm_done:
    test %r14, %r14
    jne .Lpm_have_double
    cvtsi2sd %rax, %xmm0          # no decimal point: convert the integer
.Lpm_have_double:
    mov %r14, %rdx                # rdx = has decimal? 0/1
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lpm_bad:
    mov $-1, %rdx
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .rodata
    .align 8
dbl_ten:
    .double 10.0
    .section .text

# run_loop: a Loop line (filled in later).
# loop_inner_ptr/len: the inner line of a Loop, trimmed.
# loop_cond_ptr/len: the condition of an until Loop, trimmed.
# loop_line_ptr/len: the whole Loop line, for the error message.
    .section .bss
    .align 8
loop_inner_ptr:
    .skip 8
loop_inner_len:
    .skip 8
loop_cond_ptr:
    .skip 8
loop_cond_len:
    .skip 8
loop_line_ptr:
    .skip 8
loop_line_len:
    .skip 8
    .section .text

# run_loop: a Loop line: Loop(inner)*N, or
# Loop(inner) until condition is value.
# In: rdi = line pointer, rsi = line length.
run_loop:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = line
    mov %rsi, %r13                # r13 = line length
    mov %r12, loop_line_ptr(%rip)
    mov %r13, loop_line_len(%rip)
    # Find the last ')' in the line (the inner is greedy, like
    # the Python regular expression).
    mov %r13, %rbx
    dec %rbx
.Llp_last_paren:
    cmp $0, %rbx
    jl .Llp_bad
    cmpb $')', (%r12,%rbx,1)
    je .Llp_got_paren
    dec %rbx
    jmp .Llp_last_paren
.Llp_got_paren:
    mov %rbx, %r14                # r14 = position of the last ')'
    # inner = trim(line[5..r14]).
    lea 5(%r12), %rdi
    mov %r14, %rsi
    sub $5, %rsi
    call trim
    mov %rax, loop_inner_ptr(%rip)
    mov %rdx, loop_inner_len(%rip)
    # after = trim(line[r14+1..end]).
    lea (%r12,%r14,1), %rax
    lea 1(%rax), %rdi
    mov %r13, %rsi
    sub %r14, %rsi
    dec %rsi
    call trim
    # (rax = after pointer, rdx = after length.)
    mov %rax, %rbx
    mov %rdx, %rcx
    test %rcx, %rcx
    je .Llp_bad
    # Does after start with '*'?
    cmpb $'*', (%rbx)
    je .Llp_times
    # Does after start with "until" (either case)?
    mov %rbx, %rdi
    mov %rcx, %rsi
    lea str_until(%rip), %rdx
    mov $5, %rcx
    call starts_with_ci
    test %rax, %rax
    je .Llp_bad
    # The next character must be a space.
    mov %rbx, %rdi
    # (after length: recompute it; starts_with_ci may have used rcx.
    # The after length is in the earlier rcx, but starts_with_ci
    # clobbers rcx. Recompute after = trim(line[r14+1..end]).)
    lea (%r12,%r14,1), %rax
    lea 1(%rax), %rdi
    mov %r13, %rsi
    sub %r14, %rsi
    dec %rsi
    call trim
    mov %rax, %rbx
    mov %rdx, %rcx
    cmp $5, %rcx
    jbe .Llp_bad
    movzbq 5(%rbx), %rax
    mov %rax, %rdi
    call is_space
    test %rax, %rax
    je .Llp_bad
    # rest = trim(after[6..end]).
    lea 6(%rbx), %rdi
    mov %rcx, %rsi
    sub $6, %rsi
    call trim
    # (rax = rest pointer, rdx = rest length.)
    mov %rax, %r15
    mov %rdx, %r14
    # Lowercase a copy of rest into scratch2, then find " is ".
    # memcpy(dest, src, len): dest is scratch2, src is rest.
    lea scratch2(%rip), %rdi
    mov %rax, %rsi
    # (rdx already holds the rest length.)
    push %rsi
    push %r15
    push %r14
    call memcpy
    pop %r14
    pop %r15
    pop %rsi
    lea scratch2(%rip), %rdi
    mov %r14, %rsi                # rsi = rest length for str_lower
    call str_lower
    lea scratch2(%rip), %rdi
    mov %r14, %rsi
    lea str_is_sp(%rip), %rdx
    mov $4, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Llp_bad
    mov %rax, %rbx                # rbx = position of " is "
    # cond = trim(rest[0..rbx]).
    mov %r15, %rdi
    mov %rbx, %rsi
    call trim
    mov %rax, loop_cond_ptr(%rip)
    mov %rdx, loop_cond_len(%rip)
    # value = trim(rest[rbx+4..end]), lowercased into if_value.
    lea (%r15,%rbx,1), %rax
    lea 4(%rax), %rdi
    mov %r14, %rsi
    sub %rbx, %rsi
    sub $4, %rsi
    call trim
    # (rax = value pointer, rdx = value length.)
    lea if_value(%rip), %rdi
    mov %rax, %rsi
    push %rdx
    call memcpy
    pop %rdx
    mov %rdx, if_value_len(%rip)
    lea if_value(%rip), %rdi
    mov %rdx, %rsi
    call str_lower
    # Save this Loop's parsed state on the stack. A Loop or If
    # line run inside this one would overwrite the globals below,
    # so the loop reads its state from here, not from the globals.
    # Frame: 0 inner pointer, 8 inner length, 16 condition pointer,
    # 24 condition length, 32 expected-value length, 40 the
    # expected-value bytes (64).
    sub $112, %rsp
    mov loop_inner_ptr(%rip), %rax
    mov %rax, 0(%rsp)
    mov loop_inner_len(%rip), %rax
    mov %rax, 8(%rsp)
    mov loop_cond_ptr(%rip), %rax
    mov %rax, 16(%rsp)
    mov loop_cond_len(%rip), %rax
    mov %rax, 24(%rsp)
    mov if_value_len(%rip), %rax
    mov %rax, 32(%rsp)
    lea 40(%rsp), %rdi
    lea if_value(%rip), %rsi
    mov $64, %rdx
    call memcpy
    # Run up to 1000 times, breaking when the condition equals
    # the value. Check BEFORE each run, like the Python code.
    xor %rbx, %rbx                # rbx = times run
.Llp_until_loop:
    cmp $1000, %rbx
    jae .Llp_teardown
    mov 16(%rsp), %rdi
    mov 24(%rsp), %rsi
    call condition_value          # rax = pointer, rdx = length
    mov %rax, %rdi
    mov %rdx, %rsi
    lea 40(%rsp), %rdx
    mov 32(%rsp), %rcx
    call memeq
    test %rax, %rax
    jne .Llp_teardown             # equal: stop
    mov 0(%rsp), %rdi
    mov 8(%rsp), %rsi
    call run_line
    inc %rbx
    jmp .Llp_until_loop
.Llp_times:
    # after starts with '*': N = atoi(trim(after[1:])).
    lea 1(%rbx), %rdi
    mov %rcx, %rsi
    dec %rsi
    call trim
    mov %rax, %rdi
    mov %rdx, %rsi
    call atoi_word
    cmp $0, %rax
    jl .Llp_bad
    mov %rax, %r14                # r14 = N
    # Save this Loop's parsed state on the stack, as above: the
    # inner line run inside this one would overwrite loop_inner.
    sub $112, %rsp
    mov loop_inner_ptr(%rip), %rax
    mov %rax, 0(%rsp)
    mov loop_inner_len(%rip), %rax
    mov %rax, 8(%rsp)
    mov loop_cond_ptr(%rip), %rax
    mov %rax, 16(%rsp)
    mov loop_cond_len(%rip), %rax
    mov %rax, 24(%rsp)
    mov if_value_len(%rip), %rax
    mov %rax, 32(%rsp)
    lea 40(%rsp), %rdi
    lea if_value(%rip), %rsi
    mov $64, %rdx
    call memcpy
    xor %rbx, %rbx                # rbx = times run
.Llp_times_loop:
    cmp %r14, %rbx
    jae .Llp_teardown
    mov 0(%rsp), %rdi
    mov 8(%rsp), %rsi
    call run_line
    inc %rbx
    jmp .Llp_times_loop
.Llp_bad:
    # Print "I do not understand the loop: <line>".
    call set_last_answer_neither
    lea msg_no_understand_loop(%rip), %rsi
    call print_cstr
    mov loop_line_ptr(%rip), %rsi
    mov loop_line_len(%rip), %rdx
    call print_str
    call print_newline
    jmp .Llp_done
.Llp_teardown:
    add $112, %rsp
    jmp .Llp_done
.Llp_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .rodata
str_until:
    .asciz "until"
str_is_sp:
    .asciz " is "
    .section .text

# run_if: an If line (filled in later).
# int_to_str: write a number as decimal text into a buffer.
# In: rdi = the number, rsi = buffer (at least 24 bytes).
# Out: rax = pointer to the text, rdx = length. Null-terminated.
int_to_str:
    push %rbx
    push %r12
    lea 23(%rsi), %rbx            # build the digits backwards
    movb $0, (%rbx)
    mov %rdi, %r12
    test %r12, %r12
    jns .Lits_nonneg
    neg %r12
.Lits_nonneg:
    mov %r12, %rax
.Lits_loop:
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    add $'0', %dl
    dec %rbx
    mov %dl, (%rbx)
    test %rax, %rax
    jne .Lits_loop
    test %rdi, %rdi
    jns .Lits_done
    dec %rbx
    movb $'-', (%rbx)
.Lits_done:
    mov %rbx, %rax
    lea 23(%rsi), %rdx
    sub %rbx, %rdx                # rdx = length
    pop %r12
    pop %rbx
    ret

# find_char: find a byte in a text, starting at a position.
# In: rdi = text pointer, rsi = text length, rdx = the byte,
# rcx = start position. Out: rax = position, or -1.
find_char:
    mov %rcx, %rax
.Lfc_loop:
    cmp %rsi, %rax
    jae .Lfc_no
    cmpb %dl, (%rdi,%rax,1)
    je .Lfc_found
    inc %rax
    jmp .Lfc_loop
.Lfc_found:
    ret
.Lfc_no:
    mov $-1, %rax
    ret

# condition_value: the value of a condition word.
# In: rdi = condition pointer, rsi = condition length.
# Out: rax = pointer to the value string, rdx = its length.
# A logic value as itself; "count" as the number of items;
# otherwise "true" when the word is found, "false" when not.
condition_value:
    push %rbx
    push %r12
    push %r13
    # Lowercase the condition into scratch2.
    mov %rdi, %r12
    mov %rsi, %r13
    lea scratch2(%rip), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    call memcpy
    lea scratch2(%rip), %rdi
    mov %r13, %rsi
    call str_lower
    # Is it a logic value?
    lea scratch2(%rip), %rdi
    mov %r13, %rsi
    call is_logic_word
    test %rax, %rax
    jne .Lcv_logic
    # Is it "count"?
    lea scratch2(%rip), %rdi
    mov %r13, %rsi
    lea str_count(%rip), %rdx
    mov $5, %rcx
    call memeq
    test %rax, %rax
    jne .Lcv_count
    # Is the word found in the list?
    lea scratch2(%rip), %rdi
    mov %r13, %rsi
    call word_in_list
    test %rax, %rax
    jne .Lcv_true
    lea str_false(%rip), %rax
    mov $5, %rdx
    jmp .Lcv_done
.Lcv_logic:
    lea scratch2(%rip), %rax
    mov %r13, %rdx
    jmp .Lcv_done
.Lcv_count:
    mov cur_count(%rip), %rdi
    lea num_buf(%rip), %rsi
    call int_to_str               # rax = pointer, rdx = length
    jmp .Lcv_done
.Lcv_true:
    lea str_true(%rip), %rax
    mov $4, %rdx
.Lcv_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# if_value: the expected value in an If line, lowercased, in a buffer.
    .section .bss
    .align 8
if_value:
    .skip 64
if_value_len:
    .skip 8
    .section .text

# run_if: an If line: If condition = value, transformation, or
# If condition, transformation (value defaults to true). When the
# condition equals the value, run the transformation (or read the
# .t file when it ends with .t).
# In: rdi = line pointer, rsi = line length.
run_if:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # rest = line[3:] (after "If "), trimmed.
    lea 3(%rdi), %r12
    mov %rsi, %r13
    sub $3, %r13
    # Save the expected value an outer Loop is waiting for: this
    # If overwrites if_value, and an outer Loop until reads it on
    # every check, so it must be put back before returning.
    # Frame: 0 the length, 8 the bytes (64).
    sub $80, %rsp
    mov if_value_len(%rip), %rax
    mov %rax, 0(%rsp)
    lea 8(%rsp), %rdi
    lea if_value(%rip), %rsi
    mov $64, %rdx
    call memcpy
    mov %r12, %rdi
    mov %r13, %rsi
    call trim
    mov %rax, %r12                # r12 = rest pointer
    mov %rdx, %r13                # r13 = rest length
    # Find the first '='.
    mov %r12, %rdi
    mov %r13, %rsi
    mov $'=', %rdx
    xor %rcx, %rcx
    call find_char
    cmp $-1, %rax
    je .Lrif_no_eq
    mov %rax, %r14                # r14 = position of '='
    # condition = trim(rest[0..r14]).
    # Find the first ',' after '='.
    mov %r12, %rdi
    mov %r13, %rsi
    mov $',', %rdx
    lea 1(%r14), %rcx
    call find_char
    cmp $-1, %rax
    je .Lrif_no_eq
    mov %rax, %r15                # r15 = position of ','
    # condition = trim(rest[0..r14]).
    mov %r12, %rdi
    mov %r14, %rsi
    push %r14
    push %r15
    call trim
    pop %r15
    pop %r14
    mov %rax, %rbx                # rbx = condition pointer
    mov %rdx, %rcx                # rcx = condition length
    # value = trim(rest[r14+1..r15]), lowercased into if_value.
    lea (%r12,%r14,1), %rax
    lea 1(%rax), %rdi
    mov %r15, %rsi
    sub %r14, %rsi
    dec %rsi
    push %rbx
    push %rcx
    call trim
    pop %rcx
    pop %rbx
    # (rax = value pointer, rdx = value length.) Copy to if_value.
    # memcpy(dest, src, len): dest is if_value, src is the value.
    # The condition (rbx/rcx) must survive the copy and the
    # lowercasing, which both use rcx, so save them around both.
    lea if_value(%rip), %rdi
    mov %rax, %rsi
    # (rdx already holds the value length.)
    push %rbx
    push %rcx
    push %rdx
    call memcpy
    pop %rdx
    mov %rdx, if_value_len(%rip)
    lea if_value(%rip), %rdi
    mov %rdx, %rsi
    call str_lower
    pop %rcx
    pop %rbx
    # transformation = trim(rest[r15+1..end]).
    lea (%r12,%r15,1), %rax
    lea 1(%rax), %rdi
    mov %r13, %rsi
    sub %r15, %rsi
    dec %rsi
    push %rbx
    push %rcx
    call trim
    pop %rcx
    pop %rbx
    # (rax = transformation pointer, rdx = length.)
    # Save the transformation pointer/length and the condition.
    push %rax
    push %rdx
    push %rbx
    push %rcx
    # Get the condition's value.
    mov %rbx, %rdi
    mov %rcx, %rsi
    call condition_value          # rax = pointer, rdx = length
    # Compare with the expected value.
    mov %rax, %rdi
    mov %rdx, %rsi
    lea if_value(%rip), %rdx
    mov if_value_len(%rip), %rcx
    call memeq
    mov %rax, %r14                # r14 = are they equal? (save it)
    pop %rcx
    pop %rbx
    pop %rdx
    pop %rax
    test %r14, %r14
    je .Lrif_done                 # not equal: do nothing
    # Equal: run the transformation.
    # (rax = transformation pointer, rdx = length.)
    mov %rax, %rdi
    mov %rdx, %rsi
    push %rdi
    push %rsi
    lea str_dot_t(%rip), %rdx
    mov $2, %rcx
    call ends_with
    pop %rsi
    pop %rdi
    test %rax, %rax
    jne .Lrif_read_file
    call run_line
    jmp .Lrif_done
.Lrif_read_file:
    # Read and run the .t file.
    call read_t_file
    jmp .Lrif_done
.Lrif_no_eq:
    # No '=': try "If condition, transformation" (value is true).
    mov %r12, %rdi
    mov %r13, %rsi
    mov $',', %rdx
    xor %rcx, %rcx
    call find_char
    cmp $-1, %rax
    je .Lrif_bad
    mov %rax, %r15                # r15 = position of ','
    # condition = trim(rest[0..r15]).
    mov %r12, %rdi
    mov %r15, %rsi
    call trim
    mov %rax, %rbx
    mov %rdx, %rcx
    # value defaults to "true".
    # value defaults to "true". The condition (rbx/rcx) must survive
    # the copy, which uses rcx, so save them around it.
    push %rbx
    push %rcx
    lea if_value(%rip), %rdi
    lea str_true(%rip), %rsi
    mov $4, %rdx
    call memcpy
    pop %rcx
    pop %rbx
    movq $4, if_value_len(%rip)
    # transformation = trim(rest[r15+1..end]).
    lea (%r12,%r15,1), %rax
    lea 1(%rax), %rdi
    mov %r13, %rsi
    sub %r15, %rsi
    dec %rsi
    push %rbx
    push %rcx
    call trim
    pop %rcx
    pop %rbx
    push %rax
    push %rdx
    push %rbx
    push %rcx
    mov %rbx, %rdi
    mov %rcx, %rsi
    call condition_value
    mov %rax, %rdi
    mov %rdx, %rsi
    lea if_value(%rip), %rdx
    mov if_value_len(%rip), %rcx
    call memeq
    mov %rax, %r14                # r14 = are they equal? (save it)
    pop %rcx
    pop %rbx
    pop %rdx
    pop %rax
    test %r14, %r14
    je .Lrif_done
    mov %rax, %rdi
    mov %rdx, %rsi
    push %rdi
    push %rsi
    lea str_dot_t(%rip), %rdx
    mov $2, %rcx
    call ends_with
    pop %rsi
    pop %rdi
    test %rax, %rax
    jne .Lrif_read_file
    call run_line
    jmp .Lrif_done
.Lrif_bad:
    # Print "I do not understand the if: <line>".
    call set_last_answer_neither
    lea msg_no_understand_if(%rip), %rsi
    call print_cstr
    # (r12/r13 are the rest; the full line is in the caller's rdi/rsi.
    # The caller saved them; print the rest instead is wrong.
    # Print the original line: it starts 3 before r12.)
    lea -3(%r12), %rsi
    mov %r13, %rdx
    add $3, %rdx
    call print_str
    call print_newline
.Lrif_done:
    # Put the outer Loop's expected value back.
    mov 0(%rsp), %rax
    mov %rax, if_value_len(%rip)
    lea if_value(%rip), %rdi
    lea 8(%rsp), %rsi
    mov $64, %rdx
    call memcpy
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .rodata
str_count:
    .asciz "count"
    .section .text


# ==================================================================
# Values.
#
# A value is a small record, 40 bytes:
#   +0  text_ptr   - the text, for a word or a number (0 for a list)
#   +8  items_ptr  - the items, for a list (0 for a word)
#   +16 count      - how many items, for a list (0 for a word)
#   +24 hist_ptr   - a short history: where the value came from
#   +32 made_sec   - the time it was made, in seconds (the time link)
# A word is one string. A list is an array of value pointers.
# A number is stored as its text ("4"), like the reference.
# A logic value is just the word "neither", "false", "true", or "both".
# ==================================================================
.equ V_TEXT, 0
.equ V_ITEMS, 8
.equ V_COUNT, 16
.equ V_HIST, 24
.equ V_MADE, 32
.equ V_SIZE, 40

# value_new_word: make a word value from a string.
# In: rdi = text pointer, rsi = text length, rdx = history string.
# Out: rax = the new value.
value_new_word:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %rbx
    mov $V_SIZE, %rdi
    call alloc
    mov %rax, %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    # (rdi is the new value; save it first)
    push %rdi
    mov %r12, %rdi
    mov %r13, %rsi
    call dup_str
    pop %rdi
    mov %rax, V_TEXT(%rdi)
    movq $0, V_ITEMS(%rdi)
    movq $0, V_COUNT(%rdi)
    mov %rbx, V_HIST(%rdi)
    # now_sec clobbers rdi (the clock id), so save the value first.
    push %rdi
    call now_sec
    pop %rdi
    mov %rax, V_MADE(%rdi)
    mov %rdi, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret

# value_new_list: make a list value from an array of value pointers.
# In: rdi = items array, rsi = count, rdx = history string.
# Out: rax = the new value.
value_new_list:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %rbx
    mov $V_SIZE, %rdi
    call alloc
    movq $0, V_TEXT(%rax)
    mov %r12, V_ITEMS(%rax)
    mov %r13, V_COUNT(%rax)
    mov %rbx, V_HIST(%rax)
    mov %rax, %rdi
    push %rdi
    call now_sec
    pop %rdi
    mov %rax, V_MADE(%rdi)
    mov %rdi, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret

# value_text: write a value's plain text into a buffer.
# For a word, the text itself. For a list, the items' texts joined
# with single spaces. In: rdi = value, rsi = buffer, rdx = size.
# Out: rax = length written. The buffer is null-terminated.
value_text:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = value
    mov %rsi, %r13                # r13 = buffer
    mov %rdx, %r14                # r14 = size
    xor %r15, %r15                # r15 = position in the buffer
    mov V_ITEMS(%r12), %rax
    test %rax, %rax
    je .Lvt_word
    # A list: join the items with single spaces.
    mov %rax, %rbx                # rbx = items array
    mov V_COUNT(%r12), %r12       # r12 = count (value no longer needed)
    xor %rcx, %rcx                # rcx = index
.Lvt_loop:
    cmp %r12, %rcx
    jae .Lvt_done
    test %rcx, %rcx
    je .Lvt_no_space
    # Add one space, when there is room for it and a null.
    mov %r14, %rax
    sub %r15, %rax
    cmp $2, %rax
    jb .Lvt_done
    movb $' ', (%r13,%r15,1)
    inc %r15
.Lvt_no_space:
    # Write this item's text at the current position.
    mov (%rbx,%rcx,8), %rdi
    lea (%r13,%r15,1), %rsi
    mov %r14, %rax
    sub %r15, %rax
    mov %rax, %rdx
    push %rbx
    push %rcx
    push %r12
    call value_text
    pop %r12
    pop %rcx
    pop %rbx
    add %rax, %r15
    inc %rcx
    jmp .Lvt_loop
.Lvt_word:
    # A word: copy its text, up to the room left.
    mov V_TEXT(%r12), %rsi
    mov %r14, %rax
    sub %r15, %rax
    dec %rax                      # leave room for the null
    cmp $0, %rax
    jle .Lvt_done
    mov %rax, %rdx
    lea (%r13,%r15,1), %rdi
    call copy_cstr_n              # copies at most rdx bytes, returns length
    add %rax, %r15
.Lvt_done:
    movb $0, (%r13,%r15,1)
    mov %r15, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# copy_cstr_n: copy a null-terminated string, at most n bytes.
# In: rdi = destination, rsi = source, rdx = most bytes to copy.
# Out: rax = bytes copied.
copy_cstr_n:
    xor %rax, %rax
.Lccn_loop:
    cmp %rdx, %rax
    jae .Lccn_done
    movzbq (%rsi,%rax,1), %rcx
    test %rcx, %rcx
    je .Lccn_done
    mov %cl, (%rdi,%rax,1)
    inc %rax
    jmp .Lccn_loop
.Lccn_done:
    ret

# text_has_word: does a text contain a word, as a whole word?
# Words are matched whole: the word must start at the beginning or
# after a space, and end at the end or before a space.
# In: rdi = text pointer, rsi = text length, rdx = word pointer,
# rcx = word length. Out: rax = 1 when found, 0 when not.
text_has_word:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # text
    mov %rsi, %r13                # text length
    mov %rdx, %r14                # word
    mov %rcx, %r15                # word length
    test %r15, %r15
    je .Lthw_no
    xor %rbx, %rbx                # rbx = position in the text
.Lthw_scan:
    # Is there room for the word at this position?
    mov %r13, %rax
    sub %rbx, %rax
    cmp %r15, %rax
    jb .Lthw_no
    # Does the word match here?
    mov %r12, %rdi
    add %rbx, %rdi
    mov %r15, %rsi
    mov %r14, %rdx
    mov %r15, %rcx
    push %rbx
    call memeq
    pop %rbx
    test %rax, %rax
    je .Lthw_next
    # The word matches. Check the character before it.
    test %rbx, %rbx
    je .Lthw_after_ok
    movzbq -1(%r12,%rbx,1), %rax
    mov %rax, %rdi
    call is_space
    test %rax, %rax
    je .Lthw_next
.Lthw_after_ok:
    # Check the character after it.
    mov %rbx, %rax
    add %r15, %rax
    cmp %r13, %rax
    jae .Lthw_yes
    movzbq (%r12,%rax,1), %rax
    mov %rax, %rdi
    call is_space
    test %rax, %rax
    je .Lthw_next
.Lthw_yes:
    mov $1, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lthw_next:
    inc %rbx
    jmp .Lthw_scan
.Lthw_no:
    xor %rax, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# value_has_word: does a value's text contain a word?
# In: rdi = value, rsi = word pointer, rdx = word length.
# Out: rax = 1 when found, 0 when not.
# word_in_list: is a word found anywhere in the working list?
# In: rdi = word pointer, rsi = word length. Out: rax = 1/0.
word_in_list:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    mov cur_count(%rip), %rbx
    xor %rcx, %rcx
.Lwil_loop:
    cmp %rbx, %rcx
    jae .Lwil_no
    lea cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    push %rbx
    push %rcx
    push %r12
    push %r13
    call value_has_word
    pop %r13
    pop %r12
    pop %rcx
    pop %rbx
    test %rax, %rax
    jne .Lwil_yes
    inc %rcx
    jmp .Lwil_loop
.Lwil_no:
    xor %rax, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lwil_yes:
    mov $1, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret

# show_value: print a value. A list prints as [a, b, c], a word
# prints as its text. In: rdi = value.
show_value:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12                # r12 = value
    mov V_ITEMS(%r12), %r13
    test %r13, %r13
    je .Lsv_word
    # A list: [item, item, item]
    mov $'[', %rdi
    call print_char
    mov V_COUNT(%r12), %rbx       # rbx = count
    xor %r14, %r14                # r14 = index
.Lsv_loop:
    cmp %rbx, %r14
    jae .Lsv_close
    test %r14, %r14
    je .Lsv_no_sep
    mov $',', %rdi
    call print_char
    mov $' ', %rdi
    call print_char
.Lsv_no_sep:
    mov (%r13,%r14,8), %rdi
    call show_value
    inc %r14
    jmp .Lsv_loop
.Lsv_close:
    mov $']', %rdi
    call print_char
    jmp .Lsv_done
.Lsv_word:
    mov V_TEXT(%r12), %rsi
    call print_cstr
.Lsv_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# show_current: print the working list as [a, b, c], with a newline.
show_current:
    push %rbx
    push %r14
    mov $'[', %rdi
    call print_char
    mov cur_count(%rip), %rbx
    xor %r14, %r14
.Lsc_loop:
    cmp %rbx, %r14
    jae .Lsc_close
    test %r14, %r14
    je .Lsc_no_sep
    mov $',', %rdi
    call print_char
    mov $' ', %rdi
    call print_char
.Lsc_no_sep:
    lea cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    call show_value
    inc %r14
    jmp .Lsc_loop
.Lsc_close:
    mov $']', %rdi
    call print_char
    call print_newline
    pop %r14
    pop %rbx
    ret

# show_current_text: show the working list. When it holds a single
# text value (a word, not a list), print it as plain text, no
# brackets: that is how a joined text is shown. Anything else
# prints as [a, b, c]. Used by Show and by Say with no words.
# What? and Find still print the list with brackets.
show_current_text:
    mov cur_count(%rip), %rax
    cmp $1, %rax
    jne .Lsct_list
    lea cur_items(%rip), %rax
    mov (%rax), %rax
    mov V_ITEMS(%rax), %rax
    test %rax, %rax
    jne .Lsct_list
    # One word value: print its text, then a newline.
    lea cur_items(%rip), %rax
    mov (%rax), %rdi
    call show_value
    call print_newline
    ret
.Lsct_list:
    call show_current
    ret

# ==================================================================
# Parsing words and list literals.
# ==================================================================

# split_words: split a text into words on whitespace.
# The words point into the text. Fills w_ptr, w_len, w_count.
# In: rdi = pointer, rsi = length. Out: rax = word count.
split_words:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12
    mov %rsi, %r13
    xor %r14, %r14                # r14 = word count
    xor %rbx, %rbx                # rbx = position
.Lsw_loop:
    # Skip whitespace.
.Lsw_skip:
    cmp %r13, %rbx
    jae .Lsw_done
    movzbq (%r12,%rbx,1), %rax
    mov %rax, %rdi
    push %rbx
    push %r12
    push %r13
    push %r14
    call is_space
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    je .Lsw_word
    inc %rbx
    jmp .Lsw_skip
.Lsw_word:
    # The word starts here. Find its end.
    mov %rbx, %rax                # rax = word start
.Lsw_end:
    cmp %r13, %rax
    jae .Lsw_store
    movzbq (%r12,%rax,1), %rcx
    mov %rcx, %rdi
    push %rax
    push %rbx
    push %r12
    push %r13
    push %r14
    call is_space
    # Save the answer in rcx (the byte is spent) before restoring.
    mov %rax, %rcx
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rax
    test %rcx, %rcx
    jne .Lsw_store
    inc %rax
    jmp .Lsw_end
.Lsw_store:
    # The word is [rbx, rax). Store it, unless we are full.
    cmp $MAX_WORDS, %r14
    jae .Lsw_done
    lea w_ptr(%rip), %rcx
    lea (%r12,%rbx,1), %rdx
    mov %rdx, (%rcx,%r14,8)
    lea w_len(%rip), %rcx
    mov %rax, %rdx
    sub %rbx, %rdx
    mov %rdx, (%rcx,%r14,8)
    inc %r14
    mov %rax, %rbx
    jmp .Lsw_loop
.Lsw_done:
    mov %r14, w_count(%rip)
    mov %r14, %rax
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# parse_number: is this text a number?
# In: rdi = pointer, rsi = length.
# Out: rax = 1 when it is a number, 0 when not; rdx = 1 when it
# has a decimal point (a float), 0 when it is a whole number.
# Accepts an optional leading '-', digits, and one '.' with digits.
parse_number:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    xor %rbx, %rbx                # rbx = position
    xor %rdx, %rdx                # rdx = saw a '.'
    xor %rcx, %rcx                # rcx = saw a digit
    test %r13, %r13
    je .Lpn_no
    cmpb $'-', (%r12)
    jne .Lpn_digits
    inc %rbx
.Lpn_digits:
    cmp %r13, %rbx
    jae .Lpn_check
    movzbq (%r12,%rbx,1), %rax
    cmp $'.', %rax
    je .Lpn_dot
    mov %rax, %rdi
    call is_digit
    test %rax, %rax
    je .Lpn_no
    mov $1, %rcx
    inc %rbx
    jmp .Lpn_digits
.Lpn_dot:
    test %rdx, %rdx
    jne .Lpn_no                   # a second dot: not a number
    mov $1, %rdx
    inc %rbx
    jmp .Lpn_digits
.Lpn_check:
    test %rcx, %rcx
    je .Lpn_no
    mov $1, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lpn_no:
    xor %rax, %rax
    xor %rdx, %rdx
    pop %r13
    pop %r12
    pop %rbx
    ret

# is_logic_word: is this text one of neither, false, true, both?
# In: rdi = pointer, rsi = length. Out: rax = 1/0.
is_logic_word:
    push %rbx
    lea str_neither(%rip), %rdx
    mov $7, %rcx
    call memeq
    test %rax, %rax
    jne .Lilw_yes
    lea str_false(%rip), %rdx
    mov $5, %rcx
    call memeq
    test %rax, %rax
    jne .Lilw_yes
    lea str_true(%rip), %rdx
    mov $4, %rcx
    call memeq
    test %rax, %rax
    jne .Lilw_yes
    lea str_both(%rip), %rdx
    mov $4, %rcx
    call memeq
    test %rax, %rax
    jne .Lilw_yes
    xor %rax, %rax
    pop %rbx
    ret
.Lilw_yes:
    mov $1, %rax
    pop %rbx
    ret

# parse_item: parse one item of a list.
# In: rdi = pointer, rsi = length (already trimmed).
# Out: rax = the value, or 0 when the item is empty.
# A nested list, a quoted string, a logic value, a number, or words.
parse_item:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    test %r13, %r13
    je .Lpi_empty
    cmpb $'[', (%r12)
    je .Lpi_nested
    cmpb $'"', (%r12)
    jne .Lpi_not_quoted
    # Quoted: it must also end with a quote.
    movzbq -1(%r12,%r13,1), %rax
    cmp $'"', %rax
    jne .Lpi_not_quoted
    cmp $2, %r13
    jb .Lpi_not_quoted
    lea 1(%r12), %rdi
    mov %r13, %rsi
    sub $2, %rsi
    lea hist_quoted(%rip), %rdx
    call value_new_word
    jmp .Lpi_done
.Lpi_not_quoted:
    mov %r12, %rdi
    mov %r13, %rsi
    call is_logic_word
    test %rax, %rax
    je .Lpi_not_logic
    mov %r12, %rdi
    mov %r13, %rsi
    lea hist_logic(%rip), %rdx
    call value_new_word
    jmp .Lpi_done
.Lpi_not_logic:
    mov %r12, %rdi
    mov %r13, %rsi
    call parse_number
    test %rax, %rax
    je .Lpi_words
    mov %r12, %rdi
    mov %r13, %rsi
    lea hist_number(%rip), %rdx
    call value_new_word
    jmp .Lpi_done
.Lpi_words:
    # Words: one word is a word value, several are a list of words.
    mov %r12, %rdi
    mov %r13, %rsi
    call split_words
    cmp $1, %rax
    je .Lpi_one_word
    cmp $0, %rax
    je .Lpi_empty
    # Several words: build a list of word values.
    # Keep (items, count, index) in three stack slots, so the
    # value returned by each call stays safe.
    mov %rax, %rdi
    shl $3, %rdi                  # count * 8 bytes
    call alloc
    push %rax                     # items array
    mov w_count(%rip), %rax
    push %rax                     # count
    xor %rax, %rax
    push %rax                     # index = 0
.Lpi_words_loop:
    mov (%rsp), %rax              # index
    mov 8(%rsp), %rcx             # count
    cmp %rcx, %rax
    jae .Lpi_words_done
    lea w_ptr(%rip), %rdx
    mov (%rdx,%rax,8), %rdi
    lea w_len(%rip), %rdx
    mov (%rdx,%rax,8), %rsi
    lea hist_word(%rip), %rdx
    call value_new_word           # rax = the word value
    mov 16(%rsp), %rdx            # items array
    mov (%rsp), %rcx              # index
    mov %rax, (%rdx,%rcx,8)
    incq (%rsp)                   # index += 1
    jmp .Lpi_words_loop
.Lpi_words_done:
    pop %rax                      # discard the index
    pop %rax                      # rax = count
    pop %rbx                      # rbx = items array
    mov %rbx, %rdi
    mov %rax, %rsi
    lea hist_words(%rip), %rdx
    call value_new_list
    jmp .Lpi_done
.Lpi_one_word:
    lea w_ptr(%rip), %rax
    mov (%rax), %rdi
    lea w_len(%rip), %rax
    mov (%rax), %rsi
    lea hist_word(%rip), %rdx
    call value_new_word
    jmp .Lpi_done
.Lpi_nested:
    mov %r12, %rdi
    mov %r13, %rsi
    call parse_list_text
    jmp .Lpi_done
.Lpi_empty:
    xor %rax, %rax
.Lpi_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# parse_list_text: parse a list literal into a list value.
# In: rdi = pointer (starts with '['), rsi = length.
# Out: rax = the list value (history "list").
parse_list_text:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = text
    mov %rsi, %r13                # r13 = length
    # Find the matching ']' for the first '['.
    xor %rbx, %rbx                # rbx = depth
    xor %r14, %r14                # r14 = position
    mov $-1, %r15                 # r15 = end position, or -1
.Lplt_find:
    cmp %r13, %r14
    jae .Lplt_found
    movzbq (%r12,%r14,1), %rax
    cmp $'[', %rax
    je .Lplt_open
    cmp $']', %rax
    je .Lplt_close
    inc %r14
    jmp .Lplt_find
.Lplt_open:
    inc %rbx
    inc %r14
    jmp .Lplt_find
.Lplt_close:
    dec %rbx
    test %rbx, %rbx
    jne .Lplt_next2
    mov %r14, %r15
    jmp .Lplt_found
.Lplt_next2:
    inc %r14
    jmp .Lplt_find
.Lplt_found:
    cmp $-1, %r15
    jne .Lplt_have_end
    # No closing bracket: take the rest of the line.
    mov %r13, %r15
.Lplt_have_end:
    # The inside is [1, r15). Split it on top-level commas.
    lea 1(%r12), %rdi
    mov %r15, %rsi
    sub $1, %rsi
    call split_list_items         # fills li_ptr/li_len/li_count
    test %rax, %rax
    je .Lplt_empty
    # Save the parts on the heap. A nested list parse reuses the
    # li_ptr/li_len globals, so the outer parts must be copied
    # before any item is parsed.
    mov li_count(%rip), %rax
    mov %rax, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %r12                # r12 = saved pointers
    mov li_count(%rip), %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %r13                # r13 = saved lengths
    mov li_count(%rip), %rcx
    xor %rdx, %rdx
.Lplt_save:
    cmp %rcx, %rdx
    jae .Lplt_saved
    lea li_ptr(%rip), %rax
    mov (%rax,%rdx,8), %rax
    mov %rax, (%r12,%rdx,8)
    lea li_len(%rip), %rax
    mov (%rax,%rdx,8), %rax
    mov %rax, (%r13,%rdx,8)
    inc %rdx
    jmp .Lplt_save
.Lplt_saved:
    mov li_count(%rip), %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbx                # rbx = items array
    mov li_count(%rip), %r14
    xor %r15, %r15                # r15 = how many values made
    xor %rcx, %rcx                # rcx = index
.Lplt_loop:
    cmp %r14, %rcx
    jae .Lplt_build
    mov (%r12,%rcx,8), %rdi       # saved pointer
    mov (%r13,%rcx,8), %rsi       # saved length
    push %rbx
    push %rcx
    push %r14
    call trim
    pop %r14
    pop %rcx
    pop %rbx
    mov %rax, %rdi
    mov %rdx, %rsi
    test %rsi, %rsi
    je .Lplt_skip
    push %rbx
    push %rcx
    push %r14
    push %r15
    call parse_item
    pop %r15
    pop %r14
    pop %rcx
    pop %rbx
    test %rax, %rax
    je .Lplt_skip
    mov %rax, (%rbx,%r15,8)
    inc %r15
.Lplt_skip:
    inc %rcx
    jmp .Lplt_loop
.Lplt_build:
    mov %rbx, %rdi
    mov %r15, %rsi
    lea hist_list(%rip), %rdx
    call value_new_list
    jmp .Lplt_done
.Lplt_empty:
    xor %rdi, %rdi
    xor %rsi, %rsi
    lea hist_list(%rip), %rdx
    call value_new_list
.Lplt_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# li_ptr/li_len/li_count: the parts split_list_items found.
    .section .bss
    .align 8
li_ptr:
    .skip MAX_WORDS * 8
li_len:
    .skip MAX_WORDS * 8
li_count:
    .skip 8
    .section .text

# split_list_items: split a text on top-level commas, minding
# brackets and quotes. Fills li_ptr, li_len, li_count.
# In: rdi = pointer, rsi = length. Out: rax = part count.
split_list_items:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12
    mov %rsi, %r13
    xor %r14, %r14                # r14 = part count
    xor %rbx, %rbx                # rbx = position
    xor %r15, %r15                # r15 = part start
    xor %rcx, %rcx                # rcx = depth
    xor %rdx, %rdx                # rdx = in quotes? 0/1
.Lsli_loop:
    cmp %r13, %rbx
    jae .Lsli_last
    movzbq (%r12,%rbx,1), %rax
    cmp $'"', %rax
    je .Lsli_quote
    test %rdx, %rdx
    jne .Lsli_next
    cmp $'[', %rax
    je .Lsli_open
    cmp $']', %rax
    je .Lsli_close
    cmp $',', %rax
    je .Lsli_comma
    jmp .Lsli_next
.Lsli_quote:
    # A quote toggles in-quote, unless it is escaped by a backslash.
    test %rbx, %rbx
    je .Lsli_toggle
    cmpb $'\\', -1(%r12,%rbx,1)
    je .Lsli_next
.Lsli_toggle:
    xor $1, %rdx
    jmp .Lsli_next
.Lsli_open:
    inc %rcx
    jmp .Lsli_next
.Lsli_close:
    dec %rcx
    jmp .Lsli_next
.Lsli_comma:
    test %rcx, %rcx
    jne .Lsli_next
    # Store the part [r15, rbx). Use r8 as scratch: rdx is the
    # live "in quotes" flag and must not be clobbered here.
    cmp $MAX_WORDS, %r14
    jae .Lsli_next
    lea li_ptr(%rip), %rax
    lea (%r12,%r15,1), %r8
    mov %r8, (%rax,%r14,8)
    lea li_len(%rip), %rax
    mov %rbx, %r8
    sub %r15, %r8
    mov %r8, (%rax,%r14,8)
    inc %r14
    lea 1(%rbx), %r15
.Lsli_next:
    inc %rbx
    jmp .Lsli_loop
.Lsli_last:
    # Store the last part [r15, r13).
    cmp $MAX_WORDS, %r14
    jae .Lsli_done
    lea li_ptr(%rip), %rax
    lea (%r12,%r15,1), %rdx
    mov %rdx, (%rax,%r14,8)
    lea li_len(%rip), %rax
    mov %r13, %rdx
    sub %r15, %rdx
    mov %rdx, (%rax,%r14,8)
    inc %r14
.Lsli_done:
    mov %r14, li_count(%rip)
    mov %r14, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# parse_list_line: a line starting with '[' becomes the working list.
# In: rdi = line pointer, rsi = line length.
parse_list_line:
    push %rbx
    push %r12
    call parse_list_text
    # rax = the list value. Its items become the working list.
    mov V_ITEMS(%rax), %rbx
    mov V_COUNT(%rax), %rcx
    lea cur_items(%rip), %rdi
    test %rcx, %rcx
    je .Lpll_done
    xor %rdx, %rdx
.Lpll_copy:
    cmp %rcx, %rdx
    jae .Lpll_done
    mov (%rbx,%rdx,8), %rax
    mov %rax, (%rdi,%rdx,8)
    inc %rdx
    jmp .Lpll_copy
.Lpll_done:
    mov %rcx, cur_count(%rip)
    pop %r12
    pop %rbx
    ret

# ==================================================================
# Dates: turn seconds into a year, month, and day (UTC).
# ==================================================================
    .section .bss
    .align 8
date_year:
    .skip 8
date_month:
    .skip 8
date_day:
    .skip 8
    .section .text

# civil_from_days: turn a count of days since 1970-01-01 into a
# year, month, and day. Uses the civil calendar algorithm:
# days are counted in eras of 400 years, then the year, month,
# and day fall out. Results go in date_year, date_month, date_day.
# In: rdi = days.
civil_from_days:
    push %rbx
    push %r12
    push %r13
    push %r14
    # z = days + 719468 (days from 0000-03-01 to 1970-01-01 is 719468)
    mov %rdi, %rax
    add $719468, %rax
    # era = z / 146097 (integer division, z is never negative here)
    mov %rax, %rbx
    xor %rdx, %rdx
    mov $146097, %rcx
    div %rcx
    mov %rax, %r12                # r12 = era
    # doe = z - era * 146097 (day of the era)
    mov %r12, %rax
    imul $146097, %rax
    sub %rax, %rbx
    mov %rbx, %r13                # r13 = doe
    # yoe = (doe - doe/1460 + doe/36524 - doe/146096) / 365
    mov %r13, %rax
    xor %rdx, %rdx
    mov $1460, %rcx
    div %rcx
    mov %rax, %r14                # r14 = doe/1460
    mov %r13, %rax
    xor %rdx, %rdx
    mov $36524, %rcx
    div %rcx
    add %rax, %r14
    mov %r13, %rax
    xor %rdx, %rdx
    mov $146096, %rcx
    div %rcx
    sub %rax, %r14
    mov %r13, %rax
    sub %r14, %rax
    xor %rdx, %rdx
    mov $365, %rcx
    div %rcx
    mov %rax, %r14                # r14 = yoe
    # y = yoe + era * 400
    mov %r12, %rax
    imul $400, %rax
    add %r14, %rax
    mov %rax, %rbx                # rbx = y (so far)
    # doy = doe - (365*yoe + yoe/4 - yoe/100)
    mov %r14, %rax
    imul $365, %rax
    mov %r14, %rcx
    shr $2, %rcx                  # yoe/4
    add %rcx, %rax
    mov %r14, %rcx
    mov $100, %rdx
    # (use a divide for yoe/100)
    push %rax
    mov %r14, %rax
    xor %rdx, %rdx
    mov $100, %rcx
    div %rcx
    mov %rax, %rcx
    pop %rax
    sub %rcx, %rax
    sub %rax, %r13                # r13 = doy
    # mp = (5*doy + 2) / 153
    mov %r13, %rax
    imul $5, %rax
    add $2, %rax
    xor %rdx, %rdx
    mov $153, %rcx
    div %rcx
    mov %rax, %r12                # r12 = mp
    # d = doy - (153*mp + 2)/5 + 1
    mov %r12, %rax
    imul $153, %rax
    add $2, %rax
    xor %rdx, %rdx
    mov $5, %rcx
    div %rcx
    mov %r13, %rcx
    sub %rax, %rcx
    inc %rcx
    mov %rcx, date_day(%rip)
    # m = mp + 3 when mp < 10, else mp - 9
    cmp $10, %r12
    jb .Lcfd_mar
    mov %r12, %rax
    sub $9, %rax
    jmp .Lcfd_month
.Lcfd_mar:
    mov %r12, %rax
    add $3, %rax
.Lcfd_month:
    mov %rax, date_month(%rip)
    # y += 1 when m <= 2
    cmp $2, %rax
    ja .Lcfd_year
    inc %rbx
.Lcfd_year:
    mov %rbx, date_year(%rip)
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# print_2digit: print a number as two digits, zero-padded.
# In: rdi = the number (0-99).
print_2digit:
    push %rbx
    mov %rdi, %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    add $'0', %rax
    mov %rax, %rbx
    add $'0', %rdx
    push %rdx
    mov %rbx, %rdi
    call print_char
    pop %rdi
    call print_char
    pop %rbx
    ret

# print_4digit: print a number as four digits, zero-padded.
# In: rdi = the number.
print_4digit:
    push %rbx
    push %r12
    mov %rdi, %r12
    mov %r12, %rax
    xor %rdx, %rdx
    mov $100, %rcx
    div %rcx
    push %rdx
    mov %rax, %rdi
    call print_2digit
    pop %rdi
    call print_2digit
    pop %r12
    pop %rbx
    ret
