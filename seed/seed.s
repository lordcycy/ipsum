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
.equ SYS_LSEEK, 8
.equ SYS_POLL, 7
.equ SYS_CHMOD, 90
.equ SYS_MMAP, 9
.equ SYS_EXIT, 60
.equ SYS_SOCKET, 41
.equ SYS_CONNECT, 42
.equ SYS_ACCEPT, 43
.equ SYS_SENDTO, 44
.equ SYS_RECVFROM, 45
.equ SYS_BIND, 49
.equ SYS_LISTEN, 50
.equ SYS_SETSOCKOPT, 54
.equ SYS_CLOCK_GETTIME, 228
.equ SYS_SYSINFO, 99
.equ SYS_RENAME, 82
.equ SYS_UNLINK, 87
.equ SYS_RT_SIGACTION, 13
.equ SYS_FCNTL, 72
.equ SYS_FORK, 57
.equ SYS_FLOCK, 73
.equ SYS_GETSOCKOPT, 55
.equ SIGPIPE, 13
.equ SIGCHLD, 17
.equ SIG_IGN, 1

# --- open() flags ---
.equ O_RDONLY, 0
.equ O_WRONLY, 1
.equ O_RDWR, 2
.equ O_CREAT, 64
.equ O_TRUNC, 512
.equ O_APPEND, 1024

# --- flock() operations: one route at a time (see serve_lock) ---
.equ LOCK_EX, 2
.equ LOCK_UN, 8

.equ STDOUT, 1
.equ STDERR, 2

# --- Sockets ---
.equ AF_INET, 2
.equ SOCK_STREAM, 1
.equ SOL_SOCKET, 1
.equ SO_REUSEADDR, 2
.equ SO_ERROR, 4
.equ POLLIN, 1
.equ POLLOUT, 4
.equ F_SETFL, 4
.equ O_NONBLOCK, 2048
.equ EINPROGRESS, 115

# --- Sizes ---
.equ HEAP_SIZE, 6442450944      # 6 GB of heap, mapped at run time
.equ FILE_BUF_SIZE, 4194304     # 4 MB: the biggest program file we read
.equ TZ_BUF_SIZE, 131072       # 128 KB: the biggest /etc/localtime we read
.equ MAX_LIST, 8192          # the lists start here: their first capacity.
                               # They grow from here (doubling, on the heap)
                               # to the entry limit, which Set 'memory'
                               # sets: half the machine's memory by
                               # default, one entry per kilobyte of it.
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
.equ CLI_REQ_SIZE, 16384        # the biggest request the client sends (headers + body)
.equ CLI_BODY_SIZE, 8192        # the biggest Post body (one program line, at most)
.equ DB_BUF_SIZE, 16777216      # 16 MB: the JSON Store staging buffer
                               # (write_str stages through db_buf).
                               # The table store no longer stages here:
                               # it streams, and its index lives on disk.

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
# Web client (Fetch, Post): the failure messages. A failed Fetch or
# Post gives neither AND prints its message, like any failed
# command, and the working list is unchanged.
msg_no_understand_fetch:
    .asciz "I do not understand the fetch: Fetch "
msg_no_understand_post:
    .asciz "I do not understand the post: Post "
msg_no_fetch_https:
    .asciz "I do not fetch https: "
msg_no_post_https:
    .asciz "I do not post https: "
msg_no_reach:
    .asciz "I cannot reach "
msg_no_host:
    .asciz "I do not know the host: "
msg_slow_answer:
    .asciz "I waited too long for the answer"
msg_answer_too_big:
    .asciz "The answer is too big"
msg_answer_not_200:
    .asciz "The answer was not 200: "
msg_no_client_answer:
    .asciz "I do not understand the answer"
msg_answer_not_text:
    .asciz "I do not understand the answer: the answer is not text"
# Text is UTF-8: a file or a program whose bytes are not valid
# UTF-8 is not text the language can hold, so reading it fails
# cleanly with neither AND the message, the list unchanged.
msg_no_understand_file:
    .asciz "I do not understand the file: "
msg_no_program:
    .asciz "I do not understand the program"
str_http_prefix:
    .asciz "http://"
str_https_prefix:
    .asciz "https://"
str_localhost:
    .asciz "localhost"
str_get:
    .asciz "GET "
str_post_method:
    .asciz "POST "
str_http_version:
    .asciz " HTTP/1.1\r\nHost: "
str_client_type:
    .asciz "\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: "
str_client_close:
    .asciz "\r\nConnection: close\r\n\r\n"
str_colon:
    .asciz ":"
str_with:
    .asciz "with"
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
# Base64url: the URL-safe alphabet (RFC 7515 style), and the
# failure messages. A failed Encode or Decode gives neither AND
# prints its message, like any failed command.
b64url_alphabet:
    .asciz "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
msg_no_understand_encode:
    .asciz "I do not understand the encode: "
msg_no_understand_decode:
    .asciz "I do not understand the decode: "
msg_not_b64url:
    .asciz " is not base64url"
msg_not_cbor:
    .asciz "I do not understand the decode: the bytes are not cbor"
str_cbor:
    .asciz "cbor"
hist_encoded:
    .asciz "encoded"
hist_decoded:
    .asciz "decoded"
# Random: that many random bytes, from the getrandom syscall. A
# failed Random gives neither AND prints its message, like any
# failed command.
msg_no_understand_random:
    .asciz "I do not understand the random: "
msg_random_needs:
    .asciz "Random needs a number"
msg_random_range:
    .asciz " is not between 1 and 1024"
msg_random_failed:
    .asciz "I could not get random bytes"
# Dates: adding and subtracting days and years, days between,
# before and after, formatting, weekday. A failed date command
# gives neither AND prints its message, like any failed command.
msg_date_not:
    .asciz "I do not understand the date: "
msg_date_not_date:
    .asciz " is not a date"
msg_date_range:
    .asciz "I do not understand the date: the result is out of range"
msg_add_needs_number:
    .asciz "I do not understand the add: Add needs a number of days or years"
msg_sub_needs_number:
    .asciz "I do not understand the subtract: Subtract needs a number of days or years"
msg_add_needs_date:
    .asciz "I do not understand the add: Add needs a date"
msg_sub_needs_date:
    .asciz "I do not understand the subtract: Subtract needs a date"
msg_days_needs:
    .asciz "I do not understand the days between: Days between needs two dates"
msg_format_needs:
    .asciz "I do not understand the format: Format needs a date"
msg_weekday_needs:
    .asciz "I do not understand the weekday: Weekday needs a date"
msg_is_prefix:
    .asciz "I do not understand: "
str_monday:
    .asciz "Monday"
str_tuesday:
    .asciz "Tuesday"
str_wednesday:
    .asciz "Wednesday"
str_thursday:
    .asciz "Thursday"
str_friday:
    .asciz "Friday"
str_saturday:
    .asciz "Saturday"
str_sunday:
    .asciz "Sunday"
    .align 8
weekday_ptrs:
    .quad str_monday, str_tuesday, str_wednesday, str_thursday
    .quad str_friday, str_saturday, str_sunday
weekday_lens:
    .quad 6, 7, 9, 8, 6, 8, 6
# Copy and append (for building a file piece by piece).
str_append:
    .asciz "append"
str_to:
    .asciz "to"
msg_no_understand_copy:
    .asciz "I do not understand the copy: Copy [source] to [destination]"
msg_no_copy_src:
    .asciz "I do not know the file: "
# The table store: a database in a file. A store is name.db (one
# record per line, each line one JSON array of fields) plus
# name.db.idx (the index: one line per record, "offset key").
str_db_ext:
    .asciz ".db"
str_idx_ext:
    .asciz ".idx"
str_tmp_ext:
    .asciz ".tmp"
# /proc/meminfo and its MemTotal line, for the machine's memory.
str_proc_meminfo:
    .asciz "/proc/meminfo"
str_memtotal:
    .asciz "MemTotal:"
str_kw_in:
    .asciz "in"
str_kw_from:
    .asciz "from"
str_kw_into:
    .asciz "into"
msg_db_no_store:
    .asciz "I do not know the store: "
msg_db_no_index:
    .asciz "I do not know the index: "
msg_db_bad_store:
    .asciz "I do not understand the store: "
msg_db_bad_index:
    .asciz "I do not understand the index: "
msg_db_too_big:
    .asciz "The store is too big"
msg_db_no_key:
    .asciz "I do not understand the store: a record needs a key"
msg_db_key_break:
    .asciz "I do not understand the store: a record key cannot hold a line break"
msg_db_no_find:
    .asciz "I do not understand the find: Find "
msg_db_no_remove:
    .asciz "I do not understand the remove: Remove "
msg_db_no_load:
    .asciz "I do not understand the load: Load "
msg_db_bad_record:
    .asciz "I do not understand the record"
# The fixed page for a path with no route. Plain, no Date header,
# so the bytes are the same every time.
str_404_page:
    .asciz "<html><head><title>Not found</title></head><body><h1>Not found</h1><p>The page was not found.</p></body></html>"
# The page for a report submission that fails validation: plain, no
# data stored. The same text is in the Python interpreter, so both
# answer a bad submission byte-for-byte.
str_400_page:
    .asciz "<html><head><title>Bad report</title></head><body><h1>Bad report</h1><p>The report was not accepted: fill in every field (phone, name, corner, city, country, note) and do not repeat a field.</p></body></html>"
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
# The route lock's file name: ".serve.lock" in the program's
# directory. The lock is an exclusive flock on this file, held
# while one route runs (see serve_lock_acquire).
str_lock_name:
    .asciz ".serve.lock"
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
str_f_city:
    .asciz "city"
str_f_country:
    .asciz "country"
str_f_note:
    .asciz "note"
submit_fields:
    .quad str_f_phone, str_f_name, str_f_corner, str_f_city, str_f_country, str_f_note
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
# The system timezone file: the seed reads it itself (no libc),
# the way the C library does for localtime.
str_localtime:
    .asciz "/etc/localtime"
str_is:
    .asciz "is"
str_before:
    .asciz "before"
str_after:
    .asciz "after"
str_days:
    .asciz "days"
str_years:
    .asciz "years"
str_colon_space:
    .asciz ": "
# Words used by Join and Split: the keywords, the separator names,
# and the separators themselves.
str_kw_with:
    .asciz "with"
str_kw_to:
    .asciz "to"
# The four server limit names, whole, as Set matches them, and
# the memory limit's name: the store's in-memory limit.
str_name_req_size:
    .asciz "request size"
str_name_conn:
    .asciz "connections waiting"
str_name_field:
    .asciz "field size"
str_name_req_time:
    .asciz "request time"
str_name_memory:
    .asciz "memory"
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
hist_date:
    .asciz "date"
hist_words:
    .asciz "words"
hist_list:
    .asciz "list"
hist_number:
    .asciz "number"
hist_logic:
    .asciz "logic"
hist_verified:
    .asciz "verified"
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
cmd_list:      .asciz "list"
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
cmd_fetch:    .asciz "fetch"
cmd_post:     .asciz "post"
cmd_read:      .asciz "read"
cmd_match:     .asciz "match"
cmd_run:       .asciz "run"
cmd_debug:     .asciz "debug"
cmd_take:      .asciz "take"
cmd_sum:       .asciz "sum"
cmd_bytes:     .asciz "bytes"
cmd_length:    .asciz "length"
cmd_codes:     .asciz "codes"
cmd_copy:      .asciz "copy"
cmd_hash:      .asciz "hash"
cmd_encode:    .asciz "encode"
cmd_decode:    .asciz "decode"
cmd_random:    .asciz "random"
cmd_point:     .asciz "point"
cmd_verify:    .asciz "verify"
cmd_subtract:  .asciz "subtract"
cmd_days:      .asciz "days"
cmd_format:    .asciz "format"
cmd_weekday:   .asciz "weekday"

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
# The working list: a heap array of value pointers, and how many
# there are. The array starts at MAX_LIST slots and grows (doubling,
# on the heap, all five list arrays together) to the entry limit,
# which Set 'memory' sets. list_cap is the slots every list array
# holds right now.
cur_items:
    .skip 8
cur_count:
    .skip 8
list_cap:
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
# Word matching, normalized: the plain forms of the words being
# compared, accents folded and punctuation dropped. norm_text
# holds a whole value text with its spaces kept, so word
# boundaries survive; norm_word holds one word asked for, and
# norm_cand one word out of the value.
norm_text:
    .skip SCRATCH_SIZE
norm_word:
    .skip SCRATCH_SIZE
norm_cand:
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
# The table store: one parsed record held across a call, and the
# memory limit's pieces. The store files are streamed, never
# buffered whole: db_buf below is the JSON Store staging buffer,
# not the table store's. sys_mem_total is the machine's total
# memory (MemTotal from /proc/meminfo); mem_entry_limit is the
# entry limit (one entry per kilobyte of the memory limit, at
# least one), and it follows lim_memory, which Set owns.
db_tmp_value:
    .skip 8
sys_mem_total:
    .skip 8
mem_entry_limit:
    .skip 8
# The JSON Store staging buffer (write_str stages through it).
db_buf:
    .skip DB_BUF_SIZE
# The streaming store's line buffer: one line at a time, grown as
# needed, so a record or an index line of any length is read. The
# chunk buffer holds one read from a store file; the reader's
# position, length, and end-of-file are its state, one stream at a
# time. db_tmp_path holds a ".tmp" path for the disk Remove.
db_line_ptr:
    .skip 8
db_line_cap:
    .skip 8
db_line_len:
    .skip 8
db_chunk_ptr:
    .skip 8
db_rd_fd:
    .skip 8
db_rd_pos:
    .skip 8
db_rd_len:
    .skip 8
db_rd_eof:
    .skip 8
db_tmp_path:
    .skip 4096
# The disk Remove's state: the removed line's length and offset, the
# file being copied, the temp file being written, and the position in
# the file. Kept in memory (not on the stack) so the copy and index
# loops can push values without losing track of them.
db_rm_len:
    .skip 8
db_rm_off:
    .skip 8
db_rm_src:
    .skip 8
db_rm_dst:
    .skip 8
db_rm_pos:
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

    # Ignore SIGCHLD too, for the same reason and the same shape:
    # Serve forks one child per visitor, and a child that exits
    # with SIGCHLD ignored is reaped by the kernel at once, so no
    # zombies pile up while the server runs. Without it every
    # answered visitor would leave a zombie behind.
    sub $32, %rsp
    movq $SIG_IGN, (%rsp)         # handler: ignore
    movq $0, 8(%rsp)              # flags: none
    movq $0, 16(%rsp)             # restorer: none
    movq $0, 24(%rsp)             # mask: empty
    mov $SIGCHLD, %rdi
    mov %rsp, %rsi                # act
    xor %rdx, %rdx                # oldact: none
    mov $8, %r10                  # sigsetsize
    mov $SYS_RT_SIGACTION, %rax
    syscall
    add $32, %rsp

    # No server and no visitor yet: -1 means "none".
    movq $-1, server_fd(%rip)
    movq $-1, conn_fd(%rip)
    movq $-1, serve_lock_fd(%rip)
    movq $0, serve_in_child(%rip)
    movq $200, http_status(%rip)
    # Each run starts at the default server limits; Set changes
    # them for this run only.
    movq $REQ_BUF_SIZE, lim_req_size(%rip)
    movq $MAX_CONN, lim_max_conn(%rip)
    movq $MAX_FIELD, lim_field(%rip)
    movq $10, lim_req_time(%rip)
    # The machine's memory, and the store's limits from it: the
    # memory limit defaults to half the machine's memory, and the
    # entry limit is one entry per kilobyte of it (at least one).
    call sys_read_mem_total
    mov %rax, sys_mem_total(%rip)
    mov %rax, %rcx
    shr $1, %rcx                  # half the machine's memory
    mov %rcx, lim_memory(%rip)
    mov %rcx, %rax
    shr $10, %rax                 # one entry per kilobyte
    mov $1, %rdx
    cmp %rdx, %rax
    cmovb %rdx, %rax              # at least one entry
    mov %rax, mem_entry_limit(%rip)
    # The list arrays start at MAX_LIST slots each, on the heap.
    movq $MAX_LIST, list_cap(%rip)
    mov $MAX_LIST, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, cur_items(%rip)
    mov $MAX_LIST, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, tmp_items(%rip)
    mov $MAX_LIST, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, part_items(%rip)
    mov $MAX_LIST, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, snap_items(%rip)
    mov $MAX_LIST, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, req_items(%rip)
    # The streaming store's buffers: the line buffer starts at 64 KB
    # and grows as a line needs it; the chunk buffer holds one read.
    mov $65536, %rdi
    call alloc
    mov %rax, db_line_ptr(%rip)
    movq $65536, db_line_cap(%rip)
    mov $65536, %rdi
    call alloc
    mov %rax, db_chunk_ptr(%rip)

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

    # The program must be valid UTF-8 text: a bad byte stops the
    # run here with a message, instead of running mojibake.
    lea file_buf(%rip), %rdi
    mov %r14, %rsi
    call valid_utf8
    test %rax, %rax
    jne .Lprog_utf8_ok
    lea msg_no_program(%rip), %rsi
    call print_cstr
    call print_newline
    mov $1, %rdi
    mov $SYS_EXIT, %rax
    syscall
.Lprog_utf8_ok:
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

# sys_read_mem_total: the machine's total memory, in bytes.
# Out: rax = total bytes. MemTotal from /proc/meminfo, the same
# number the Python interpreter reads, so both agree on the
# memory limit; the sysinfo syscall when /proc/meminfo cannot be
# read; 1 GB when neither answers. It preserves rbx and r12-r15.
sys_read_mem_total:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Open /proc/meminfo and read its first lines into scratch1.
    lea str_proc_meminfo(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lsrmt_sysinfo
    mov %rax, %r12                # r12 = file handle
    lea scratch1(%rip), %rsi
    mov $4096, %rdx
    mov %r12, %rdi
    mov $SYS_READ, %rax
    syscall
    mov %r12, %rdi
    push %rax                     # save the byte count
    mov $SYS_CLOSE, %rax
    syscall
    pop %rax                      # rax = bytes read
    cmp $0, %rax
    jle .Lsrmt_sysinfo
    mov %rax, %r13                # r13 = length
    # Find "MemTotal:" in scratch1.
    xor %rbx, %rbx                # rbx = offset
.Lsrmt_scan:
    mov %rbx, %rax
    add $9, %rax                  # "MemTotal:" is 9 bytes
    cmp %r13, %rax
    ja .Lsrmt_sysinfo
    lea scratch1(%rip), %rdi
    lea (%rdi,%rbx,1), %rdi
    mov $9, %rsi
    lea str_memtotal(%rip), %rdx
    mov $9, %rcx
    push %rbx
    push %r13
    call memeq
    pop %r13
    pop %rbx
    test %rax, %rax
    jne .Lsrmt_found
    inc %rbx
    jmp .Lsrmt_scan
.Lsrmt_found:
    # Skip the spaces after "MemTotal:", then read the digits.
    lea scratch1(%rip), %rax
    add %rbx, %rax
    add $9, %rax                  # rax = after "MemTotal:"
    mov %rax, %r14
.Lsrmt_space:
    mov %r14, %rax
    lea scratch1(%rip), %rdx
    add %r13, %rdx
    cmp %rdx, %rax
    jae .Lsrmt_sysinfo
    cmpb $' ', (%rax)
    je .Lsrmt_space_next
    cmpb $9, (%rax)               # a tab counts as a space too
    jne .Lsrmt_digits
.Lsrmt_space_next:
    inc %r14
    jmp .Lsrmt_space
.Lsrmt_digits:
    xor %rax, %rax                # rax = kilobytes
    xor %rbx, %rbx                # rbx = any digit yet
.Lsrmt_digit:
    mov %r14, %rcx
    lea scratch1(%rip), %rdx
    add %r13, %rdx
    cmp %rdx, %rcx
    jae .Lsrmt_done_digits
    movzbq (%rcx), %rdx
    cmp $'0', %rdx
    jb .Lsrmt_done_digits
    cmp $'9', %rdx
    ja .Lsrmt_done_digits
    sub $'0', %rdx
    imul $10, %rax
    add %rdx, %rax
    mov $1, %rbx
    inc %r14
    jmp .Lsrmt_digit
.Lsrmt_done_digits:
    test %rbx, %rbx
    je .Lsrmt_sysinfo
    shl $10, %rax                 # kilobytes to bytes
    jmp .Lsrmt_ret
.Lsrmt_sysinfo:
    # The sysinfo syscall: totalram is at offset 32, mem_unit at 104.
    lea scratch1(%rip), %rdi      # reuse scratch1 for the struct
    mov $SYS_SYSINFO, %rax
    syscall
    cmp $0, %rax
    jne .Lsrmt_fallback
    mov 32(%rdi), %rax            # totalram
    mov 104(%rdi), %rcx           # mem_unit
    test %rcx, %rcx
    je .Lsrmt_fallback
    cmp $65536, %rcx
    ja .Lsrmt_fallback
    imul %rcx, %rax
    test %rax, %rax
    jg .Lsrmt_ret
.Lsrmt_fallback:
    mov $1073741824, %rax         # 1 GB
.Lsrmt_ret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# list_ensure_room: grow the list arrays so they hold at least N items.
# In: rdi = N (how many items the fullest list will hold).
# Out: rax = the capacity after growing (at least min(N, entry limit)).
# Every list array (working, tmp, part, snapshot, request) grows
# together, so any of them can hold N items after this call. It grows
# to N when N is within the entry limit, else to the entry limit. It
# never fails: past the heap there is nothing to hand out, and alloc
# stops the same way it always does. It preserves rbx and r12-r15;
# the caller saves anything else live across the call.
list_ensure_room:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = wanted
    mov list_cap(%rip), %rax
    cmp %r12, %rax
    jae .Ller_done                # capacity already covers it
    mov mem_entry_limit(%rip), %r13  # r13 = entry limit
    cmp %r13, %r12
    cmova %r13, %r12              # wanted = min(wanted, entry limit)
    mov %rax, %r14                # r14 = old capacity
    shl $1, %rax                  # new capacity: double, ...
    cmp %r12, %rax
    cmovb %r12, %rax              # ... at least wanted, ...
    cmp %r13, %rax
    cmova %r13, %rax              # ... at most the entry limit
    mov %rax, %r15                # r15 = new capacity
    # Grow each array: alloc new, copy the old slots, store the pointer.
    mov %r15, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbx
    mov %rax, %rdi
    mov cur_items(%rip), %rsi
    mov %r14, %rdx
    shl $3, %rdx
    call memcpy
    mov %rbx, cur_items(%rip)
    mov %r15, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbx
    mov %rax, %rdi
    mov tmp_items(%rip), %rsi
    mov %r14, %rdx
    shl $3, %rdx
    call memcpy
    mov %rbx, tmp_items(%rip)
    mov %r15, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbx
    mov %rax, %rdi
    mov part_items(%rip), %rsi
    mov %r14, %rdx
    shl $3, %rdx
    call memcpy
    mov %rbx, part_items(%rip)
    mov %r15, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbx
    mov %rax, %rdi
    mov snap_items(%rip), %rsi
    mov %r14, %rdx
    shl $3, %rdx
    call memcpy
    mov %rbx, snap_items(%rip)
    mov %r15, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbx
    mov %rax, %rdi
    mov req_items(%rip), %rsi
    mov %r14, %rdx
    shl $3, %rdx
    call memcpy
    mov %rbx, req_items(%rip)
    mov %r15, list_cap(%rip)
.Ller_done:
    mov list_cap(%rip), %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# list_ensure_one: make room for one more item in the working list.
# Out: rax = 0 when there is room (growing the arrays first when the
# capacity ran out), 1 when the working list is at the entry limit
# and cannot grow. It preserves rbx and r12-r15; the caller saves
# anything else live across the call.
list_ensure_one:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov cur_count(%rip), %rax
    cmp mem_entry_limit(%rip), %rax
    jae .Lleo_full               # at the entry limit: cannot grow
    mov %rax, %rdi
    inc %rdi                     # room for count + 1
    call list_ensure_room
    xor %rax, %rax
    jmp .Lleo_ret
.Lleo_full:
    mov $1, %rax
.Lleo_ret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# rt_init_lists: set up the working lists for a compiled program.
# The interpreter's _start does this inline; a compiled program has
# no _start, so its startup calls this instead, after the heap is
# mapped. It reads the machine's memory, sets the store's limits
# from it (the memory limit defaults to half the machine's memory,
# the entry limit is one entry per kilobyte of it, at least one),
# and allocates the five list arrays (MAX_LIST slots each) and the
# streaming store's line and chunk buffers. It preserves rbx and
# r12-r15.
rt_init_lists:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call sys_read_mem_total
    mov %rax, sys_mem_total(%rip)
    mov %rax, %rcx
    shr $1, %rcx                  # half the machine's memory
    mov %rcx, lim_memory(%rip)
    mov %rcx, %rax
    shr $10, %rax                 # one entry per kilobyte
    mov $1, %rdx
    cmp %rdx, %rax
    cmovb %rdx, %rax              # at least one entry
    mov %rax, mem_entry_limit(%rip)
    movq $MAX_LIST, list_cap(%rip)
    mov $MAX_LIST, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, cur_items(%rip)
    mov $MAX_LIST, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, tmp_items(%rip)
    mov $MAX_LIST, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, part_items(%rip)
    mov $MAX_LIST, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, snap_items(%rip)
    mov $MAX_LIST, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, req_items(%rip)
    mov $65536, %rdi
    call alloc
    mov %rax, db_line_ptr(%rip)
    movq $65536, db_line_cap(%rip)
    mov $65536, %rdi
    call alloc
    mov %rax, db_chunk_ptr(%rip)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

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
    mov cur_items(%rip), %rcx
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
    # Commands joined by "or": pick one at random and run it.
    # (The "or" inside an If condition is the OR gate, handled in
    # run_if; this is "or" between whole commands.)
    mov %r12, %rdi
    mov %r13, %rsi
    call run_or_choice
    test %rax, %rax
    jne .Lrl_done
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
    push %rdi                     # save the word pointer
    push %rsi                     # save the word length
    # Find and Match compare plain forms, so a search for "la"
    # finds "(la" and "fee" finds "fée"; every other command
    # compares words exactly, so "-2" stays distinct from "2".
    lea cmd_buf(%rip), %rdi
    lea cmd_find(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lrl_find_plain
    lea cmd_buf(%rip), %rdi
    lea cmd_match(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lrl_find_plain
    # Not Find or Match: exact.
    pop %rsi                      # word length
    pop %rdi                      # word pointer
    call word_in_list
    jmp .Lrl_found_checked
.Lrl_find_plain:
    pop %rsi
    pop %rdi
    call word_in_list_plain
.Lrl_found_checked:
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
    .quad cmd_list, cmd_list_fn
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
    .quad cmd_fetch, cmd_fetch_fn
    .quad cmd_post, cmd_post_fn
    .quad cmd_read, cmd_read_fn
    .quad cmd_match, cmd_match_fn
    .quad cmd_run, cmd_run_fn
    .quad cmd_debug, cmd_debug_fn
    .quad cmd_take, cmd_take_fn
    .quad cmd_sum, cmd_sum_fn
    .quad cmd_bytes, cmd_bytes_fn
    .quad cmd_length, cmd_length_fn
    .quad cmd_codes, cmd_codes_fn
    .quad cmd_copy, cmd_copy_fn
    .quad cmd_hash, cmd_hash_fn
    .quad cmd_encode, cmd_encode_fn
    .quad cmd_decode, cmd_decode_fn
    .quad cmd_random, cmd_random_fn
    .quad cmd_point, cmd_point_fn
    .quad cmd_verify, cmd_verify_fn
    .quad cmd_subtract, cmd_subtract_fn
    .quad cmd_days, cmd_days_fn
    .quad cmd_format, cmd_format_fn
    .quad cmd_weekday, cmd_weekday_fn
    .quad 0, 0
    .section .text

# Command handlers. Each one reads the directive from the globals:
# d_words_ptr/d_words_len/d_nwords (the rest words),
# d_found_ptr/d_found_len/d_nfound (the found words),
# d_rest/d_rest_len (the rest words joined with single spaces).
# The ones marked "not built yet" jump to cmd_unknown for now and
# are filled in by later pieces.

# tmp_items and part_items: scratch arrays for building new lists.
# Like the working list, they are heap arrays that grow with it:
# every list array holds list_cap slots.
    .section .bss
    .align 8
tmp_items:
    .skip 8
part_items:
    .skip 8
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
    mov cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    push %rcx
    push %rdx
    call ask_item_matches
    pop %rdx
    pop %rcx
    test %rax, %rax
    je .Lkeep_next
    mov cur_items(%rip), %rax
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
    # `Remove [key] from [file].db` drops the record with that key
    # from the store: the word `from` marks the form.
    lea str_kw_from(%rip), %rdi
    mov $4, %rsi
    call db_keyword
    cmp $0, %rax
    jl .Lremove_plain
    push %rax                     # save the `from` index
    inc %rax
    cmp d_nwords(%rip), %rax
    jae .Lremove_plain_pop       # `from` is the last word: old form
    lea d_words_ptr(%rip), %rcx
    mov (%rcx,%rax,8), %rdi
    lea d_words_len(%rip), %rcx
    mov (%rcx,%rax,8), %rsi
    lea str_db_ext(%rip), %rdx
    mov $3, %rcx
    call ends_with
    test %rax, %rax
    je .Lremove_plain_pop        # not a .db name: old form
    # The key is the words before `from`, joined with single spaces.
    mov (%rsp), %rdi
    call db_join_words
    test %rdx, %rdx
    je .Lremove_no_key_pop
    push %rdx                     # save the key length
    mov 8(%rsp), %rax             # the `from` index
    inc %rax
    lea d_words_ptr(%rip), %rcx
    mov (%rcx,%rax,8), %rdi      # name pointer
    lea d_words_len(%rip), %rcx
    mov (%rcx,%rax,8), %rsi      # name length
    lea sep_buf(%rip), %rdx      # key pointer
    mov (%rsp), %rcx              # key length
    add $16, %rsp
    call db_remove_record
    ret
.Lremove_no_key_pop:
    add $8, %rsp                  # drop the `from` index
    call set_last_answer_neither
    lea msg_db_no_remove(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    mov d_rest_len(%rip), %rdx
    call print_str
    call print_newline
    ret
.Lremove_plain_pop:
    add $8, %rsp                  # drop the `from` index
.Lremove_plain:
    cmpq $0, d_nfound(%rip)
    je .Lremove_done
    xor %rcx, %rcx
    xor %rdx, %rdx
.Lremove_loop:
    cmp cur_count(%rip), %rcx
    jae .Lremove_finish
    mov cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    push %rcx
    push %rdx
    call ask_item_matches
    pop %rdx
    pop %rcx
    test %rax, %rax
    jne .Lremove_next
    mov cur_items(%rip), %rax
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
    # `Find [key] in [file].db` finds one record by its key, using
    # the store's index: the word `in` marks the form.
    lea str_kw_in(%rip), %rdi
    mov $2, %rsi
    call db_keyword
    cmp $0, %rax
    jl .Lfind_plain
    push %rax                     # save the `in` index
    inc %rax
    cmp d_nwords(%rip), %rax
    jae .Lfind_plain_pop         # `in` is the last word: old form
    lea d_words_ptr(%rip), %rcx
    mov (%rcx,%rax,8), %rdi
    lea d_words_len(%rip), %rcx
    mov (%rcx,%rax,8), %rsi
    lea str_db_ext(%rip), %rdx
    mov $3, %rcx
    call ends_with
    test %rax, %rax
    je .Lfind_plain_pop          # not a .db name: old form
    # The key is the words before `in`, joined with single spaces.
    mov (%rsp), %rdi
    call db_join_words
    test %rdx, %rdx
    je .Lfind_no_key_pop
    push %rdx                     # save the key length
    mov 8(%rsp), %rax             # the `in` index
    inc %rax
    lea d_words_ptr(%rip), %rcx
    mov (%rcx,%rax,8), %rdi      # name pointer
    lea d_words_len(%rip), %rcx
    mov (%rcx,%rax,8), %rsi      # name length
    lea sep_buf(%rip), %rdx      # key pointer
    mov (%rsp), %rcx              # key length
    add $16, %rsp
    call db_find_record
    ret
.Lfind_no_key_pop:
    add $8, %rsp                  # drop the `in` index
    call set_last_answer_neither
    lea msg_db_no_find(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    mov d_rest_len(%rip), %rdx
    call print_str
    call print_newline
    ret
.Lfind_plain_pop:
    add $8, %rsp                  # drop the `in` index
.Lfind_plain:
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
    mov cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    push %rbx
    push %r14
    push %r15
    call ask_item_matches_plain
    pop %r15
    pop %r14
    pop %rbx
    test %rax, %rax
    je .Lfind_next
    mov cur_items(%rip), %rax
    mov (%rax,%r14,8), %rcx
    mov tmp_items(%rip), %rax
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
    mov tmp_items(%rip), %rax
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
    call ask_show_matches_plain
    ret
cmd_first_fn:
    # The first item of the list.
    mov cur_count(%rip), %rax
    test %rax, %rax
    je .Lfirst_done
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rcx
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
    mov cur_items(%rip), %rax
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
    # `Count in [file].db` counts the records in a store, from its index.
    cmpq $2, d_nwords(%rip)
    jb .Lcount_plain
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    lea str_kw_in(%rip), %rdx
    mov $2, %rcx
    call memeq_ci
    test %rax, %rax
    je .Lcount_plain
    lea d_words_ptr(%rip), %rax
    mov 8(%rax), %rdi
    lea d_words_len(%rip), %rax
    mov 8(%rax), %rsi
    lea str_db_ext(%rip), %rdx
    mov $3, %rcx
    call ends_with
    test %rax, %rax
    je .Lcount_plain
    lea d_words_ptr(%rip), %rax
    mov 8(%rax), %rdi
    lea d_words_len(%rip), %rax
    mov 8(%rax), %rsi
    call db_count_records
    ret
.Lcount_plain:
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
    mov cur_items(%rip), %rsi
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
    mov cur_items(%rip), %rdx
    mov (%rdx), %rax              # rax = first item
    mov %rax, last_ans(%rip)
    # Shift the rest down by one.
    mov cur_count(%rip), %rcx
    dec %rcx                      # rcx = new count
    xor %rbx, %rbx                # rbx = index
.Ltake_shift:
    cmp %rcx, %rbx
    jae .Ltake_shifted
    mov cur_items(%rip), %rax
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
    push %rax                     # the answer, across the ensure
    call list_ensure_one
    test %rax, %rax
    jne .Ltake_full
    pop %rax                      # the answer
    mov cur_count(%rip), %rcx
    mov cur_items(%rip), %rdx
    mov %rax, (%rdx,%rcx,8)
    inc %rcx
    mov %rcx, cur_count(%rip)
    jmp .Ltake_done
.Ltake_full:
    pop %rax                      # drop the answer
    jmp .Ltake_done               # a full list takes nothing, like Add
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rcx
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
    cmp mem_entry_limit(%rip), %rax
    ja .Lbytes_big
    mov %rax, %rdi
    call list_ensure_room         # room for the bytes, in both lists
    mov cur_count(%rip), %rbx     # rbx = item count
    xor %rcx, %rcx                # rcx = item index
    xor %r13, %r13                # r13 = output position in tmp_items
.Lbytes_loop:
    cmp %rbx, %rcx
    jae .Lbytes_done
    mov cur_items(%rip), %rax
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
    mov tmp_items(%rip), %rdx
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
    mov tmp_items(%rip), %rax
    mov cur_items(%rip), %rdx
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
    mov (%rax,%rcx,8), %r12       # r12 = the item
    mov V_ITEMS(%r12), %rax
    test %rax, %rax
    jne .Llen_list
    # A word: its length in characters, not bytes. The text is
    # UTF-8, so "café" is 4 characters, not 5 bytes: count the
    # lead bytes (see utf8_char_count).
    push %rcx
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = byte length
    mov %rax, %rsi
    lea scratch1(%rip), %rdi
    call utf8_char_count          # rax = character count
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
    mov cur_items(%rip), %rdx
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
    mov cur_items(%rip), %rax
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
    cmp mem_entry_limit(%rip), %rdx
    ja .Lcodes_big
    # Make room for the new position, growing the arrays first.
    cmp list_cap(%rip), %rdx
    jbe .Lcodes_room
    push %rcx
    push %rdx
    mov %rdx, %rdi
    call list_ensure_room
    pop %rdx
    pop %rcx
.Lcodes_room:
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
    mov tmp_items(%rip), %rdx
    mov %rax, (%rdx,%r13,8)
    inc %r13
    inc %r14
    jmp .Lcodes_bytes
.Lcodes_next:
    inc %rcx
    jmp .Lcodes_loop
.Lcodes_done:
    # Copy tmp_items back into the working list.
    mov tmp_items(%rip), %rax
    mov cur_items(%rip), %rdx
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
# The SHA-256 round constants (the cube roots of the first 64
# primes) and the starting hash values (the square roots of the
# first 8 primes).
    .section .rodata
    .align 4
hash_k:
    .long 0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5
    .long 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5
    .long 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3
    .long 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174
    .long 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc
    .long 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da
    .long 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7
    .long 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967
    .long 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13
    .long 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85
    .long 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3
    .long 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070
    .long 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5
    .long 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3
    .long 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208
    .long 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
hash_h0:
    .long 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
    .long 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
    .section .text

# hash_state/hash_w: the running hash (8 words) and the message
# schedule (64 words) while a Hash runs.
    .section .bss
    .align 8
hash_state:
    .skip 32
hash_w:
    .skip 256
    .section .text

# cmd_hash_fn: SHA-256 of the working list's bytes. A number item
# 0-255 is one byte; a text item contributes its bytes, read
# straight from the value's text, not through the 8 KB scratch
# buffer, so a long text hashes whole. The result is the 32-byte
# digest as a list of 32 numbers, and the last answer too. A
# number outside 0-255, or an item that is neither a number nor
# text (a nested list, a non-whole number), is a failure: neither
# AND the message, and the list is unchanged.
cmd_hash_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # Phase 1: how long is the input, in bytes? A number item is
    # one byte; a text item is its text length. A nested list is
    # a failure. A number is told by its history ("number"): the
    # same mark the parser, the JSON reader, and int_value put on
    # numbers. A number that is not a whole integer, or whose
    # digits (past the sign and leading zeros) are more than
    # three, cannot be a byte: more than three digits is over
    # 999, and a whole integer under 1000 cannot overflow the read.
    xor %r13, %r13                # r13 = total input length
    xor %rbx, %rbx                # rbx = item index
.Lhash_len:
    cmp cur_count(%rip), %rbx
    jae .Lhash_alloc
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %r12       # r12 = the item
    mov V_ITEMS(%r12), %rax
    test %rax, %rax
    jne .Lhash_bad
    lea hist_number(%rip), %rax
    cmp %rax, V_HIST(%r12)
    jne .Lhash_len_text
    # A number: read it, check it is whole, short, and 0-255.
    push %rbx
    push %r13
    mov %r12, %rdi
    call value_to_int             # rax = number, rdx = 1 or 0
    pop %r13
    pop %rbx
    test %rdx, %rdx
    je .Lhash_bad
    mov %rax, %r14                # r14 = the number
    mov V_TEXT(%r12), %rdi
    call strlen                   # rax = text length
    mov %rax, %rcx                # rcx = length
    xor %rdx, %rdx                # rdx = position
    movzbq (%rdi), %rax
    cmp $'-', %rax
    je .Lhash_sign
    cmp $'+', %rax
    jne .Lhash_zeros
.Lhash_sign:
    inc %rdx
.Lhash_zeros:
    cmp %rcx, %rdx
    jae .Lhash_digits_done
    cmpb $'0', (%rdi,%rdx,1)
    jne .Lhash_digits_done
    inc %rdx
    jmp .Lhash_zeros
.Lhash_digits_done:
    mov %rcx, %rax
    sub %rdx, %rax                # rax = digits past sign and zeros
    cmp $3, %rax
    ja .Lhash_bad
    cmp $0, %r14
    jl .Lhash_bad
    cmp $255, %r14
    ja .Lhash_bad
    inc %r13
    jmp .Lhash_len_next
.Lhash_len_text:
    mov V_TEXT(%r12), %rdi
    call strlen
    add %rax, %r13
.Lhash_len_next:
    inc %rbx
    jmp .Lhash_len
.Lhash_alloc:
    # Phase 2: a buffer for the input plus its padding (at most
    # 72 more bytes: 0x80, zeros to 56 mod 64, and the 8-byte
    # bit length).
    mov %r13, %r14                # r14 = original total length
    lea 72(%r13), %rdi
    call alloc
    mov %rax, %rbp                # rbp = input buffer
    # Phase 3: fill the buffer. A number is one byte; a text item
    # is copied whole from its own text.
    xor %r15, %r15                # r15 = position in the buffer
    xor %rbx, %rbx                # rbx = item index
.Lhash_fill:
    cmp cur_count(%rip), %rbx
    jae .Lhash_pad
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %r12       # r12 = the item
    lea hist_number(%rip), %rax
    cmp %rax, V_HIST(%r12)
    jne .Lhash_fill_text
    push %rbx
    push %r13
    push %r15
    mov %r12, %rdi
    call value_to_int             # rax = the byte
    pop %r15
    pop %r13
    pop %rbx
    lea (%rbp,%r15,1), %rdx
    mov %al, (%rdx)
    inc %r15
    jmp .Lhash_fill_next
.Lhash_fill_text:
    mov V_TEXT(%r12), %rdi
    call strlen                   # rax = text length
    lea (%rbp,%r15,1), %rdi
    mov V_TEXT(%r12), %rsi
    mov %rax, %rdx
    push %rbx
    push %r13
    push %r15
    push %rax
    call memcpy
    pop %rax
    pop %r15
    pop %r13
    pop %rbx
    add %rax, %r15
.Lhash_fill_next:
    inc %rbx
    jmp .Lhash_fill
.Lhash_pad:
    # Phase 4: pad. 0x80, then zeros until the length is 56 mod
    # 64, then the bit length as 8 big-endian bytes.
    movb $0x80, (%rbp,%r13,1)
    inc %r13
.Lhash_pad_zero:
    mov %r13, %rax
    and $63, %rax
    cmp $56, %rax
    je .Lhash_pad_len
    movb $0, (%rbp,%r13,1)
    inc %r13
    jmp .Lhash_pad_zero
.Lhash_pad_len:
    mov %r14, %rax
    shl $3, %rax                  # rax = bit length
    xor %rbx, %rbx                # rbx = byte index 0..7
.Lhash_pad_len_loop:
    cmp $8, %rbx
    jae .Lhash_pad_done
    mov %rbx, %rdx
    shl $3, %rdx                  # rdx = 8 * index
    mov $56, %rcx
    sub %rdx, %rcx                # rcx = 56 - 8 * index
    mov %rax, %rdx                # rdx = bit length
    shr %cl, %rdx                 # rdx = bit length >> shift
    and $0xFF, %rdx
    lea (%rbp,%r13,1), %rsi
    mov %dl, (%rsi,%rbx,1)
    inc %rbx
    jmp .Lhash_pad_len_loop
.Lhash_pad_done:
    add $8, %r13                  # r13 = padded length
    # Phase 5: the starting hash values. The value goes in edx,
    # not eax: the lea below writes the address into rax, and eax
    # is the low half of rax, so loading into eax would store the
    # address instead of the value.
    xor %rcx, %rcx
.Lhash_init:
    cmp $8, %rcx
    jae .Lhash_blocks
    lea hash_h0(%rip), %rax
    mov (%rax,%rcx,4), %edx
    lea hash_state(%rip), %rax
    mov %edx, (%rax,%rcx,4)
    inc %rcx
    jmp .Lhash_init
.Lhash_blocks:
    # Phase 6: one compression per 64-byte block.
    xor %r15, %r15                # r15 = block offset
.Lhash_block:
    cmp %r13, %r15
    jae .Lhash_out
    # w[0..15]: big-endian words from the block.
    xor %rcx, %rcx                # rcx = word index 0..15
.Lhash_w16:
    cmp $16, %rcx
    jae .Lhash_w_sched
    lea (%rbp,%r15,1), %rax
    mov %rcx, %rdx
    shl $2, %rdx                  # rdx = 4 * index
    add %rdx, %rax                # rax = block + 4 * index
    movzbq (%rax), %rdx
    shl $24, %rdx
    movzbq 1(%rax), %rsi
    shl $16, %rsi
    or %rsi, %rdx
    movzbq 2(%rax), %rsi
    shl $8, %rsi
    or %rsi, %rdx
    movzbq 3(%rax), %rsi
    or %rsi, %rdx
    lea hash_w(%rip), %rax
    mov %edx, (%rax,%rcx,4)
    inc %rcx
    jmp .Lhash_w16
.Lhash_w_sched:
    # w[16..63]: w[i] = w[i-16] + s0 + w[i-7] + s1, where
    # s0 = rotr(w[i-15],7) ^ rotr(w[i-15],18) ^ (w[i-15]>>3)
    # and s1 = rotr(w[i-2],17) ^ rotr(w[i-2],19) ^ (w[i-2]>>10).
    mov $16, %rcx                # rcx = word index
.Lhash_w_loop:
    cmp $64, %rcx
    jae .Lhash_compress
    lea hash_w(%rip), %rax
    mov -60(%rax,%rcx,4), %edx   # edx = w[i-15]
    mov %edx, %esi
    rorl $7, %esi
    mov %edx, %edi
    rorl $18, %edi
    xor %edi, %esi
    mov %edx, %edi
    shrl $3, %edi
    xor %edi, %esi                # esi = s0
    mov -8(%rax,%rcx,4), %edx    # edx = w[i-2]
    mov %edx, %edi
    rorl $17, %edi
    mov %edx, %r8d
    rorl $19, %r8d
    xor %r8d, %edi
    mov %edx, %r8d
    shrl $10, %r8d
    xor %r8d, %edi                # edi = s1
    mov -64(%rax,%rcx,4), %edx   # edx = w[i-16]
    add %esi, %edx                # + s0
    add -28(%rax,%rcx,4), %edx   # + w[i-7]
    add %edi, %edx                # + s1
    mov %edx, (%rax,%rcx,4)      # w[i]
    inc %rcx
    jmp .Lhash_w_loop
.Lhash_compress:
    # The 64 rounds. a..h live in r8d, r9d, r10d, r11d, r14d,
    # ebx, esi, edi; the round is r12; eax, ecx, edx are temps.
    lea hash_state(%rip), %rax
    mov (%rax), %r8d              # a
    mov 4(%rax), %r9d             # b
    mov 8(%rax), %r10d            # c
    mov 12(%rax), %r11d           # d
    mov 16(%rax), %r14d           # e
    mov 20(%rax), %ebx            # f
    mov 24(%rax), %esi            # g
    mov 28(%rax), %edi            # h
    xor %r12, %r12                # r12 = round 0..63
.Lhash_round:
    cmp $64, %r12
    jae .Lhash_add
    # temp1 = h + S1 + ch + K[i] + w[i], where
    # S1 = rotr(e,6)^rotr(e,11)^rotr(e,25) and
    # ch = (e&f) ^ (~e&g).
    mov %r14d, %eax
    rorl $6, %eax
    mov %r14d, %ecx
    rorl $11, %ecx
    xor %ecx, %eax
    mov %r14d, %ecx
    rorl $25, %ecx
    xor %ecx, %eax                # eax = S1
    mov %r14d, %ecx
    and %ebx, %ecx                # ecx = e&f
    mov %r14d, %edx
    not %edx                      # edx = ~e
    and %esi, %edx                # edx = ~e&g
    xor %edx, %ecx                # ecx = ch
    add %ecx, %eax                # eax = S1 + ch
    add %edi, %eax                # + h
    lea hash_k(%rip), %rdx
    add (%rdx,%r12,4), %eax       # + K[i]
    lea hash_w(%rip), %rdx
    add (%rdx,%r12,4), %eax       # + w[i]: eax = temp1
    # temp2 = S0 + maj, where S0 = rotr(a,2)^rotr(a,13)^rotr(a,22)
    # and maj = (a&b)^(a&c)^(b&c).
    mov %r8d, %edx
    rorl $2, %edx
    mov %r8d, %ecx
    rorl $13, %ecx
    xor %ecx, %edx
    mov %r8d, %ecx
    rorl $22, %ecx
    xor %ecx, %edx                # edx = S0
    push %rax                     # save temp1
    mov %r8d, %eax
    and %r9d, %eax                # eax = a&b
    mov %r8d, %ecx
    and %r10d, %ecx               # ecx = a&c
    xor %ecx, %eax
    mov %r9d, %ecx
    and %r10d, %ecx               # ecx = b&c
    xor %ecx, %eax                # eax = maj
    add %edx, %eax                # eax = temp2
    mov %eax, %edx                # edx = temp2
    pop %rax                      # rax = temp1
    # Rotate: h=g, g=f, f=e, e=d+temp1, d=c, c=b, b=a,
    # a=temp1+temp2.
    mov %esi, %edi                # h = g
    mov %ebx, %esi                # g = f
    mov %r14d, %ebx               # f = e
    mov %r11d, %ecx
    add %eax, %ecx                # ecx = d + temp1
    mov %ecx, %r14d               # e = d + temp1
    mov %r10d, %r11d              # d = c
    mov %r9d, %r10d               # c = b
    mov %r8d, %r9d                # b = a
    add %edx, %eax                # eax = temp1 + temp2
    mov %eax, %r8d                # a = temp1 + temp2
    inc %r12
    jmp .Lhash_round
.Lhash_add:
    # Add the round values back into the running hash.
    lea hash_state(%rip), %rax
    add %r8d, (%rax)
    add %r9d, 4(%rax)
    add %r10d, 8(%rax)
    add %r11d, 12(%rax)
    add %r14d, 16(%rax)
    add %ebx, 20(%rax)
    add %esi, 24(%rax)
    add %edi, 28(%rax)
    add $64, %r15
    jmp .Lhash_block
.Lhash_out:
    # Phase 7: the digest, big-endian per state word, as 32
    # number values in tmp_items, then into the working list.
    xor %ebp, %ebp                # ebp = digest position 0..31
    xor %rbx, %rbx                # rbx = word index 0..7
.Lhash_out_word:
    cmp $8, %rbx
    jae .Lhash_out_done
    lea hash_state(%rip), %rax
    mov (%rax,%rbx,4), %r14d      # r14d = the word
    mov $24, %r15                 # r15 = shift 24, 16, 8, 0
.Lhash_out_byte:
    cmp $0, %r15
    jl .Lhash_out_next
    mov %r14d, %eax
    mov %r15, %rcx
    shr %cl, %eax
    and $0xFF, %eax
    push %rbx
    push %r14
    push %r15
    push %rbp
    mov %rax, %rdi
    call int_value                # rax = the byte as a value
    pop %rbp
    pop %r15
    pop %r14
    pop %rbx
    mov tmp_items(%rip), %rdx
    mov %rax, (%rdx,%rbp,8)
    inc %rbp
    sub $8, %r15
    jmp .Lhash_out_byte
.Lhash_out_next:
    inc %rbx
    jmp .Lhash_out_word
.Lhash_out_done:
    mov tmp_items(%rip), %rax
    mov cur_items(%rip), %rdx
    mov $32, %rcx
    xor %rbx, %rbx
.Lhash_copy:
    cmp %rcx, %rbx
    jae .Lhash_copied
    mov (%rax,%rbx,8), %rsi
    mov %rsi, (%rdx,%rbx,8)
    inc %rbx
    jmp .Lhash_copy
.Lhash_copied:
    mov %rcx, cur_count(%rip)
    # The last answer is the digest as a list value, in a fresh
    # array (value_new_list keeps the array pointer it is given).
    mov $256, %rdi                # 32 * 8 bytes
    call alloc
    mov %rax, %r12                # r12 = fresh array
    xor %rbx, %rbx
.Lhash_ans_copy:
    cmp $32, %rbx
    jae .Lhash_ans_built
    mov tmp_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    mov %rcx, (%r12,%rbx,8)
    inc %rbx
    jmp .Lhash_ans_copy
.Lhash_ans_built:
    mov %r12, %rdi
    mov $32, %rsi
    lea hist_list(%rip), %rdx
    call value_new_list
    mov %rax, last_ans(%rip)
    jmp .Lhash_ret
.Lhash_bad:
    # The bad item is still in cur_items[rbx]. Print it, then fail.
    push %rbx
    call set_last_answer_neither
    lea msg_no_understand_hash(%rip), %rsi
    call print_cstr
    pop %rbx
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    call print_str
    lea msg_not_byte(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lhash_ret
.Lhash_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# value_text_len: the length of a value's plain text, without
# writing it. A word is its text length; a list is its items'
# lengths plus one space between items. In: rdi = value.
# Out: rax = length.
value_text_len:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12                # r12 = value
    mov V_ITEMS(%r12), %rax
    test %rax, %rax
    je .Lvtl_word
    mov %rax, %rbx                # rbx = items array
    mov V_COUNT(%r12), %r13       # r13 = count
    xor %r14, %r14                # r14 = total length
    xor %rcx, %rcx                # rcx = index
.Lvtl_loop:
    cmp %r13, %rcx
    jae .Lvtl_done
    test %rcx, %rcx
    je .Lvtl_no_space
    inc %r14                      # one space between items
.Lvtl_no_space:
    push %rbx
    push %rcx
    push %r13
    push %r14
    mov (%rbx,%rcx,8), %rdi
    call value_text_len
    pop %r14
    pop %r13
    pop %rcx
    pop %rbx
    add %rax, %r14
    inc %rcx
    jmp .Lvtl_loop
.Lvtl_done:
    mov %r14, %rax
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lvtl_word:
    mov V_TEXT(%r12), %rdi
    call strlen
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# b64url_value: the value of one base64url character.
# In: rdi = the byte. Out: rax = 0..63, rdx = 1 when the byte is
# in the alphabet, 0 when it is not.
b64url_value:
    cmp $'-', %rdi
    je .Lb64v_dash
    cmp $'_', %rdi
    je .Lb64v_under
    # Digits first: '0'-'9' are below 'A', so the uppercase
    # check below would reject them before the digit check ran.
    cmp $'0', %rdi
    jb .Lb64v_no
    cmp $'9', %rdi
    jbe .Lb64v_digit
    cmp $'A', %rdi
    jb .Lb64v_no
    cmp $'Z', %rdi
    jbe .Lb64v_upper
    cmp $'a', %rdi
    jb .Lb64v_no
    cmp $'z', %rdi
    jbe .Lb64v_lower
    jmp .Lb64v_no
.Lb64v_upper:
    sub $'A', %rdi
    mov %rdi, %rax
    mov $1, %rdx
    ret
.Lb64v_lower:
    sub $'a', %rdi
    add $26, %rdi
    mov %rdi, %rax
    mov $1, %rdx
    ret
.Lb64v_digit:
    sub $'0', %rdi
    add $52, %rdi
    mov %rdi, %rax
    mov $1, %rdx
    ret
.Lb64v_dash:
    mov $62, %rax
    mov $1, %rdx
    ret
.Lb64v_under:
    mov $63, %rax
    mov $1, %rdx
    ret
.Lb64v_no:
    xor %rax, %rax
    xor %rdx, %rdx
    ret

# cmd_encode_fn: base64url of the working list's bytes. A number
# item 0-255 is one byte; a text item contributes its bytes. The
# result is one text value, no padding, and the last answer too.
# A number outside 0-255, or an item that is neither a number nor
# text (a nested list, a non-whole number), is a failure: neither
# AND the message, and the list is unchanged. The byte checks are
# the same as Hash's: a number is told by its history ("number"),
# and a whole integer under 1000 cannot overflow the read, so
# more than three digits past the sign and leading zeros is bad.
cmd_encode_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # Phase 1: how long is the input, in bytes?
    xor %r13, %r13                # r13 = total input length
    xor %rbx, %rbx                # rbx = item index
.Lb64e_len:
    cmp cur_count(%rip), %rbx
    jae .Lb64e_alloc_in
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %r12       # r12 = the item
    mov V_ITEMS(%r12), %rax
    test %rax, %rax
    jne .Lb64e_bad
    lea hist_number(%rip), %rax
    cmp %rax, V_HIST(%r12)
    jne .Lb64e_len_text
    # A number: read it, check it is whole, short, and 0-255.
    push %rbx
    push %r13
    mov %r12, %rdi
    call value_to_int             # rax = number, rdx = 1 or 0
    pop %r13
    pop %rbx
    test %rdx, %rdx
    je .Lb64e_bad
    mov %rax, %r14                # r14 = the number
    mov V_TEXT(%r12), %rdi
    call strlen                   # rax = text length
    mov %rax, %rcx                # rcx = length
    xor %rdx, %rdx                # rdx = position
    movzbq (%rdi), %rax
    cmp $'-', %rax
    je .Lb64e_sign
    cmp $'+', %rax
    jne .Lb64e_zeros
.Lb64e_sign:
    inc %rdx
.Lb64e_zeros:
    cmp %rcx, %rdx
    jae .Lb64e_digits_done
    cmpb $'0', (%rdi,%rdx,1)
    jne .Lb64e_digits_done
    inc %rdx
    jmp .Lb64e_zeros
.Lb64e_digits_done:
    mov %rcx, %rax
    sub %rdx, %rax                # rax = digits past sign and zeros
    cmp $3, %rax
    ja .Lb64e_bad
    cmp $0, %r14
    jl .Lb64e_bad
    cmp $255, %r14
    ja .Lb64e_bad
    inc %r13
    jmp .Lb64e_len_next
.Lb64e_len_text:
    mov V_TEXT(%r12), %rdi
    call strlen
    add %rax, %r13
.Lb64e_len_next:
    inc %rbx
    jmp .Lb64e_len
.Lb64e_alloc_in:
    # Phase 2: a buffer for the input bytes, and fill it.
    mov %r13, %r14                # r14 = total input length
    mov %r13, %rdi
    call alloc
    mov %rax, %rbp                # rbp = input buffer
    xor %r15, %r15                # r15 = position in the buffer
    xor %rbx, %rbx                # rbx = item index
.Lb64e_fill:
    cmp cur_count(%rip), %rbx
    jae .Lb64e_encode
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %r12       # r12 = the item
    lea hist_number(%rip), %rax
    cmp %rax, V_HIST(%r12)
    jne .Lb64e_fill_text
    push %rbx
    push %r13
    push %r15
    mov %r12, %rdi
    call value_to_int             # rax = the byte
    pop %r15
    pop %r13
    pop %rbx
    lea (%rbp,%r15,1), %rdx
    mov %al, (%rdx)
    inc %r15
    jmp .Lb64e_fill_next
.Lb64e_fill_text:
    mov V_TEXT(%r12), %rdi
    call strlen                   # rax = text length
    lea (%rbp,%r15,1), %rdi
    mov V_TEXT(%r12), %rsi
    mov %rax, %rdx
    push %rbx
    push %r13
    push %r15
    push %rax
    call memcpy
    pop %rax
    pop %r15
    pop %r13
    pop %rbx
    add %rax, %r15
.Lb64e_fill_next:
    inc %rbx
    jmp .Lb64e_fill
.Lb64e_encode:
    # Phase 3: encode three bytes at a time into the output.
    # The output is ((total + 2) / 3) * 4 characters, no padding.
    mov %r14, %rax
    add $2, %rax
    xor %rdx, %rdx
    mov $3, %rcx
    div %rcx                      # rax = groups
    imul $4, %rax                 # rax = output length
    mov %rax, %r13                # r13 = output length
    lea 1(%rax), %rdi
    call alloc
    mov %rax, %r12                # r12 = output buffer
    xor %rbx, %rbx                # rbx = input index
    xor %r15, %r15                # r15 = output position
.Lb64e_group:
    cmp %r14, %rbx
    jae .Lb64e_done
    mov %r14, %rax
    sub %rbx, %rax                # rax = bytes left in this group
    mov %rax, %rcx                # rcx = bytes left (1..3)
    movzbq (%rbp,%rbx,1), %r8     # r8 = first byte
    xor %r9, %r9                  # r9 = second byte, 0 when absent
    cmp $2, %rcx
    jb .Lb64e_b2
    movzbq 1(%rbp,%rbx,1), %r9
.Lb64e_b2:
    xor %r10, %r10                # r10 = third byte, 0 when absent
    cmp $3, %rcx
    jb .Lb64e_n
    movzbq 2(%rbp,%rbx,1), %r10
.Lb64e_n:
    # n = first << 16 | second << 8 | third.
    mov %r8, %rax
    shl $16, %rax
    mov %r9, %rdx
    shl $8, %rdx
    or %rdx, %rax
    or %r10, %rax                 # rax = n
    lea b64url_alphabet(%rip), %rdx
    mov %rax, %rcx
    shr $18, %rcx
    and $63, %rcx
    movzbq (%rdx,%rcx,1), %rcx
    mov %cl, (%r12,%r15,1)
    inc %r15
    mov %rax, %rcx
    shr $12, %rcx
    and $63, %rcx
    movzbq (%rdx,%rcx,1), %rcx
    mov %cl, (%r12,%r15,1)
    inc %r15
    # A group of one byte gives 2 characters, of two gives 3.
    mov %r14, %rcx
    sub %rbx, %rcx                # rcx = bytes left again
    cmp $2, %rcx
    jb .Lb64e_next
    mov %rax, %rcx
    shr $6, %rcx
    and $63, %rcx
    movzbq (%rdx,%rcx,1), %rcx
    mov %cl, (%r12,%r15,1)
    inc %r15
    mov %r14, %rcx
    sub %rbx, %rcx
    cmp $3, %rcx
    jb .Lb64e_next
    mov %rax, %rcx
    and $63, %rcx
    movzbq (%rdx,%rcx,1), %rcx
    mov %cl, (%r12,%r15,1)
    inc %r15
.Lb64e_next:
    add $3, %rbx
    jmp .Lb64e_group
.Lb64e_done:
    movb $0, (%r12,%r13,1)
    mov %r12, %rdi
    mov %r13, %rsi
    lea hist_encoded(%rip), %rdx
    call value_new_word           # rax = the encoded text value
    mov cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
    mov %rax, last_ans(%rip)
    jmp .Lb64e_ret
.Lb64e_bad:
    # The bad item is still in cur_items[rbx]. Print it, then fail.
    push %rbx
    call set_last_answer_neither
    lea msg_no_understand_encode(%rip), %rsi
    call print_cstr
    pop %rbx
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    call print_str
    lea msg_not_byte(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lb64e_ret
.Lb64e_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cmd_decode_fn: base64url back to bytes. The input is the working
# list's text (all items' texts joined, with nothing between
# them). Trailing '=' padding is accepted or not; missing padding
# is filled in. The result is the list of byte numbers, and the
# last answer too. A character outside the alphabet, or a length
# that cannot decode, is a failure: neither AND the message, and
# the list is unchanged. More bytes than the list can hold is a
# failure too, the same as Codes.
cmd_decode_fn:
    push %rbx
    # `Decode cbor` decodes CBOR instead of base64url: the word
    # cbor among the rest words picks the CBOR path.
    xor %rbx, %rbx                # rbx = word index
.Lb64d_cbor_scan:
    cmp d_nwords(%rip), %rbx
    jae .Lb64d_cbor_no
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea str_cbor(%rip), %rdx
    mov $4, %rcx
    call memeq_ci                 # rax = 1 when this word is 'cbor'
    test %rax, %rax
    jne .Lb64d_cbor_yes
    inc %rbx
    jmp .Lb64d_cbor_scan
.Lb64d_cbor_yes:
    pop %rbx
    jmp cmd_decode_cbor_fn
.Lb64d_cbor_no:
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # Phase 1: how long is the input text? Add up each item's
    # plain-text length, then take a buffer that big and fill it.
    xor %r13, %r13                # r13 = total input length
    xor %rbx, %rbx                # rbx = item index
.Lb64d_len:
    cmp cur_count(%rip), %rbx
    jae .Lb64d_alloc_in
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    push %rbx
    push %r13
    call value_text_len           # rax = the item's text length
    pop %r13
    pop %rbx
    add %rax, %r13
    inc %rbx
    jmp .Lb64d_len
.Lb64d_alloc_in:
    lea 1(%r13), %rdi
    call alloc
    mov %rax, %rbp                # rbp = input buffer
    xor %r15, %r15                # r15 = position in the buffer
    xor %rbx, %rbx                # rbx = item index
.Lb64d_fill:
    cmp cur_count(%rip), %rbx
    jae .Lb64d_strip
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %r12       # r12 = the item
    lea (%rbp,%r15,1), %rsi
    mov %r13, %rdx
    sub %r15, %rdx
    inc %rdx                      # room left, plus the null
    mov %r12, %rdi
    push %rbx
    push %r13
    push %r15
    call value_text               # rax = length written
    pop %r15
    pop %r13
    pop %rbx
    add %rax, %r15
    inc %rbx
    jmp .Lb64d_fill
.Lb64d_strip:
    # Phase 2: drop trailing '=' padding, then check the length:
    # one character left over in the last group cannot decode.
    cmp $0, %r13
    je .Lb64d_count
    mov %r13, %rax
    dec %rax
    cmpb $'=', (%rbp,%rax,1)
    jne .Lb64d_count
    dec %r13
    jmp .Lb64d_strip
.Lb64d_count:
    mov %r13, %rax
    and $3, %rax
    cmp $1, %rax
    je .Lb64d_bad
    # Phase 3: how many bytes come out? Three per full group of
    # four, plus one for a two-character tail, two for three.
    mov %r13, %rax
    shr $2, %rax                  # rax = full groups
    imul $3, %rax                 # rax = bytes from full groups
    mov %r13, %rdx
    and $3, %rdx                  # rdx = tail characters (0, 2, 3)
    cmp $2, %rdx
    je .Lb64d_tail1
    cmp $3, %rdx
    je .Lb64d_tail2
    jmp .Lb64d_sized
.Lb64d_tail1:
    inc %rax
    jmp .Lb64d_sized
.Lb64d_tail2:
    add $2, %rax
.Lb64d_sized:
    mov %rax, %r14                # r14 = output byte count
    cmp mem_entry_limit(%rip), %r14
    ja .Lb64d_big
    mov %r14, %rdi
    call list_ensure_room         # room for the bytes, in both lists
    # Phase 4: decode four characters at a time. The values are
    # shifted into n six bits at a time; a short last group is
    # shifted up to a full 24 bits, and only its real bytes are
    # kept. rbx = input index, r12 = output position in
    # tmp_items, r13 = input length, r14 = output byte count,
    # rbp = input buffer, r15 = n.
    xor %rbx, %rbx                # rbx = input index
    xor %r12, %r12                # r12 = output position
.Lb64d_group:
    cmp %r13, %rbx
    jae .Lb64d_done
    xor %r15, %r15                # r15 = n, built six bits at a time
    xor %rcx, %rcx                # rcx = characters in this group
.Lb64d_chars:
    mov %rbx, %rax
    add %rcx, %rax
    cmp %r13, %rax
    jae .Lb64d_emit
    cmp $4, %rcx
    jae .Lb64d_emit
    lea (%rbp,%rbx,1), %rax
    movzbq (%rax,%rcx,1), %rdi
    push %rbx
    push %rcx
    push %r12
    push %r13
    push %r14
    push %r15
    call b64url_value             # rax = value, rdx = 1 or 0
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rcx
    pop %rbx
    test %rdx, %rdx
    je .Lb64d_bad
    shl $6, %r15
    or %rax, %r15
    inc %rcx
    jmp .Lb64d_chars
.Lb64d_emit:
    # Shift n up to a full 24 bits, then keep the first
    # (characters - 1) bytes: shifts 16, 8, 0 in turn. The
    # character count stays on the stack until the group is
    # done: .Lb64d_next pops it to move past this group.
    push %rcx                     # characters in this group
    mov $4, %rax
    sub (%rsp), %rax              # rax = missing characters
    imul $6, %rax                 # rax = bits to shift
    mov %rax, %rcx
    shl %cl, %r15
    mov (%rsp), %r14
    dec %r14                      # r14 = bytes in this group
    mov $16, %rdx                 # rdx = shift of the next byte
.Lb64d_emit_loop:
    cmp $0, %r14
    je .Lb64d_next
    mov %r15, %rax
    mov %rdx, %rcx
    shr %cl, %rax
    and $0xFF, %rax
    push %rbx
    push %rcx
    push %rdx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rax, %rdi
    call int_value                # rax = the byte as a value
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rdx
    pop %rcx
    pop %rbx
    mov tmp_items(%rip), %rsi
    mov %rax, (%rsi,%r12,8)
    inc %r12
    sub $8, %rdx
    dec %r14
    jmp .Lb64d_emit_loop
.Lb64d_next:
    # Move past this group. The character count is on the stack:
    # the emit loop's pushes are balanced, so it is on top.
    pop %rcx
    add %rcx, %rbx
    jmp .Lb64d_group
.Lb64d_done:
    # Copy tmp_items back into the working list.
    mov tmp_items(%rip), %rax
    mov cur_items(%rip), %rdx
    mov %r12, %rcx                # rcx = new count
    xor %rbx, %rbx
.Lb64d_copy:
    cmp %rcx, %rbx
    jae .Lb64d_copied
    mov (%rax,%rbx,8), %rsi
    mov %rsi, (%rdx,%rbx,8)
    inc %rbx
    jmp .Lb64d_copy
.Lb64d_copied:
    mov %rcx, cur_count(%rip)
    # The last answer is the decoded bytes as a list value, in a
    # fresh array (value_new_list keeps the array pointer it is
    # given).
    mov %r12, %rdi
    shl $3, %rdi                  # bytes for the array
    test %rdi, %rdi
    jne .Lb64d_ans_alloc
    mov $8, %rdi
.Lb64d_ans_alloc:
    call alloc
    mov %rax, %r12                # r12 = fresh array
    xor %rbx, %rbx
.Lb64d_ans_copy:
    cmp cur_count(%rip), %rbx
    jae .Lb64d_ans_built
    mov tmp_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    mov %rcx, (%r12,%rbx,8)
    inc %rbx
    jmp .Lb64d_ans_copy
.Lb64d_ans_built:
    mov %r12, %rdi
    mov cur_count(%rip), %rsi
    lea hist_list(%rip), %rdx
    call value_new_list
    mov %rax, last_ans(%rip)
    jmp .Lb64d_ret
.Lb64d_big:
    call set_last_answer_neither
    lea msg_bytes_big(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lb64d_ret
.Lb64d_bad:
    # The input text is still in the buffer at rbp. Print it,
    # then fail. set_last_answer_neither keeps the callee-saved
    # registers, so rbp and r13 survive it.
    call set_last_answer_neither
    lea msg_no_understand_decode(%rip), %rsi
    call print_cstr
    mov %r13, %rdx
    lea (%rbp), %rsi
    call print_str
    lea msg_not_b64url(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lb64d_ret
.Lb64d_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# CBOR decode state: the input bytes, their length, the cursor,
# whether the decode has failed, and the nesting depth.
    .section .bss
    .align 8
cbor_buf:
    .skip 8
cbor_len:
    .skip 8
cbor_pos:
    .skip 8
cbor_err:
    .skip 8
cbor_depth:
    .skip 8
    .section .text

# ------------------------------------------------------------------
# UTF-8 text. Text in Ipsum is UTF-8: a character is one code
# point, stored as one to four bytes. Most commands work on bytes
# and need nothing special (UTF-8 is self-synchronising: a byte
# sequence can only match at a character boundary, so byte-wise
# Join, Split, Find, Keep, Sort and Codes are already right, and
# storing and showing text is just moving its bytes). Two places
# do need to know about characters, and every place text enters
# needs to know about validity:
#   - Length counts characters, not bytes (utf8_char_count).
#   - A text cut short at a byte cap must end on a character
#     boundary (utf8_trim_tail, used by url_decode).
#   - Text that is not valid UTF-8 at all fails cleanly with
#     neither AND a message (valid_utf8, used by Open, Read, the
#     program loader, the table store, Fetch, and Accept).
# A lone continuation byte, a truncated sequence, an overlong
# form, or a surrogate is not valid UTF-8, the way Python's
# strict decode rejects them.
# ------------------------------------------------------------------

# valid_utf8: the general name for the strict UTF-8 check. It is
# the same code as cbor_valid_utf8, which CBOR text strings
# already use; both names point at it.
valid_utf8:
# cbor_valid_utf8: is this byte range valid UTF-8?
# In: rdi = pointer, rsi = length. Out: rax = 1 valid, 0 not.
# Preserves the callee-saved registers. A lead byte of 0xC0 or
# 0xC1 is overlong, 0xF5 and up is out of range, and the second
# byte of a 3- or 4-byte sequence is range-checked (E0, ED, F0,
# F4) so overlong forms and surrogates fail, the way Python's
# strict UTF-8 decode fails them.
cbor_valid_utf8:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12                # r12 = pointer
    mov %rsi, %r13                # r13 = length
    xor %rbx, %rbx                # rbx = position
.Lcvu_loop:
    cmp %r13, %rbx
    jae .Lcvu_yes
    movzbq (%r12,%rbx,1), %rax    # rax = the byte
    cmp $0x80, %rax
    jb .Lcvu_adv1                 # ASCII
    cmp $0xC2, %rax
    jb .Lcvu_no                   # 0x80-0xC1: continuation or overlong
    cmp $0xDF, %rax
    jbe .Lcvu_lead2
    cmp $0xEF, %rax
    jbe .Lcvu_lead3
    cmp $0xF4, %rax
    jbe .Lcvu_lead4
    jmp .Lcvu_no                  # 0xF5 and up: out of range
.Lcvu_lead2:
    # Two bytes: no more continuations after the second byte.
    xor %r14, %r14                # r14 = continuations left after it
    mov $0x80, %rdx               # rdx = second byte low
    mov $0xBF, %rcx               # rcx = second byte high
    jmp .Lcvu_check_second
.Lcvu_lead3:
    # Three bytes: one more continuation after the second byte.
    mov $1, %r14
    cmp $0xE0, %rax
    je .Lcvu_e0
    cmp $0xED, %rax
    je .Lcvu_ed
    mov $0x80, %rdx
    mov $0xBF, %rcx
    jmp .Lcvu_check_second
.Lcvu_e0:
    mov $0xA0, %rdx
    mov $0xBF, %rcx
    jmp .Lcvu_check_second
.Lcvu_ed:
    mov $0x80, %rdx
    mov $0x9F, %rcx
    jmp .Lcvu_check_second
.Lcvu_lead4:
    # Four bytes: two more continuations after the second byte.
    mov $2, %r14
    cmp $0xF0, %rax
    je .Lcvu_f0
    cmp $0xF4, %rax
    je .Lcvu_f4
    mov $0x80, %rdx
    mov $0xBF, %rcx
    jmp .Lcvu_check_second
.Lcvu_f0:
    mov $0x90, %rdx
    mov $0xBF, %rcx
    jmp .Lcvu_check_second
.Lcvu_f4:
    mov $0x80, %rdx
    mov $0x8F, %rcx
    jmp .Lcvu_check_second
.Lcvu_check_second:
    # 1 + r14 bytes must follow the lead byte, and the second
    # byte must fall in [rdx, rcx].
    mov %r13, %rax
    sub %rbx, %rax
    dec %rax                      # rax = bytes after the lead byte
    mov %r14, %r8
    inc %r8                       # r8 = bytes needed after the lead
    cmp %r8, %rax
    jb .Lcvu_no
    movzbq 1(%r12,%rbx,1), %rax   # rax = the second byte
    cmp %rdx, %rax
    jb .Lcvu_no
    cmp %rcx, %rax
    ja .Lcvu_no
    add $2, %rbx                  # rbx = past the second byte
.Lcvu_cont:
    test %r14, %r14
    je .Lcvu_loop
    movzbq (%r12,%rbx,1), %rax
    cmp $0x80, %rax
    jb .Lcvu_no
    cmp $0xBF, %rax
    ja .Lcvu_no
    inc %rbx
    dec %r14
    jmp .Lcvu_cont
.Lcvu_adv1:
    inc %rbx
    jmp .Lcvu_loop
.Lcvu_yes:
    mov $1, %rax
    jmp .Lcvu_ret
.Lcvu_no:
    xor %rax, %rax
.Lcvu_ret:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# utf8_char_count: how many characters (code points) are in a byte
# range of valid UTF-8 text. A character is counted at its lead
# byte: every byte that is not a continuation byte (0x80-0xBF)
# starts a character, so the count is the number of lead bytes.
# In: rdi = pointer, rsi = length. Out: rax = character count.
# Preserves the callee-saved registers.
utf8_char_count:
    push %rbx
    push %r12
    mov %rdi, %r12                # r12 = pointer
    mov %rsi, %rbx                # rbx = bytes left
    xor %rax, %rax                # rax = characters so far
.Lucc_loop:
    test %rbx, %rbx
    je .Lucc_done
    movzbq (%r12), %rcx
    cmp $0x80, %rcx
    jb .Lucc_lead                 # ASCII: a character
    cmp $0xBF, %rcx
    jbe .Lucc_cont                # continuation: part of one
.Lucc_lead:
    inc %rax
.Lucc_cont:
    inc %r12
    dec %rbx
    jmp .Lucc_loop
.Lucc_done:
    pop %r12
    pop %rbx
    ret

# utf8_trim_tail: drop an incomplete UTF-8 sequence at the end of
# a byte range, so a text cut short at a byte cap still ends on a
# character boundary. A complete tail is left alone. In: rdi =
# pointer, rsi = length. Out: rax = the length with any incomplete
# tail sequence removed (the input length when the tail is
# complete). Preserves the callee-saved registers.
utf8_trim_tail:
    push %rbx
    push %r12
    mov %rdi, %r12                # r12 = pointer
    mov %rsi, %rbx                # rbx = length left after trimming
    # Count the trailing continuation bytes (at most three matter:
    # a longer run has no lead byte to complete it, and the text is
    # invalid anyway, so the caller's validity check will fail it).
    xor %rcx, %rcx                # rcx = trailing continuations
.Lutt_back:
    test %rbx, %rbx
    je .Lutt_ret
    cmp $3, %rcx
    jae .Lutt_ret
    movzbq -1(%r12,%rbx,1), %rax  # the last byte not yet counted
    cmp $0x80, %rax
    jb .Lutt_ret                  # not a continuation: tail is whole
    cmp $0xBF, %rax
    ja .Lutt_ret
    inc %rcx
    dec %rbx
    jmp .Lutt_back
.Lutt_ret:
    # rbx = the length without the trailing continuations, rcx =
    # how many there were. Only a lead byte of a genuine sequence
    # (0xC2-0xF4) can be a truncation: 0xC0, 0xC1 and 0xF5 and up
    # never start a valid sequence, so they are invalid input, not
    # a cut, and are left for the caller's validity check to fail.
    test %rcx, %rcx
    jne .Lutt_lead
    # No trailing continuations: a bare lead byte at the end is
    # still a cut sequence, so drop it.
    test %rbx, %rbx
    je .Lutt_done
    movzbq -1(%r12,%rbx,1), %rax  # the last byte
    cmp $0xC2, %rax
    jb .Lutt_done
    cmp $0xF4, %rax
    ja .Lutt_done
    dec %rbx
    jmp .Lutt_done
.Lutt_lead:
    # The byte before the continuations is the lead byte.
    test %rbx, %rbx
    je .Lutt_done                 # no lead byte: leave it for the check
    movzbq -1(%r12,%rbx,1), %rax  # the lead byte
    cmp $0xC2, %rax
    jb .Lutt_done                 # not a genuine lead: leave it
    cmp $0xF4, %rax
    ja .Lutt_done
    cmp $0xE0, %rax
    jb .Lutt_need1                # 0xC2-0xDF: one continuation
    cmp $0xF0, %rax
    jb .Lutt_need2                # 0xE0-0xEF: two continuations
    mov $3, %rdx                  # 0xF0-0xF4: three continuations
    jmp .Lutt_check
.Lutt_need1:
    mov $1, %rdx
    jmp .Lutt_check
.Lutt_need2:
    mov $2, %rdx
.Lutt_check:
    cmp %rdx, %rcx
    jae .Lutt_done                # the sequence is complete
    dec %rbx                      # incomplete: drop the lead byte too
.Lutt_done:
    mov %rbx, %rax
    pop %r12
    pop %rbx
    ret

# cbor_decode_value: decode one CBOR value at the cursor.
# Globals: cbor_buf (the input bytes), cbor_len, cbor_pos (the
# cursor), cbor_err (1 when the decode has failed), cbor_depth
# (the nesting depth). Out: rax = the decoded value, or 0 when
# cbor_err is set. Preserves the callee-saved registers.
# Recursive: arrays and maps call it for their items. A claimed
# length is checked against the bytes left before anything is
# allocated for it, so a truncated input claiming a huge array
# fails cleanly instead of running the heap out: every item
# needs at least one byte, every map pair at least two.
cbor_decode_value:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    cmpq $0, cbor_err(%rip)
    jne .Lcbv_err
    mov cbor_depth(%rip), %rax
    cmp $256, %rax
    ja .Lcbv_err                  # too deep
    mov cbor_pos(%rip), %rax
    cmp cbor_len(%rip), %rax
    jae .Lcbv_err                 # truncated
    mov cbor_buf(%rip), %r12      # r12 = input buffer
    movzbq (%r12,%rax,1), %rbx   # rbx = the initial byte
    inc %rax
    mov %rax, cbor_pos(%rip)
    mov %rbx, %rax
    shr $5, %rax
    mov %rax, %r13                # r13 = major type
    mov %rbx, %rax
    and $31, %rax
    mov %rax, %r14                # r14 = additional information
    cmp $31, %r14
    je .Lcbv_err                  # indefinite length
    cmp $24, %r14
    jb .Lcbv_ai_small             # ai < 24: n is ai itself
    je .Lcbv_ai24
    cmp $25, %r14
    je .Lcbv_ai25
    cmp $26, %r14
    je .Lcbv_ai26
    cmp $27, %r14
    je .Lcbv_ai27
    jmp .Lcbv_err                 # ai 28, 29, 30: reserved
.Lcbv_ai_small:
    mov %r14, %r15                # r15 = n
    jmp .Lcbv_have_n
.Lcbv_ai24:
    mov cbor_pos(%rip), %rax
    cmp cbor_len(%rip), %rax
    jae .Lcbv_err
    movzbq (%r12,%rax,1), %r15   # r15 = n, the next byte
    inc %rax
    mov %rax, cbor_pos(%rip)
    jmp .Lcbv_have_n
.Lcbv_ai25:
    mov cbor_pos(%rip), %rax
    add $2, %rax
    cmp cbor_len(%rip), %rax
    ja .Lcbv_err
    mov cbor_pos(%rip), %rax
    movzbq (%r12,%rax,1), %r15
    shl $8, %r15
    movzbq 1(%r12,%rax,1), %rax
    or %rax, %r15                 # r15 = n, two bytes big-endian
    addq $2, cbor_pos(%rip)
    jmp .Lcbv_have_n
.Lcbv_ai26:
    mov cbor_pos(%rip), %rax
    add $4, %rax
    cmp cbor_len(%rip), %rax
    ja .Lcbv_err
    mov cbor_pos(%rip), %rax
    xor %r15, %r15
    mov $4, %rcx
.Lcbv_b4:
    test %rcx, %rcx
    je .Lcbv_b4_done
    shl $8, %r15
    movzbq (%r12,%rax,1), %rdx
    or %rdx, %r15
    inc %rax
    dec %rcx
    jmp .Lcbv_b4
.Lcbv_b4_done:
    mov %rax, cbor_pos(%rip)
    jmp .Lcbv_have_n
.Lcbv_ai27:
    mov cbor_pos(%rip), %rax
    add $8, %rax
    cmp cbor_len(%rip), %rax
    ja .Lcbv_err
    mov cbor_pos(%rip), %rax
    xor %r15, %r15
    mov $8, %rcx
.Lcbv_b8:
    test %rcx, %rcx
    je .Lcbv_b8_done
    shl $8, %r15
    movzbq (%r12,%rax,1), %rdx
    or %rdx, %r15
    inc %rax
    dec %rcx
    jmp .Lcbv_b8
.Lcbv_b8_done:
    mov %rax, cbor_pos(%rip)
    cmp $0, %r15
    jl .Lcbv_err                  # top bit set: over 2^63-1
    jmp .Lcbv_have_n
.Lcbv_have_n:
    cmp $0, %r13
    je .Lcbv_uint
    cmp $1, %r13
    je .Lcbv_nint
    cmp $2, %r13
    je .Lcbv_bytes
    cmp $3, %r13
    je .Lcbv_text
    cmp $4, %r13
    je .Lcbv_array
    cmp $5, %r13
    je .Lcbv_map
    cmp $7, %r13
    je .Lcbv_simple
    jmp .Lcbv_err                 # major 6: tags are not decoded
.Lcbv_uint:
    mov %r15, %rdi
    call int_value                # rax = the number as a value
    jmp .Lcbv_ret
.Lcbv_nint:
    mov %r15, %rax
    not %rax                      # -1 - n
    mov %rax, %rdi
    call int_value
    jmp .Lcbv_ret
.Lcbv_bytes:
    # n bytes must remain; each becomes one number value.
    mov cbor_pos(%rip), %rax
    add %r15, %rax
    cmp cbor_len(%rip), %rax
    ja .Lcbv_err
    mov %r15, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbp                # rbp = items array
    xor %rbx, %rbx                # rbx = byte index
.Lcbv_bytes_loop:
    cmp %r15, %rbx
    jae .Lcbv_bytes_done
    mov cbor_pos(%rip), %rax
    add %rbx, %rax
    movzbq (%r12,%rax,1), %rdi
    call int_value                # rax = the byte as a value
    mov %rax, (%rbp,%rbx,8)
    inc %rbx
    jmp .Lcbv_bytes_loop
.Lcbv_bytes_done:
    mov %r15, %rax
    add %rax, cbor_pos(%rip)
    mov %rbp, %rdi
    mov %r15, %rsi
    lea hist_decoded(%rip), %rdx
    call value_new_list
    jmp .Lcbv_ret
.Lcbv_text:
    # n bytes must remain, and they must be valid UTF-8.
    mov cbor_pos(%rip), %rax
    add %r15, %rax
    cmp cbor_len(%rip), %rax
    ja .Lcbv_err
    mov cbor_pos(%rip), %rbp      # rbp = start of the text
    lea (%r12,%rbp,1), %rdi
    mov %r15, %rsi
    call cbor_valid_utf8          # rax = 1 valid, 0 not
    test %rax, %rax
    je .Lcbv_err
    lea (%r12,%rbp,1), %rdi
    mov %r15, %rsi
    lea hist_decoded(%rip), %rdx
    call value_new_word
    addq %r15, cbor_pos(%rip)
    jmp .Lcbv_ret
.Lcbv_array:
    # n items, each needing at least one byte.
    mov cbor_pos(%rip), %rax
    add %r15, %rax
    cmp cbor_len(%rip), %rax
    ja .Lcbv_err
    mov %r15, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbp                # rbp = items array
    incq cbor_depth(%rip)
    xor %rbx, %rbx                # rbx = item index
.Lcbv_arr_loop:
    cmp %r15, %rbx
    jae .Lcbv_arr_done
    call cbor_decode_value        # rax = the item, or 0 on failure
    test %rax, %rax
    je .Lcbv_arr_fail
    mov %rax, (%rbp,%rbx,8)
    inc %rbx
    jmp .Lcbv_arr_loop
.Lcbv_arr_done:
    decq cbor_depth(%rip)
    mov %rbp, %rdi
    mov %r15, %rsi
    lea hist_decoded(%rip), %rdx
    call value_new_list
    jmp .Lcbv_ret
.Lcbv_arr_fail:
    decq cbor_depth(%rip)
    jmp .Lcbv_err
.Lcbv_map:
    # n pairs, each needing at least two bytes.
    mov cbor_len(%rip), %rax
    sub cbor_pos(%rip), %rax      # rax = bytes left
    shr $1, %rax                  # rax = bytes left / 2
    cmp %rax, %r15
    ja .Lcbv_err
    mov %r15, %rdi
    shl $3, %rdi
    call alloc
    mov %rax, %rbp                # rbp = pairs array
    incq cbor_depth(%rip)
    xor %rbx, %rbx                # rbx = pair index
.Lcbv_map_loop:
    cmp %r15, %rbx
    jae .Lcbv_map_done
    call cbor_decode_value        # rax = the key, or 0 on failure
    test %rax, %rax
    je .Lcbv_map_fail
    push %rax                     # save the key
    call cbor_decode_value        # rax = the value, or 0 on failure
    test %rax, %rax
    je .Lcbv_map_fail_pop
    mov %rax, %r14                # r14 = the value (ai is spent)
    mov $16, %rdi
    call alloc                    # rax = the pair's array
    pop %rcx                      # rcx = the key
    mov %rcx, (%rax)
    mov %r14, 8(%rax)
    mov %rax, %rdi
    mov $2, %rsi
    lea hist_decoded(%rip), %rdx
    call value_new_list           # rax = the [key, value] pair
    mov %rax, (%rbp,%rbx,8)
    inc %rbx
    jmp .Lcbv_map_loop
.Lcbv_map_done:
    decq cbor_depth(%rip)
    mov %rbp, %rdi
    mov %r15, %rsi
    lea hist_decoded(%rip), %rdx
    call value_new_list
    jmp .Lcbv_ret
.Lcbv_map_fail_pop:
    pop %rcx                      # drop the saved key
.Lcbv_map_fail:
    decq cbor_depth(%rip)
    jmp .Lcbv_err
.Lcbv_simple:
    # A simple value: 20 is false, 21 true, 22 null (neither).
    # Anything else, including floats (ai 25, 26, 27) and the
    # unassigned values, is a failure.
    cmp $24, %r14
    je .Lcbv_simple24
    cmp $20, %r14
    je .Lcbv_false
    cmp $21, %r14
    je .Lcbv_true
    cmp $22, %r14
    je .Lcbv_null
    jmp .Lcbv_err
.Lcbv_simple24:
    # The simple value is the next byte, already read as n.
    cmp $20, %r15
    je .Lcbv_false
    cmp $21, %r15
    je .Lcbv_true
    cmp $22, %r15
    je .Lcbv_null
    jmp .Lcbv_err
.Lcbv_false:
    lea str_false(%rip), %rdi
    mov $5, %rsi
    lea hist_logic(%rip), %rdx
    call value_new_word
    jmp .Lcbv_ret
.Lcbv_true:
    lea str_true(%rip), %rdi
    mov $4, %rsi
    lea hist_logic(%rip), %rdx
    call value_new_word
    jmp .Lcbv_ret
.Lcbv_null:
    lea str_neither(%rip), %rdi
    mov $7, %rsi
    lea hist_logic(%rip), %rdx
    call value_new_word
    jmp .Lcbv_ret
.Lcbv_err:
    movq $1, cbor_err(%rip)
    xor %rax, %rax
.Lcbv_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cmd_decode_cbor_fn: `Decode cbor` decodes the working list's
# bytes as one CBOR value (RFC 7049, the WebAuthn subset). A byte
# string becomes a list of byte numbers, a text string a text
# value, an array a list, a map a list of [key, value] pairs,
# true/false the logic values, null neither. The result is the
# decoded value (a list result becomes the working list itself),
# and the last answer too. A non-number item, or a number outside
# 0-255, is a failure, as is any input outside the subset,
# truncated input, or trailing bytes after one complete value:
# neither AND the message, and the list is unchanged. The byte
# checks are the same as Hash's and Encode's: a number is told
# by its history ("number"), and a whole integer under 1000
# cannot overflow the read, so more than three digits past the
# sign and leading zeros is bad.
cmd_decode_cbor_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # Phase 1: the items must be byte numbers; count them.
    xor %r13, %r13                # r13 = total input length
    xor %rbx, %rbx                # rbx = item index
.Lcbor_len:
    cmp cur_count(%rip), %rbx
    jae .Lcbor_alloc_in
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %r12       # r12 = the item
    mov V_ITEMS(%r12), %rax
    test %rax, %rax
    jne .Lcbor_bad
    lea hist_number(%rip), %rax
    cmp %rax, V_HIST(%r12)
    jne .Lcbor_bad
    # A number: read it, check it is whole, short, and 0-255.
    push %rbx
    push %r13
    mov %r12, %rdi
    call value_to_int             # rax = number, rdx = 1 or 0
    pop %r13
    pop %rbx
    test %rdx, %rdx
    je .Lcbor_bad
    mov %rax, %r14                # r14 = the number
    mov V_TEXT(%r12), %rdi
    call strlen                   # rax = text length
    mov %rax, %rcx                # rcx = length
    xor %rdx, %rdx                # rdx = position
    movzbq (%rdi), %rax
    cmp $'-', %rax
    je .Lcbor_sign
    cmp $'+', %rax
    jne .Lcbor_zeros
.Lcbor_sign:
    inc %rdx
.Lcbor_zeros:
    cmp %rcx, %rdx
    jae .Lcbor_digits_done
    cmpb $'0', (%rdi,%rdx,1)
    jne .Lcbor_digits_done
    inc %rdx
    jmp .Lcbor_zeros
.Lcbor_digits_done:
    mov %rcx, %rax
    sub %rdx, %rax                # rax = digits past sign and zeros
    cmp $3, %rax
    ja .Lcbor_bad
    cmp $0, %r14
    jl .Lcbor_bad
    cmp $255, %r14
    ja .Lcbor_bad
    inc %r13
    jmp .Lcbor_len_next
.Lcbor_len_next:
    inc %rbx
    jmp .Lcbor_len
.Lcbor_alloc_in:
    # Phase 2: a buffer for the input bytes, and fill it.
    mov %r13, %r14                # r14 = total input length
    mov %r13, %rdi
    call alloc
    mov %rax, %rbp                # rbp = input buffer
    xor %r15, %r15                # r15 = position in the buffer
    xor %rbx, %rbx                # rbx = item index
.Lcbor_fill:
    cmp cur_count(%rip), %rbx
    jae .Lcbor_decode
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %r12       # r12 = the item
    push %rbx
    push %r13
    push %r15
    mov %r12, %rdi
    call value_to_int             # rax = the byte
    pop %r15
    pop %r13
    pop %rbx
    lea (%rbp,%r15,1), %rdx
    mov %al, (%rdx)
    inc %r15
    inc %rbx
    jmp .Lcbor_fill
.Lcbor_decode:
    # Phase 3: decode one value at the cursor, then check that
    # it used up the whole input: trailing bytes fail.
    mov %rbp, cbor_buf(%rip)
    mov %r14, cbor_len(%rip)
    movq $0, cbor_pos(%rip)
    movq $0, cbor_err(%rip)
    movq $0, cbor_depth(%rip)
    call cbor_decode_value        # rax = the decoded value, or 0
    cmpq $0, cbor_err(%rip)
    jne .Lcbor_bad_cbor
    mov cbor_pos(%rip), %rdx
    cmp cbor_len(%rip), %rdx
    jne .Lcbor_bad_cbor
    test %rax, %rax
    je .Lcbor_bad_cbor
    mov %rax, %r12                # r12 = the decoded value
    mov V_TEXT(%r12), %rax
    test %rax, %rax
    jne .Lcbor_scalar
    # A list result: its items become the working list.
    mov V_ITEMS(%r12), %rax       # rax = items array
    mov V_COUNT(%r12), %rcx       # rcx = count
    # A decoded list becomes the working list, truncated to the
    # entry limit, like Python: the list never holds more than it.
    cmp mem_entry_limit(%rip), %rcx
    jbe .Lcbor_room
    mov mem_entry_limit(%rip), %rcx
.Lcbor_room:
    push %rax
    push %rcx
    mov %rcx, %rdi
    call list_ensure_room
    pop %rcx
    pop %rax
    mov cur_items(%rip), %rdx
    xor %rbx, %rbx
.Lcbor_copy:
    cmp %rcx, %rbx
    jae .Lcbor_copied
    mov (%rax,%rbx,8), %rsi
    mov %rsi, (%rdx,%rbx,8)
    inc %rbx
    jmp .Lcbor_copy
.Lcbor_copied:
    mov %rcx, cur_count(%rip)
    mov %r12, last_ans(%rip)
    jmp .Lcbor_ret
.Lcbor_scalar:
    # A scalar result: the list becomes that one value.
    mov cur_items(%rip), %rax
    mov %r12, (%rax)
    movq $1, cur_count(%rip)
    mov %r12, last_ans(%rip)
    jmp .Lcbor_ret
.Lcbor_bad_cbor:
    call set_last_answer_neither
    lea msg_not_cbor(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lcbor_ret
.Lcbor_bad:
    # The bad item is still in cur_items[rbx]. Print it, then fail.
    push %rbx
    call set_last_answer_neither
    lea msg_no_understand_decode(%rip), %rsi
    call print_cstr
    pop %rbx
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    call print_str
    lea msg_not_byte(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lcbor_ret
.Lcbor_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cmd_random_fn: Random [number] gives that many random bytes as
# a list of numbers (0-255), from the getrandom syscall (318).
# The number is the first whole-number word after Random. The
# result is the list of byte numbers, and the last answer too.
# Zero, negative, non-number, missing, or over 1024 is a failure:
# neither AND the message, and the list is unchanged. getrandom
# is looped until the full count is read: a short read is retried,
# not accepted as enough. The cap is 1024: a challenge needs 32,
# and nothing in this language needs more than a kilobyte of
# random at once.
cmd_random_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # Find the first whole-number word after Random.
    xor %rbx, %rbx                # rbx = word index
.Lrand_scan:
    cmp d_nwords(%rip), %rbx
    jae .Lrand_none
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    call atoi_word                # rax = number, rdx = 1 or 0
    test %rdx, %rdx
    jne .Lrand_found
    inc %rbx
    jmp .Lrand_scan
.Lrand_none:
    # No whole-number word: neither AND the message. With no
    # words at all Random needs a number; otherwise the first
    # word is not a number.
    call set_last_answer_neither
    lea msg_no_understand_random(%rip), %rsi
    call print_cstr
    cmpq $0, d_nwords(%rip)
    jne .Lrand_notnum
    lea msg_random_needs(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lrand_ret
.Lrand_notnum:
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rsi
    lea d_words_len(%rip), %rax
    mov (%rax), %rdx
    call print_str
    lea msg_not_number(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lrand_ret
.Lrand_found:
    # rax = the count, rbx = the word index. Keep the word for
    # the range message, and the count for the range check.
    mov %rax, %r13                # r13 = the count
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %r12       # r12 = the count word
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %r14       # r14 = the count word length
    # A number with more than four digits past the sign and the
    # leading zeros is over the cap whatever atoi wrapped to, so
    # it fails the same way: atoi has no overflow check.
    mov %r12, %rdi
    mov %r14, %rcx
    xor %rdx, %rdx                # rdx = position
    movzbq (%rdi), %rax
    cmp $'-', %rax
    je .Lrand_sign
    cmp $'+', %rax
    jne .Lrand_zeros
.Lrand_sign:
    inc %rdx
.Lrand_zeros:
    cmp %rcx, %rdx
    jae .Lrand_digits_done
    cmpb $'0', (%rdi,%rdx,1)
    jne .Lrand_digits_done
    inc %rdx
    jmp .Lrand_zeros
.Lrand_digits_done:
    mov %rcx, %rax
    sub %rdx, %rax                # rax = digits past sign and zeros
    cmp $4, %rax
    ja .Lrand_range
    cmp $1, %r13
    jl .Lrand_range
    cmp $1024, %r13
    ja .Lrand_range
    jmp .Lrand_read_buf
.Lrand_range:
    call set_last_answer_neither
    lea msg_no_understand_random(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r14, %rdx
    call print_str
    lea msg_random_range(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lrand_ret
.Lrand_read_buf:
    # A buffer for the bytes, filled with getrandom. Loop until
    # the full count is read: a short read is retried, never
    # accepted as enough. EINTR (-4) is retried too; any other
    # error fails.
    mov %r13, %rdi
    call alloc
    mov %rax, %rbp                # rbp = byte buffer
    xor %r15, %r15                # r15 = bytes read so far
.Lrand_read:
    cmp %r13, %r15
    jae .Lrand_build
    mov $318, %rax                # getrandom
    lea (%rbp,%r15,1), %rdi
    mov %r13, %rsi
    sub %r15, %rsi                # bytes still wanted
    xor %rdx, %rdx                # flags 0: block until ready
    syscall
    cmp $0, %rax
    jl .Lrand_syscall_err
    test %rax, %rax
    je .Lrand_read                # no bytes yet: try again
    add %rax, %r15
    jmp .Lrand_read
.Lrand_syscall_err:
    cmp $-4, %rax                 # EINTR: interrupted, try again
    je .Lrand_read
    call set_last_answer_neither
    lea msg_random_failed(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lrand_ret
.Lrand_build:
    # One number value per byte, into tmp_items.
    xor %rbx, %rbx                # rbx = byte index
.Lrand_make:
    cmp %r13, %rbx
    jae .Lrand_done
    movzbq (%rbp,%rbx,1), %rdi
    push %rbx
    push %r13
    call int_value                # rax = the byte as a value
    pop %r13
    pop %rbx
    mov tmp_items(%rip), %rsi
    mov %rax, (%rsi,%rbx,8)
    inc %rbx
    jmp .Lrand_make
.Lrand_done:
    # Copy tmp_items back into the working list.
    mov tmp_items(%rip), %rax
    mov cur_items(%rip), %rdx
    mov %r13, %rcx                # rcx = new count
    xor %rbx, %rbx
.Lrand_copy:
    cmp %rcx, %rbx
    jae .Lrand_copied
    mov (%rax,%rbx,8), %rsi
    mov %rsi, (%rdx,%rbx,8)
    inc %rbx
    jmp .Lrand_copy
.Lrand_copied:
    mov %rcx, cur_count(%rip)
    # The last answer is the random bytes as a list value, in a
    # fresh array (value_new_list keeps the array pointer it is
    # given).
    mov %r13, %rdi
    shl $3, %rdi                  # bytes for the array
    call alloc
    mov %rax, %r12                # r12 = fresh array
    xor %rbx, %rbx
.Lrand_ans_copy:
    cmp cur_count(%rip), %rbx
    jae .Lrand_ans_built
    mov tmp_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    mov %rcx, (%r12,%rbx,8)
    inc %rbx
    jmp .Lrand_ans_copy
.Lrand_ans_built:
    mov %r12, %rdi
    mov cur_count(%rip), %rsi
    lea hist_list(%rip), %rdx
    call value_new_list
    mov %rax, last_ans(%rip)
    jmp .Lrand_ret
.Lrand_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# ==================================================================
# P-256 elliptic-curve arithmetic, by hand. No library curve code:
# the field arithmetic is plain 256-bit integer arithmetic mod p
# (four 64-bit limbs, little-endian), the point formulas are the
# schoolbook affine ones, and the inverse is Fermat's little
# theorem (a^(p-2)), square-and-multiply by hand. The modular
# multiplication folds a 512-bit product with the Solinas prime
# identity 2^256 = 2^224 - 2^192 - 2^96 + 1 (mod p): each high
# 32-bit word is folded into the four words below it, the result
# is normalised base 2^32, and the small leftover high word is
# folded once more as a multiple of that identity. A point is
# (x, y) as integers, or (0, 0) for the point at infinity (which
# is not on the curve, so the marker is unambiguous). On the wire
# a point is a flat list of 64 byte numbers, x (32 bytes,
# big-endian) then y (32 bytes, big-endian); 64 zero bytes is
# infinity. A scalar is 32 bytes, big-endian. The double-and-add
# scalar multiply is correct, not constant-time: its timing
# varies with the scalar, so it is not hardened against timing
# attacks.
# The curve constant b below is the true NIST b
# (0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3
# e27d2604b). The task brief gave a 265-bit value for b, bigger
# than p, under which G is not on the curve; the hard
# requirements (G on the curve, 2G the NIST vector, n*G
# infinity) only hold with the true b. See IPSUM_DECISIONS.md 22.
# ==================================================================
    .section .rodata
    .align 8
# p256_p: p = 2^256 - 2^224 + 2^192 + 2^96 - 1, four limbs,
# little-endian.
p256_p:
    .quad 0xffffffffffffffff
    .quad 0x00000000ffffffff
    .quad 0x0000000000000000
    .quad 0xffffffff00000001
# p256_b_const: the curve constant b, four limbs, little-endian.
p256_b_const:
    .quad 0x3bce3c3e27d2604b
    .quad 0x651d06b0cc53b0f6
    .quad 0xb3ebbd55769886bc
    .quad 0x5ac635d8aa3a93e7
# p256_pminus2: p - 2, the Fermat exponent, four limbs.
p256_pminus2:
    .quad 0xfffffffffffffffd
    .quad 0x00000000ffffffff
    .quad 0x0000000000000000
    .quad 0xffffffff00000001
# p256_three: the small constant 3, for 3x^2 - 3.
p256_three:
    .quad 3
    .quad 0
    .quad 0
    .quad 0
# p256_n: the group order n, four limbs, little-endian.
p256_n:
    .quad 0xf3b9cac2fc632551
    .quad 0xbce6faada7179e84
    .quad 0xffffffffffffffff
    .quad 0xffffffff00000000
# p256_nminus2: n - 2, the Fermat exponent for 1/a mod n.
p256_nminus2:
    .quad 0xf3b9cac2fc63254f
    .quad 0xbce6faada7179e84
    .quad 0xffffffffffffffff
    .quad 0xffffffff00000000
# p256_gx_const, p256_gy_const: the base point G, four limbs
# each, little-endian.
p256_gx_const:
    .quad 0xf4a13945d898c296
    .quad 0x77037d812deb33a0
    .quad 0xf8bce6e563a440f2
    .quad 0x6b17d1f2e12c4247
p256_gy_const:
    .quad 0xcbb6406837bf51f5
    .quad 0x2bce33576b315ece
    .quad 0x8ee7eb4a7c0f9e16
    .quad 0x4fe342e2fe1a7f9b
str_double:
    .asciz "double"
str_add:
    .asciz "add"
str_multiply:
    .asciz "multiply"
msg_no_understand_point:
    .asciz "I do not understand the point: "
msg_point_needs_sub:
    .asciz "Point needs double, add, or multiply"
msg_point_double_needs:
    .asciz "Point double needs one point"
msg_point_add_needs:
    .asciz "Point add needs two points"
msg_point_mul_needs:
    .asciz "Point multiply needs a scalar and a point"
msg_not_point:
    .asciz " is not a point"
msg_not_scalar:
    .asciz " is not a scalar"
msg_not_on_curve:
    .asciz " is not on the curve"
msg_not_point_cmd:
    .asciz " is not double, add, or multiply"
msg_no_understand_verify:
    .asciz "I do not understand the verify: "
msg_verify_needs:
    .asciz "Verify signature needs a hash, a signature, and a public key"
msg_not_hash:
    .asciz " is not a hash"
msg_not_signature:
    .asciz " is not a signature"
msg_not_der:
    .asciz " is not a DER signature"
msg_not_key:
    .asciz " is not a key"
msg_verify_comma:
    .asciz ", "
    .section .bss
    .align 8
# p256_w: the fold workspace: 16 signed 64-bit words.
p256_w:
    .skip 16 * 8
# p256_t: the 512-bit product.
p256_t:
    .skip 8 * 8
# p256_red_t, p256_red_u: the fold's two scratch numbers.
p256_red_t:
    .skip 4 * 8
p256_red_u:
    .skip 4 * 8
# p256_a, p256_b, p256_c, p256_d: the point routines' scratch.
p256_a:
    .skip 4 * 8
p256_b:
    .skip 4 * 8
p256_c:
    .skip 4 * 8
p256_d:
    .skip 4 * 8
# p256_r: the inversion result.
p256_r:
    .skip 4 * 8
# The point coordinates: inputs (x1, y1) and (x2, y2), output
# (x3, y3), the scalar multiply's accumulator (ax, ay) and base
# (bx, by), and the scalar k.
p256_x1:
    .skip 4 * 8
p256_y1:
    .skip 4 * 8
p256_x2:
    .skip 4 * 8
p256_y2:
    .skip 4 * 8
p256_x3:
    .skip 4 * 8
p256_y3:
    .skip 4 * 8
p256_ax:
    .skip 4 * 8
p256_ay:
    .skip 4 * 8
p256_bx:
    .skip 4 * 8
p256_by:
    .skip 4 * 8
p256_k:
    .skip 4 * 8
# p256_buf: the point or scalar bytes, big-endian.
p256_buf:
    .skip 64
# p256_der: the DER signature bytes; p256_der_len is their
# count (at most 128: a P-256 DER signature is at most 75).
p256_der:
    .skip 128
p256_der_len:
    .skip 8
# p256_der_ilen: the DER integer length being converted, saved
# while memcpy and p256_from_bytes spend rcx.
p256_der_ilen:
    .skip 8
# p256_intbuf: one DER integer, right-aligned to 32 bytes.
p256_intbuf:
    .skip 32
# p256_red5: the mod-n reduction's accumulator, five limbs.
p256_red5:
    .skip 5 * 8
# p256_n_e, p256_n_w, p256_n_u1, p256_n_u2, p256_n_r,
# p256_n_s: the verification's numbers mod n: the hash e, the
# inverse w, u1 and u2, and the signature's r and s.
p256_n_e:
    .skip 4 * 8
p256_n_w:
    .skip 4 * 8
p256_n_u1:
    .skip 4 * 8
p256_n_u2:
    .skip 4 * 8
p256_n_r:
    .skip 4 * 8
p256_n_s:
    .skip 4 * 8
# p256_n_qx, p256_n_qy: the public key point Q.
p256_n_qx:
    .skip 4 * 8
p256_n_qy:
    .skip 4 * 8
# p256_vx, p256_vy: the saved first scalar multiple, u1*G,
# while u2*Q is computed.
p256_vx:
    .skip 4 * 8
p256_vy:
    .skip 4 * 8
    .section .text

# p256_copy: copy 4 limbs. In: rdi = dst, rsi = src.
p256_copy:
    mov (%rsi), %rax
    mov %rax, (%rdi)
    mov 8(%rsi), %rax
    mov %rax, 8(%rdi)
    mov 16(%rsi), %rax
    mov %rax, 16(%rdi)
    mov 24(%rsi), %rax
    mov %rax, 24(%rdi)
    ret

# p256_is_zero: is this 256-bit number zero?
# In: rdi = a. Out: rax = 1 when zero, 0 when not.
p256_is_zero:
    mov (%rdi), %rax
    or 8(%rdi), %rax
    or 16(%rdi), %rax
    or 24(%rdi), %rax
    test %rax, %rax
    sete %al
    movzbq %al, %rax
    ret

# p256_cmp: compare two 256-bit numbers.
# In: rdi = a, rsi = b. Out: rax = 1 when a > b, -1 when a < b,
# 0 when equal.
p256_cmp:
    mov 24(%rdi), %rax
    cmp 24(%rsi), %rax
    ja .Lpc_gt
    jb .Lpc_lt
    mov 16(%rdi), %rax
    cmp 16(%rsi), %rax
    ja .Lpc_gt
    jb .Lpc_lt
    mov 8(%rdi), %rax
    cmp 8(%rsi), %rax
    ja .Lpc_gt
    jb .Lpc_lt
    mov (%rdi), %rax
    cmp (%rsi), %rax
    ja .Lpc_gt
    jb .Lpc_lt
    xor %rax, %rax
    ret
.Lpc_gt:
    mov $1, %rax
    ret
.Lpc_lt:
    mov $-1, %rax
    ret

# p256_add_raw: out = a + b, four limbs, no reduction.
# In: rdi = out, rsi = a, rdx = b. Out: rax = carry (0 or 1).
p256_add_raw:
    mov (%rsi), %rax
    add (%rdx), %rax
    mov %rax, (%rdi)
    mov 8(%rsi), %rax
    adc 8(%rdx), %rax
    mov %rax, 8(%rdi)
    mov 16(%rsi), %rax
    adc 16(%rdx), %rax
    mov %rax, 16(%rdi)
    mov 24(%rsi), %rax
    adc 24(%rdx), %rax
    mov %rax, 24(%rdi)
    mov $0, %rax
    adc $0, %rax
    ret

# p256_sub_raw: out = a - b, four limbs, no reduction.
# In: rdi = out, rsi = a, rdx = b. Out: rax = borrow (0 or 1).
p256_sub_raw:
    mov (%rsi), %rax
    sub (%rdx), %rax
    mov %rax, (%rdi)
    mov 8(%rsi), %rax
    sbb 8(%rdx), %rax
    mov %rax, 8(%rdi)
    mov 16(%rsi), %rax
    sbb 16(%rdx), %rax
    mov %rax, 16(%rdi)
    mov 24(%rsi), %rax
    sbb 24(%rdx), %rax
    mov %rax, 24(%rdi)
    mov $0, %rax
    adc $0, %rax
    ret

# p256_sub_p: a -= p, in place. In: rdi = a. The caller
# guarantees a >= p (or a wrapped with a carry).
p256_sub_p:
    mov (%rdi), %rax
    sub p256_p(%rip), %rax
    mov %rax, (%rdi)
    mov 8(%rdi), %rax
    sbb p256_p+8(%rip), %rax
    mov %rax, 8(%rdi)
    mov 16(%rdi), %rax
    sbb p256_p+16(%rip), %rax
    mov %rax, 16(%rdi)
    mov 24(%rdi), %rax
    sbb p256_p+24(%rip), %rax
    mov %rax, 24(%rdi)
    ret

# p256_add_p: a += p, in place. In: rdi = a. Any carry out of
# the top limb is dropped: the caller uses it only to bring a
# wrapped negative value back into range, where the low four
# limbs are the answer.
p256_add_p:
    mov (%rdi), %rax
    add p256_p(%rip), %rax
    mov %rax, (%rdi)
    mov 8(%rdi), %rax
    adc p256_p+8(%rip), %rax
    mov %rax, 8(%rdi)
    mov 16(%rdi), %rax
    adc p256_p+16(%rip), %rax
    mov %rax, 16(%rdi)
    mov 24(%rdi), %rax
    adc p256_p+24(%rip), %rax
    mov %rax, 24(%rdi)
    ret

# p256_addmod: out = (a + b) mod p.
# In: rdi = out, rsi = a, rdx = b.
p256_addmod:
    push %rbx
    mov %rdi, %rbx
    call p256_add_raw               # rax = carry
    test %rax, %rax
    jne .Lpam_sub
    mov %rbx, %rdi
    lea p256_p(%rip), %rsi
    call p256_cmp                   # rax = 1, 0, or -1
    test %rax, %rax
    js .Lpam_done                   # out < p: done
.Lpam_sub:
    mov %rbx, %rdi
    call p256_sub_p
.Lpam_done:
    pop %rbx
    ret

# p256_submod: out = (a - b) mod p.
# In: rdi = out, rsi = a, rdx = b.
p256_submod:
    push %rbx
    mov %rdi, %rbx
    call p256_sub_raw               # rax = borrow
    test %rax, %rax
    je .Lpsm_done
    mov %rbx, %rdi
    call p256_add_p
.Lpsm_done:
    pop %rbx
    ret

# p256_mul: t = a * b, eight limbs, no reduction.
# In: rdi = t (8 limbs), rsi = a, rdx = b. Schoolbook: each
# 64x64 product is added at its place, and any carry ripples
# up. The ripple count is worked out before the flag chain
# starts, and the ripple loop uses dec (which keeps the carry
# flag) so the carry survives from one limb to the next.
p256_mul:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %rbp
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    movq $0, 32(%rdi)
    movq $0, 40(%rdi)
    movq $0, 48(%rdi)
    movq $0, 56(%rdi)
    mov %rdi, %rbp                  # rbp = t
    mov %rsi, %r12                  # r12 = a
    mov %rdx, %r13                  # r13 = b
    xor %rbx, %rbx                  # rbx = i
.Lpm_i:
    cmp $4, %rbx
    jae .Lpmul_done
    mov (%r12,%rbx,8), %r14         # r14 = a[i]
    xor %rcx, %rcx                  # rcx = j
.Lpm_j:
    cmp $4, %rcx
    jae .Lpm_next_i
    # Limbs left after i+j+1: 6-i-j (0 to 6).
    mov $6, %r8
    sub %rbx, %r8
    sub %rcx, %r8
    mov %r14, %rax
    mulq (%r13,%rcx,8)              # rdx:rax = a[i] * b[j]
    lea (%rbx,%rcx,1), %rsi         # rsi = i+j
    add %rax, (%rbp,%rsi,8)
    adc %rdx, 8(%rbp,%rsi,8)
    lea 2(%rsi), %rsi               # first limb that might carry
.Lpm_carry:
    dec %r8
    js .Lpm_j_next
    adcq $0, (%rbp,%rsi,8)
    inc %rsi
    jmp .Lpm_carry
.Lpm_j_next:
    inc %rcx
    jmp .Lpm_j
.Lpm_next_i:
    inc %rbx
    jmp .Lpm_i
.Lpmul_done:
    pop %rbp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# p256_reduce: out = t mod p, where t is a 512-bit product.
# In: rdi = out (4 limbs), rsi = t (8 limbs). The product's
# sixteen 32-bit words are folded, highest first: word i
# contributes its value times 2^256, which is 2^224 - 2^192 -
# 2^96 + 1 (mod p), so it is added at word i-1, subtracted at
# i-2 and i-5, and added at i-8. The eight low words are then
# normalised base 2^32 (arithmetic shift: the floor), leaving
# a small signed high word k; the answer is the low 256 bits
# plus k times (2^224 - 2^192 - 2^96 + 1), adjusted by p until
# it is in range.
p256_reduce:
    push %rbx
    push %r12
    push %r13
    push %r15
    push %rbp
    mov %rdi, %rbp                  # rbp = out
    mov %rsi, %r12                  # r12 = t
    lea p256_w(%rip), %r13          # r13 = the fold workspace
    # Split the eight limbs into sixteen 32-bit words.
    xor %rbx, %rbx                  # rbx = limb 0..7
.Lpr_split:
    cmp $8, %rbx
    jae .Lpr_fold_init
    mov (%r12,%rbx,8), %rax
    mov %rax, %rcx
    shr $32, %rcx                   # rcx = the high word
    mov %eax, %eax                  # rax = the low word
    lea (%rbx,%rbx,1), %rdx         # rdx = 2 * limb
    mov %rax, (%r13,%rdx,8)
    mov %rcx, 8(%r13,%rdx,8)
    inc %rbx
    jmp .Lpr_split
.Lpr_fold_init:
    mov $15, %rbx                   # rbx = word 15 down to 8
.Lpr_fold:
    cmp $8, %rbx
    jb .Lpr_norm
    mov (%r13,%rbx,8), %rax         # rax = the word
    movq $0, (%r13,%rbx,8)
    add %rax, -8(%r13,%rbx,8)       # word i-1 += word
    sub %rax, -16(%r13,%rbx,8)      # word i-2 -= word
    sub %rax, -40(%r13,%rbx,8)      # word i-5 -= word
    add %rax, -64(%r13,%rbx,8)      # word i-8 += word
    dec %rbx
    jmp .Lpr_fold
.Lpr_norm:
    # Normalise the eight low words base 2^32, carrying the
    # floor into the next word (word 8 takes the last carry).
    xor %rbx, %rbx                  # rbx = word 0..7
.Lpr_norm_loop:
    cmp $8, %rbx
    jae .Lpr_limbs
    mov (%r13,%rbx,8), %rax
    mov %rax, %rcx
    sar $32, %rcx                   # rcx = the carry (floor)
    mov %rcx, %rdx
    shl $32, %rdx
    sub %rdx, %rax                  # rax = the word, now 0..2^32-1
    mov %rax, (%r13,%rbx,8)
    add %rcx, 8(%r13,%rbx,8)        # next word += the carry
    inc %rbx
    jmp .Lpr_norm_loop
.Lpr_limbs:
    # The low 256 bits, two words per limb, into out.
    xor %rbx, %rbx                  # rbx = limb 0..3
.Lpr_limbs_loop:
    cmp $4, %rbx
    jae .Lpr_k
    lea (%rbx,%rbx,1), %rcx
    mov (%r13,%rcx,8), %rax
    mov 8(%r13,%rcx,8), %rdx
    shl $32, %rdx
    or %rdx, %rax
    mov %rax, (%rbp,%rbx,8)
    inc %rbx
    jmp .Lpr_limbs_loop
.Lpr_k:
    mov 64(%r13), %rax              # rax = k, the high word
    test %rax, %rax
    je .Lpred_done
    js .Lpr_kneg_sign
    xor %r15, %r15                  # r15 = 0: k is positive
    jmp .Lpr_kabs
.Lpr_kneg_sign:
    mov $1, %r15                    # r15 = 1: k is negative
    neg %rax
.Lpr_kabs:
    # rax = |k|. Build |k| * (2^224 - 2^192 - 2^96 + 1) as
    # POS - NEG, where POS = |k|*2^224 + |k| and NEG =
    # |k|*2^192 + |k|*2^96, in the two scratch numbers.
    lea p256_red_t(%rip), %rdi
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    mov %rax, (%rdi)                # POS limb 0 = |k|
    shl $32, %rax
    mov %rax, 24(%rdi)              # POS limb 3 = |k| << 32
    lea p256_red_u(%rip), %rdi
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    mov %rax, 8(%rdi)               # NEG limb 1 = |k| << 32
    mov %rax, %rcx
    shr $32, %rcx
    mov %rcx, 24(%rdi)              # NEG limb 3 = |k|
    lea p256_red_t(%rip), %rdi
    lea p256_red_t(%rip), %rsi
    lea p256_red_u(%rip), %rdx
    call p256_sub_raw               # red_t = POS - NEG = |k|*K
    test %r15, %r15
    jne .Lpr_kneg
    # k > 0: out += |k|*K. A carry means the true value was
    # 2^256 or more, so the wrapped low limbs are already below p.
    mov %rbp, %rdi
    mov %rbp, %rsi
    lea p256_red_t(%rip), %rdx
    call p256_add_raw               # rax = carry
    test %rax, %rax
    jne .Lpred_done
    jmp .Lpr_adjust
.Lpr_kneg:
    # k < 0: out -= |k|*K. A borrow means the true value was
    # negative, so adding p (carry dropped) is the answer.
    mov %rbp, %rdi
    mov %rbp, %rsi
    lea p256_red_t(%rip), %rdx
    call p256_sub_raw               # rax = borrow
    test %rax, %rax
    je .Lpr_adjust
    mov %rbp, %rdi
    mov %rbp, %rsi
    lea p256_p(%rip), %rdx
    call p256_add_raw
    jmp .Lpred_done
.Lpr_adjust:
    # While out >= p, subtract p.
    mov %rbp, %rdi
    lea p256_p(%rip), %rsi
    call p256_cmp
    test %rax, %rax
    js .Lpred_done
    mov %rbp, %rdi
    call p256_sub_p
    jmp .Lpr_adjust
.Lpred_done:
    pop %rbp
    pop %r15
    pop %r13
    pop %r12
    pop %rbx
    ret

# p256_mulmod: out = (a * b) mod p.
# In: rdi = out, rsi = a, rdx = b.
p256_mulmod:
    push %rbx
    mov %rdi, %rbx                  # rbx = out
    lea p256_t(%rip), %rdi
    call p256_mul                   # p256_t = a * b
    mov %rbx, %rdi
    lea p256_t(%rip), %rsi
    call p256_reduce                # out = p256_t mod p
    pop %rbx
    ret

# p256_inv: out = 1/a mod p, by Fermat: a^(p-2),
# square-and-multiply over the bits of p-2, most significant
# first. In: rdi = out, rsi = a.
p256_inv:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12                  # r12 = out
    lea p256_c(%rip), %rdi
    call p256_copy                  # save a in p256_c
    lea p256_r(%rip), %rdi
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    movq $1, (%rdi)                 # result = 1
    lea p256_pminus2(%rip), %r13
    mov $255, %rbx                  # rbx = bit 255 down to 0
.Linv_bit:
    cmp $0, %rbx
    jl .Linv_done
    lea p256_r(%rip), %rdi
    lea p256_r(%rip), %rsi
    lea p256_r(%rip), %rdx
    call p256_mulmod                # result = result^2
    mov %rbx, %rax
    shr $6, %rax                    # the limb holding this bit
    mov (%r13,%rax,8), %rax
    mov %rbx, %rcx
    and $63, %rcx
    shr %cl, %rax
    and $1, %rax
    test %rax, %rax
    je .Linv_next
    lea p256_r(%rip), %rdi
    lea p256_r(%rip), %rsi
    lea p256_c(%rip), %rdx
    call p256_mulmod                # result = result * a
.Linv_next:
    dec %rbx
    jmp .Linv_bit
.Linv_done:
    mov %r12, %rdi
    lea p256_r(%rip), %rsi
    call p256_copy                  # out = result
    pop %r13
    pop %r12
    pop %rbx
    ret

# p256_sub_n: a -= n, in place. In: rdi = a. The caller
# guarantees a >= n.
p256_sub_n:
    mov (%rdi), %rax
    sub p256_n(%rip), %rax
    mov %rax, (%rdi)
    mov 8(%rdi), %rax
    sbb p256_n+8(%rip), %rax
    mov %rax, 8(%rdi)
    mov 16(%rdi), %rax
    sbb p256_n+16(%rip), %rax
    mov %rax, 16(%rdi)
    mov 24(%rdi), %rax
    sbb p256_n+24(%rip), %rax
    mov %rax, 24(%rdi)
    ret

# p256_add_n: a += n, in place. In: rdi = a. Any carry out of
# the top limb is dropped, like p256_add_p: the caller uses it
# only to bring a wrapped negative value back into range.
p256_add_n:
    mov (%rdi), %rax
    add p256_n(%rip), %rax
    mov %rax, (%rdi)
    mov 8(%rdi), %rax
    adc p256_n+8(%rip), %rax
    mov %rax, 8(%rdi)
    mov 16(%rdi), %rax
    adc p256_n+16(%rip), %rax
    mov %rax, 16(%rdi)
    mov 24(%rdi), %rax
    adc p256_n+24(%rip), %rax
    mov %rax, 24(%rdi)
    ret

# p256_addmod_n: out = (a + b) mod n.
# In: rdi = out, rsi = a, rdx = b.
p256_addmod_n:
    push %rbx
    mov %rdi, %rbx
    call p256_add_raw               # rax = carry
    test %rax, %rax
    jne .Lpan_sub
    mov %rbx, %rdi
    lea p256_n(%rip), %rsi
    call p256_cmp                   # rax = 1, 0, or -1
    test %rax, %rax
    js .Lpan_done                   # out < n: done
.Lpan_sub:
    mov %rbx, %rdi
    call p256_sub_n
.Lpan_done:
    pop %rbx
    ret

# p256_submod_n: out = (a - b) mod n.
# In: rdi = out, rsi = a, rdx = b.
p256_submod_n:
    push %rbx
    mov %rdi, %rbx
    call p256_sub_raw               # rax = borrow
    test %rax, %rax
    je .Lpsn_done
    mov %rbx, %rdi
    call p256_add_n
.Lpsn_done:
    pop %rbx
    ret

# p256_reduce_n: out = t mod n, where t is a 512-bit number.
# In: rdi = out (4 limbs), rsi = t (8 limbs). Bit by bit from
# the top: the accumulator starts at 0, and for each bit it
# doubles, takes the bit, and subtracts n when it reaches n,
# so it stays below n the whole way. The accumulator is five
# limbs: after doubling it is below 2n, which fits. There is
# no Solinas fold for n, so this is the plain long division;
# it is slower than the mod-p fold, but verification needs
# only a few hundred multiplies.
p256_reduce_n:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %rbp
    mov %rdi, %rbp                  # rbp = out
    mov %rsi, %r12                  # r12 = t
    lea p256_red5(%rip), %r13       # r13 = the accumulator
    movq $0, (%r13)
    movq $0, 8(%r13)
    movq $0, 16(%r13)
    movq $0, 24(%r13)
    movq $0, 32(%r13)
    mov $7, %rbx                    # rbx = limb 7 down to 0
.Lrn_limb:
    cmp $0, %rbx
    jl .Lrn_done
    mov (%r12,%rbx,8), %r14         # r14 = this limb of t
    mov $63, %rcx                   # rcx = bit 63 down to 0
.Lrn_bit:
    cmp $0, %rcx
    jl .Lrn_next_limb
    # The accumulator doubles: shift left one across five
    # limbs. shl sets the carry; rcl carries it on.
    mov (%r13), %rax
    shl $1, %rax
    mov %rax, (%r13)
    mov 8(%r13), %rax
    rcl $1, %rax
    mov %rax, 8(%r13)
    mov 16(%r13), %rax
    rcl $1, %rax
    mov %rax, 16(%r13)
    mov 24(%r13), %rax
    rcl $1, %rax
    mov %rax, 24(%r13)
    mov 32(%r13), %rax
    rcl $1, %rax
    mov %rax, 32(%r13)
    # Add this bit of t.
    mov %r14, %rax
    shr %cl, %rax
    and $1, %rax
    add %rax, (%r13)
    adcq $0, 8(%r13)
    adcq $0, 16(%r13)
    adcq $0, 24(%r13)
    adcq $0, 32(%r13)
    # Subtract n when the accumulator has reached it. The
    # fifth limb is 0 or 1: 1 means at least 2^256, which is
    # above n, so subtract then too.
    cmpq $0, 32(%r13)
    jne .Lrn_sub
    mov %r13, %rdi
    lea p256_n(%rip), %rsi
    call p256_cmp                   # rax = 1, 0, or -1
    test %rax, %rax
    js .Lrn_next_bit                # below n: keep it
.Lrn_sub:
    mov (%r13), %rax
    sub p256_n(%rip), %rax
    mov %rax, (%r13)
    mov 8(%r13), %rax
    sbb p256_n+8(%rip), %rax
    mov %rax, 8(%r13)
    mov 16(%r13), %rax
    sbb p256_n+16(%rip), %rax
    mov %rax, 16(%r13)
    mov 24(%r13), %rax
    sbb p256_n+24(%rip), %rax
    mov %rax, 24(%r13)
    mov 32(%r13), %rax
    sbb $0, %rax
    mov %rax, 32(%r13)
.Lrn_next_bit:
    dec %rcx
    jmp .Lrn_bit
.Lrn_next_limb:
    dec %rbx
    jmp .Lrn_limb
.Lrn_done:
    mov %rbp, %rdi
    mov %r13, %rsi
    call p256_copy                  # out = the accumulator
    pop %rbp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# p256_mulmod_n: out = (a * b) mod n.
# In: rdi = out, rsi = a, rdx = b.
p256_mulmod_n:
    push %rbx
    mov %rdi, %rbx                  # rbx = out
    lea p256_t(%rip), %rdi
    call p256_mul                   # p256_t = a * b
    mov %rbx, %rdi
    lea p256_t(%rip), %rsi
    call p256_reduce_n              # out = p256_t mod n
    pop %rbx
    ret

# p256_inv_n: out = 1/a mod n, by Fermat: a^(n-2),
# square-and-multiply over the bits of n-2, most significant
# first. In: rdi = out, rsi = a. n is prime, so the inverse
# exists for every a in [1, n-1]. Like p256_inv it saves a in
# p256_c and builds the answer in p256_r; the caller runs it
# before any scalar multiply, so nothing live is clobbered.
p256_inv_n:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12                  # r12 = out
    lea p256_c(%rip), %rdi
    call p256_copy                  # save a in p256_c
    lea p256_r(%rip), %rdi
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    movq $1, (%rdi)                 # result = 1
    lea p256_nminus2(%rip), %r13
    mov $255, %rbx                  # rbx = bit 255 down to 0
.Linvn_bit:
    cmp $0, %rbx
    jl .Linvn_done
    lea p256_r(%rip), %rdi
    lea p256_r(%rip), %rsi
    lea p256_r(%rip), %rdx
    call p256_mulmod_n              # result = result^2
    mov %rbx, %rax
    shr $6, %rax                    # the limb holding this bit
    mov (%r13,%rax,8), %rax
    mov %rbx, %rcx
    and $63, %rcx
    shr %cl, %rax
    and $1, %rax
    test %rax, %rax
    je .Linvn_next
    lea p256_r(%rip), %rdi
    lea p256_r(%rip), %rsi
    lea p256_c(%rip), %rdx
    call p256_mulmod_n              # result = result * a
.Linvn_next:
    dec %rbx
    jmp .Linvn_bit
.Linvn_done:
    mov %r12, %rdi
    lea p256_r(%rip), %rsi
    call p256_copy                  # out = result
    pop %r13
    pop %r12
    pop %rbx
    ret

# p256_from_bytes: 32 big-endian bytes into four limbs.
# In: rdi = out, rsi = the bytes.
p256_from_bytes:
    xor %rcx, %rcx                  # rcx = limb 0..3
.Lfb_limb:
    cmp $4, %rcx
    jae .Lfb_done
    xor %rax, %rax                  # rax = the limb
    xor %rdx, %rdx                  # rdx = byte 0..7
.Lfb_byte:
    cmp $8, %rdx
    jae .Lfb_store
    mov %rcx, %r8
    shl $3, %r8                     # 8 * limb
    mov $24, %r9
    sub %r8, %r9                    # 24 - 8 * limb
    add %rdx, %r9                   # the byte index
    shl $8, %rax
    movzbq (%rsi,%r9,1), %r8
    or %r8, %rax
    inc %rdx
    jmp .Lfb_byte
.Lfb_store:
    mov %rax, (%rdi,%rcx,8)
    inc %rcx
    jmp .Lfb_limb
.Lfb_done:
    ret

# p256_to_bytes: four limbs into 32 big-endian bytes.
# In: rdi = the bytes, rsi = the limbs.
p256_to_bytes:
    xor %r8, %r8                    # r8 = limb 0..3
.Ltb_limb:
    cmp $4, %r8
    jae .Ltb_done
    mov (%rsi,%r8,8), %rax          # rax = the limb
    xor %rdx, %rdx                  # rdx = byte 0..7
.Ltb_byte:
    cmp $8, %rdx
    jae .Ltb_next
    mov %rax, %rcx
    shr $56, %rcx                   # the top byte of what is left
    mov %r8, %r9
    shl $3, %r9                     # 8 * limb
    mov $24, %r10
    sub %r9, %r10                   # 24 - 8 * limb
    add %rdx, %r10                  # the byte index
    mov %cl, (%rdi,%r10,1)
    shl $8, %rax
    inc %rdx
    jmp .Ltb_byte
.Ltb_next:
    inc %r8
    jmp .Ltb_limb
.Ltb_done:
    ret

# p256_on_curve: is (x, y) on y^2 = x^3 - 3x + b (mod p)?
# In: rdi = x, rsi = y. Out: rax = 1 when on the curve.
p256_on_curve:
    push %r12
    push %r13
    mov %rdi, %r12                  # r12 = x
    mov %rsi, %r13                  # r13 = y
    lea p256_a(%rip), %rdi
    mov %r13, %rsi
    mov %r13, %rdx
    call p256_mulmod                # a = y^2
    lea p256_b(%rip), %rdi
    mov %r12, %rsi
    mov %r12, %rdx
    call p256_mulmod                # b = x^2
    lea p256_c(%rip), %rdi
    lea p256_b(%rip), %rsi
    mov %r12, %rdx
    call p256_mulmod                # c = x^3
    lea p256_d(%rip), %rdi
    mov %r12, %rsi
    mov %r12, %rdx
    call p256_addmod                # d = 2x
    lea p256_d(%rip), %rdi
    lea p256_d(%rip), %rsi
    mov %r12, %rdx
    call p256_addmod                # d = 3x
    lea p256_c(%rip), %rdi
    lea p256_c(%rip), %rsi
    lea p256_d(%rip), %rdx
    call p256_submod                # c = x^3 - 3x
    lea p256_c(%rip), %rdi
    lea p256_c(%rip), %rsi
    lea p256_b_const(%rip), %rdx
    call p256_addmod                # c = x^3 - 3x + b
    lea p256_a(%rip), %rdi
    lea p256_c(%rip), %rsi
    call p256_cmp
    test %rax, %rax
    sete %al
    movzbq %al, %rax
    pop %r13
    pop %r12
    ret

# p256_point_double: (x3, y3) = 2 * (x1, y1). Infinity doubles
# to itself, and a point with y = 0 doubles to infinity.
# Reads p256_x1/p256_y1, writes p256_x3/p256_y3.
p256_point_double:
    lea p256_y1(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    jne .Lpd_inf
    lea p256_a(%rip), %rdi
    lea p256_x1(%rip), %rsi
    lea p256_x1(%rip), %rdx
    call p256_mulmod                # a = x^2
    lea p256_b(%rip), %rdi
    lea p256_a(%rip), %rsi
    lea p256_a(%rip), %rdx
    call p256_addmod                # b = 2x^2
    lea p256_b(%rip), %rdi
    lea p256_b(%rip), %rsi
    lea p256_a(%rip), %rdx
    call p256_addmod                # b = 3x^2
    lea p256_b(%rip), %rdi
    lea p256_b(%rip), %rsi
    lea p256_three(%rip), %rdx
    call p256_submod                # b = 3x^2 - 3
    lea p256_c(%rip), %rdi
    lea p256_y1(%rip), %rsi
    lea p256_y1(%rip), %rdx
    call p256_addmod                # c = 2y
    lea p256_c(%rip), %rdi
    lea p256_c(%rip), %rsi
    call p256_inv                   # c = 1/(2y)
    lea p256_a(%rip), %rdi
    lea p256_b(%rip), %rsi
    lea p256_c(%rip), %rdx
    call p256_mulmod                # a = lambda
    lea p256_d(%rip), %rdi
    lea p256_a(%rip), %rsi
    lea p256_a(%rip), %rdx
    call p256_mulmod                # d = lambda^2
    lea p256_b(%rip), %rdi
    lea p256_x1(%rip), %rsi
    lea p256_x1(%rip), %rdx
    call p256_addmod                # b = 2x
    lea p256_d(%rip), %rdi
    lea p256_d(%rip), %rsi
    lea p256_b(%rip), %rdx
    call p256_submod                # d = lambda^2 - 2x = x3
    lea p256_b(%rip), %rdi
    lea p256_x1(%rip), %rsi
    lea p256_d(%rip), %rdx
    call p256_submod                # b = x - x3
    lea p256_b(%rip), %rdi
    lea p256_a(%rip), %rsi
    lea p256_b(%rip), %rdx
    call p256_mulmod                # b = lambda * (x - x3)
    lea p256_b(%rip), %rdi
    lea p256_b(%rip), %rsi
    lea p256_y1(%rip), %rdx
    call p256_submod                # b = lambda*(x-x3) - y = y3
    lea p256_x3(%rip), %rdi
    lea p256_d(%rip), %rsi
    call p256_copy
    lea p256_y3(%rip), %rdi
    lea p256_b(%rip), %rsi
    call p256_copy
    ret
.Lpd_inf:
    lea p256_x3(%rip), %rdi
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    lea p256_y3(%rip), %rdi
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    ret

# p256_point_add: (x3, y3) = (x1, y1) + (x2, y2). Infinity is
# the identity. Two points with the same x and opposite y add
# to infinity; the same point twice is a double. Reads
# p256_x1/p256_y1 and p256_x2/p256_y2, writes p256_x3/p256_y3.
p256_point_add:
    lea p256_x1(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    je .Lpa_check2
    lea p256_y1(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    je .Lpa_check2
    # (x1, y1) is infinity: the answer is (x2, y2).
    lea p256_x3(%rip), %rdi
    lea p256_x2(%rip), %rsi
    call p256_copy
    lea p256_y3(%rip), %rdi
    lea p256_y2(%rip), %rsi
    call p256_copy
    ret
.Lpa_check2:
    lea p256_x2(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    je .Lpa_main
    lea p256_y2(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    je .Lpa_main
    # (x2, y2) is infinity: the answer is (x1, y1).
    lea p256_x3(%rip), %rdi
    lea p256_x1(%rip), %rsi
    call p256_copy
    lea p256_y3(%rip), %rdi
    lea p256_y1(%rip), %rsi
    call p256_copy
    ret
.Lpa_main:
    lea p256_x1(%rip), %rdi
    lea p256_x2(%rip), %rsi
    call p256_cmp
    test %rax, %rax
    jne .Lpa_general
    # Same x: if y1 + y2 is 0, the answer is infinity.
    lea p256_a(%rip), %rdi
    lea p256_y1(%rip), %rsi
    lea p256_y2(%rip), %rdx
    call p256_addmod
    lea p256_a(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    jne .Lpa_inf
    call p256_point_double          # the same point twice
    ret
.Lpa_inf:
    lea p256_x3(%rip), %rdi
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    lea p256_y3(%rip), %rdi
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    ret
.Lpa_general:
    lea p256_a(%rip), %rdi
    lea p256_y2(%rip), %rsi
    lea p256_y1(%rip), %rdx
    call p256_submod                # a = y2 - y1
    lea p256_b(%rip), %rdi
    lea p256_x2(%rip), %rsi
    lea p256_x1(%rip), %rdx
    call p256_submod                # b = x2 - x1
    lea p256_b(%rip), %rdi
    lea p256_b(%rip), %rsi
    call p256_inv                   # b = 1/(x2 - x1)
    lea p256_a(%rip), %rdi
    lea p256_a(%rip), %rsi
    lea p256_b(%rip), %rdx
    call p256_mulmod                # a = lambda
    lea p256_c(%rip), %rdi
    lea p256_a(%rip), %rsi
    lea p256_a(%rip), %rdx
    call p256_mulmod                # c = lambda^2
    lea p256_c(%rip), %rdi
    lea p256_c(%rip), %rsi
    lea p256_x1(%rip), %rdx
    call p256_submod                # c = lambda^2 - x1
    lea p256_c(%rip), %rdi
    lea p256_c(%rip), %rsi
    lea p256_x2(%rip), %rdx
    call p256_submod                # c = lambda^2 - x1 - x2 = x3
    lea p256_d(%rip), %rdi
    lea p256_x1(%rip), %rsi
    lea p256_c(%rip), %rdx
    call p256_submod                # d = x1 - x3
    lea p256_d(%rip), %rdi
    lea p256_a(%rip), %rsi
    lea p256_d(%rip), %rdx
    call p256_mulmod                # d = lambda * (x1 - x3)
    lea p256_d(%rip), %rdi
    lea p256_d(%rip), %rsi
    lea p256_y1(%rip), %rdx
    call p256_submod                # d = lambda*(x1-x3) - y1 = y3
    lea p256_x3(%rip), %rdi
    lea p256_c(%rip), %rsi
    call p256_copy
    lea p256_y3(%rip), %rdi
    lea p256_d(%rip), %rsi
    call p256_copy
    ret

# p256_scalar_mul: (x3, y3) = k * (x1, y1), double-and-add
# from the most significant bit. k is in p256_k; the point in
# p256_x1/p256_y1; the answer in p256_x3/p256_y3.
p256_scalar_mul:
    push %rbx
    push %r13
    lea p256_bx(%rip), %rdi
    lea p256_x1(%rip), %rsi
    call p256_copy                  # base = (x1, y1)
    lea p256_by(%rip), %rdi
    lea p256_y1(%rip), %rsi
    call p256_copy
    lea p256_ax(%rip), %rdi         # accumulator = infinity
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    lea p256_ay(%rip), %rdi
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    lea p256_k(%rip), %r13
    mov $255, %rbx                  # rbx = bit 255 down to 0
.Lsm_bit:
    cmp $0, %rbx
    jl .Lsm_done
    lea p256_x1(%rip), %rdi
    lea p256_ax(%rip), %rsi
    call p256_copy
    lea p256_y1(%rip), %rdi
    lea p256_ay(%rip), %rsi
    call p256_copy
    call p256_point_double          # accumulator = 2 * accumulator
    lea p256_ax(%rip), %rdi
    lea p256_x3(%rip), %rsi
    call p256_copy
    lea p256_ay(%rip), %rdi
    lea p256_y3(%rip), %rsi
    call p256_copy
    mov %rbx, %rax
    shr $6, %rax                    # the limb holding this bit
    mov (%r13,%rax,8), %rax
    mov %rbx, %rcx
    and $63, %rcx
    shr %cl, %rax
    and $1, %rax
    test %rax, %rax
    je .Lsm_next
    lea p256_x1(%rip), %rdi
    lea p256_ax(%rip), %rsi
    call p256_copy
    lea p256_y1(%rip), %rdi
    lea p256_ay(%rip), %rsi
    call p256_copy
    lea p256_x2(%rip), %rdi
    lea p256_bx(%rip), %rsi
    call p256_copy
    lea p256_y2(%rip), %rdi
    lea p256_by(%rip), %rsi
    call p256_copy
    call p256_point_add             # accumulator += base
    lea p256_ax(%rip), %rdi
    lea p256_x3(%rip), %rsi
    call p256_copy
    lea p256_ay(%rip), %rdi
    lea p256_y3(%rip), %rsi
    call p256_copy
.Lsm_next:
    dec %rbx
    jmp .Lsm_bit
.Lsm_done:
    lea p256_x3(%rip), %rdi
    lea p256_ax(%rip), %rsi
    call p256_copy
    lea p256_y3(%rip), %rdi
    lea p256_ay(%rip), %rsi
    call p256_copy
    pop %r13
    pop %rbx
    ret

# p256_read_bytes: read a list of byte numbers into p256_buf.
# In: rdi = the value, rsi = the count (32 or 64).
# Out: rax = 0 when the value is that many byte numbers, 1 when
# it is not. A number is told by its history ("number"), the
# same mark the parser puts on numbers. A number whose digits
# (past the sign and leading zeros) are more than three cannot
# be a byte: more than three digits is over 999, and a whole
# integer under 1000 cannot overflow the read.
p256_read_bytes:
    push %rbx
    push %r12
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r14                  # r14 = the value
    mov %rsi, %r12                  # r12 = the count
    mov V_ITEMS(%r14), %rax
    test %rax, %rax
    je .Lrb_bad
    mov %rax, %r15                  # r15 = the items array
    cmp %r12, V_COUNT(%r14)
    jne .Lrb_bad
    xor %rbx, %rbx                  # rbx = byte index
.Lrb_loop:
    cmp %r12, %rbx
    jae .Lrb_ok
    mov (%r15,%rbx,8), %rbp         # rbp = the item
    lea hist_number(%rip), %rax
    cmp %rax, V_HIST(%rbp)
    jne .Lrb_bad
    mov V_TEXT(%rbp), %rdi
    call strlen                     # rax = text length
    mov %rax, %rcx                  # rcx = length
    xor %rdx, %rdx                  # rdx = position
    movzbq (%rdi), %rax
    cmp $'-', %rax
    je .Lrb_sign
    cmp $'+', %rax
    jne .Lrb_zeros
.Lrb_sign:
    inc %rdx
.Lrb_zeros:
    cmp %rcx, %rdx
    jae .Lrb_digits_done
    cmpb $'0', (%rdi,%rdx,1)
    jne .Lrb_digits_done
    inc %rdx
    jmp .Lrb_zeros
.Lrb_digits_done:
    mov %rcx, %rax
    sub %rdx, %rax                  # rax = digits past sign and zeros
    cmp $3, %rax
    ja .Lrb_bad
    mov %rbp, %rdi
    call value_to_int               # rax = number, rdx = 1 or 0
    test %rdx, %rdx
    je .Lrb_bad
    cmp $0, %rax
    jl .Lrb_bad
    cmp $255, %rax
    ja .Lrb_bad
    lea p256_buf(%rip), %rdx
    mov %al, (%rdx,%rbx,1)
    inc %rbx
    jmp .Lrb_loop
.Lrb_ok:
    xor %rax, %rax
    jmp .Lrb_ret
.Lrb_bad:
    mov $1, %rax
.Lrb_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r12
    pop %rbx
    ret

# p256_read_point: read a point from a list value.
# In: rdi = the value, rsi = where x goes, rdx = where y goes.
# Out: rax = 0 when the value is a point on the curve (64 zero
# bytes is infinity), 1 when it is not a 64-byte point, 2 when
# it is not on the curve.
p256_read_point:
    push %r12
    push %r13
    push %r14
    mov %rsi, %r12                  # r12 = x
    mov %rdx, %r13                  # r13 = y
    mov %rdi, %r14                  # r14 = the value
    mov %r14, %rdi
    mov $64, %rsi
    call p256_read_bytes
    test %rax, %rax
    jne .Lrp_ret                    # rax = 1: not a point
    mov %r12, %rdi
    lea p256_buf(%rip), %rsi
    call p256_from_bytes
    mov %r13, %rdi
    lea p256_buf+32(%rip), %rsi
    call p256_from_bytes
    mov %r12, %rdi
    call p256_is_zero
    test %rax, %rax
    je .Lrp_curve
    mov %r13, %rdi
    call p256_is_zero
    test %rax, %rax
    je .Lrp_curve
    xor %rax, %rax                  # infinity: ok
    jmp .Lrp_ret
.Lrp_curve:
    mov %r12, %rdi
    mov %r13, %rsi
    call p256_on_curve              # rax = 1 when on the curve
    test %rax, %rax
    jne .Lrp_ok
    mov $2, %rax                    # not on the curve
    jmp .Lrp_ret
.Lrp_ok:
    xor %rax, %rax
.Lrp_ret:
    pop %r14
    pop %r13
    pop %r12
    ret

# p256_read_scalar: read a scalar from a list value.
# In: rdi = the value. Out: rax = 0 when the value is a
# 32-byte scalar (in p256_k), 1 when it is not.
p256_read_scalar:
    mov $32, %rsi
    call p256_read_bytes
    test %rax, %rax
    jne .Lrs_ret                    # rax = 1: not a scalar
    lea p256_k(%rip), %rdi
    lea p256_buf(%rip), %rsi
    call p256_from_bytes
    xor %rax, %rax
.Lrs_ret:
    ret

# p256_write_point: the point in p256_x3/p256_y3 becomes the
# working list (64 byte numbers) and the last answer, as a list
# value in a fresh array.
p256_write_point:
    push %rbx
    push %r12
    lea p256_buf(%rip), %rdi
    lea p256_x3(%rip), %rsi
    call p256_to_bytes
    lea p256_buf+32(%rip), %rdi
    lea p256_y3(%rip), %rsi
    call p256_to_bytes
    xor %rbx, %rbx                  # rbx = byte index
.Lwp_make:
    cmp $64, %rbx
    jae .Lwp_done
    lea p256_buf(%rip), %rax
    movzbq (%rax,%rbx,1), %rdi
    push %rbx
    call int_value                  # rax = the byte as a value
    pop %rbx
    mov tmp_items(%rip), %rdx
    mov %rax, (%rdx,%rbx,8)
    inc %rbx
    jmp .Lwp_make
.Lwp_done:
    mov tmp_items(%rip), %rax
    mov cur_items(%rip), %rdx
    mov $64, %rcx
    xor %rbx, %rbx
.Lwp_copy:
    cmp %rcx, %rbx
    jae .Lwp_copied
    mov (%rax,%rbx,8), %rsi
    mov %rsi, (%rdx,%rbx,8)
    inc %rbx
    jmp .Lwp_copy
.Lwp_copied:
    mov %rcx, cur_count(%rip)
    mov $512, %rdi                  # 64 * 8 bytes
    call alloc
    mov %rax, %r12                  # r12 = fresh array
    xor %rbx, %rbx
.Lwp_ans_copy:
    cmp cur_count(%rip), %rbx
    jae .Lwp_ans_built
    mov tmp_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    mov %rcx, (%r12,%rbx,8)
    inc %rbx
    jmp .Lwp_ans_copy
.Lwp_ans_built:
    mov %r12, %rdi
    mov cur_count(%rip), %rsi
    lea hist_list(%rip), %rdx
    call value_new_list
    mov %rax, last_ans(%rip)
    pop %r12
    pop %rbx
    ret

# cmd_point_fn: Point double / add / multiply. The word double,
# add, or multiply among the rest words picks the operation.
# `Point double` takes one item, a 64-byte point list.
# `Point add` takes two items, each a 64-byte point list.
# `Point multiply` takes two items, a 32-byte scalar then a
# 64-byte point. The result is the point as a flat list of 64
# byte numbers. 64 zero bytes is the point at infinity, on
# input and on output. A point not on the curve, or malformed
# input, is a failure: neither AND the message, and the list is
# unchanged.
cmd_point_fn:
    push %rbx
    push %r12
    push %r13
    xor %rbx, %rbx                  # rbx = word index
    mov $-1, %r12                   # r12 = the operation: -1 none
.Lpt_scan:
    cmp d_nwords(%rip), %rbx
    jae .Lpt_scanned
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea str_double(%rip), %rdx
    mov $6, %rcx
    call memeq_ci                   # rax = 1 when this word is 'double'
    test %rax, %rax
    jne .Lpt_is_double
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea str_add(%rip), %rdx
    mov $3, %rcx
    call memeq_ci                   # rax = 1 when this word is 'add'
    test %rax, %rax
    jne .Lpt_is_add
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea str_multiply(%rip), %rdx
    mov $8, %rcx
    call memeq_ci                   # rax = 1 when this word is 'multiply'
    test %rax, %rax
    jne .Lpt_is_multiply
    inc %rbx
    jmp .Lpt_scan
.Lpt_is_double:
    mov $0, %r12
    jmp .Lpt_scanned
.Lpt_is_add:
    mov $1, %r12
    jmp .Lpt_scanned
.Lpt_is_multiply:
    mov $2, %r12
.Lpt_scanned:
    cmp $0, %r12
    jge .Lpt_have_sub
    # No operation word: fail.
    call set_last_answer_neither
    lea msg_no_understand_point(%rip), %rsi
    call print_cstr
    cmpq $0, d_nwords(%rip)
    je .Lpt_no_words
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rsi
    lea d_words_len(%rip), %rax
    mov (%rax), %rdx
    call print_str
    lea msg_not_point_cmd(%rip), %rsi
    call print_cstr
    jmp .Lpt_fail_nl
.Lpt_no_words:
    lea msg_point_needs_sub(%rip), %rsi
    call print_cstr
.Lpt_fail_nl:
    call print_newline
    jmp .Lpt_ret
.Lpt_have_sub:
    # Double needs one item; add and multiply need two.
    cmp $0, %r12
    je .Lpt_need1
    mov $2, %r13
    jmp .Lpt_check_count
.Lpt_need1:
    mov $1, %r13
.Lpt_check_count:
    cmp cur_count(%rip), %r13
    je .Lpt_count_ok
    call set_last_answer_neither
    lea msg_no_understand_point(%rip), %rsi
    call print_cstr
    cmp $0, %r12
    je .Lpt_need_double_msg
    cmp $1, %r12
    je .Lpt_need_add_msg
    lea msg_point_mul_needs(%rip), %rsi
    call print_cstr
    jmp .Lpt_fail_nl
.Lpt_need_double_msg:
    lea msg_point_double_needs(%rip), %rsi
    call print_cstr
    jmp .Lpt_fail_nl
.Lpt_need_add_msg:
    lea msg_point_add_needs(%rip), %rsi
    call print_cstr
    jmp .Lpt_fail_nl
.Lpt_count_ok:
    cmp $2, %r12
    je .Lpt_multiply
    cmp $1, %r12
    je .Lpt_add
    # Double: one point in, the doubled point out.
    mov cur_items(%rip), %rax
    mov (%rax), %rdi
    lea p256_x1(%rip), %rsi
    lea p256_y1(%rip), %rdx
    call p256_read_point            # rax = 0, 1, or 2
    test %rax, %rax
    jne .Lpt_bad0
    call p256_point_double
    call p256_write_point
    jmp .Lpt_ret
.Lpt_bad0:
    xor %rbx, %rbx                  # the first item failed
    jmp .Lpt_fail_point
.Lpt_add:
    mov cur_items(%rip), %rax
    mov (%rax), %rdi
    lea p256_x1(%rip), %rsi
    lea p256_y1(%rip), %rdx
    call p256_read_point
    test %rax, %rax
    jne .Lpt_bad0
    mov cur_items(%rip), %rax
    mov 8(%rax), %rdi
    lea p256_x2(%rip), %rsi
    lea p256_y2(%rip), %rdx
    call p256_read_point
    test %rax, %rax
    jne .Lpt_bad1
    call p256_point_add
    call p256_write_point
    jmp .Lpt_ret
.Lpt_bad1:
    mov $1, %rbx                   # the second item failed
    jmp .Lpt_fail_point
.Lpt_multiply:
    mov cur_items(%rip), %rax
    mov (%rax), %rdi
    call p256_read_scalar
    test %rax, %rax
    jne .Lpt_fail_scalar
    mov cur_items(%rip), %rax
    mov 8(%rax), %rdi
    lea p256_x1(%rip), %rsi
    lea p256_y1(%rip), %rdx
    call p256_read_point
    test %rax, %rax
    jne .Lpt_bad1
    call p256_scalar_mul
    call p256_write_point
    jmp .Lpt_ret
.Lpt_fail_point:
    # rbx = the item that failed, rax = 1 (not a point) or 2
    # (not on the curve). Print it, then fail.
    push %rax
    call set_last_answer_neither
    lea msg_no_understand_point(%rip), %rsi
    call print_cstr
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text                 # rax = length, scratch1 = text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    call print_str
    pop %rax
    cmp $2, %rax
    je .Lpt_off_curve_msg
    lea msg_not_point(%rip), %rsi
    call print_cstr
    jmp .Lpt_fail_nl
.Lpt_off_curve_msg:
    lea msg_not_on_curve(%rip), %rsi
    call print_cstr
    jmp .Lpt_fail_nl
.Lpt_fail_scalar:
    call set_last_answer_neither
    lea msg_no_understand_point(%rip), %rsi
    call print_cstr
    mov cur_items(%rip), %rax
    mov (%rax), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    call print_str
    lea msg_not_scalar(%rip), %rsi
    call print_cstr
    jmp .Lpt_fail_nl
.Lpt_ret:
    pop %r13
    pop %r12
    pop %rbx
    ret

# verify_read_bytes: read a list of byte numbers into p256_der.
# In: rdi = the value. Out: rax = the count (0 to 128) when the
# value is a list of that many byte numbers, -1 when it is not.
# The count is also kept in p256_der_len. The number check is
# the one from p256_read_bytes: history "number", at most three
# digits past the sign and leading zeros, value 0-255.
verify_read_bytes:
    push %rbx
    push %r12
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r14                  # r14 = the value
    mov V_ITEMS(%r14), %rax
    test %rax, %rax
    je .Lvrb_bad
    mov %rax, %r15                  # r15 = the items array
    mov V_COUNT(%r14), %rax
    cmp $128, %rax
    ja .Lvrb_bad
    xor %rbx, %rbx                  # rbx = byte index
.Lvrb_loop:
    cmp V_COUNT(%r14), %rbx
    jae .Lvrb_ok
    mov (%r15,%rbx,8), %rbp         # rbp = the item
    lea hist_number(%rip), %rax
    cmp %rax, V_HIST(%rbp)
    jne .Lvrb_bad
    mov V_TEXT(%rbp), %rdi
    call strlen                     # rax = text length
    mov %rax, %rcx                  # rcx = length
    xor %rdx, %rdx                  # rdx = position
    movzbq (%rdi), %rax
    cmp $'-', %rax
    je .Lvrb_sign
    cmp $'+', %rax
    jne .Lvrb_zeros
.Lvrb_sign:
    inc %rdx
.Lvrb_zeros:
    cmp %rcx, %rdx
    jae .Lvrb_digits_done
    cmpb $'0', (%rdi,%rdx,1)
    jne .Lvrb_digits_done
    inc %rdx
    jmp .Lvrb_zeros
.Lvrb_digits_done:
    mov %rcx, %rax
    sub %rdx, %rax                  # rax = digits past sign and zeros
    cmp $3, %rax
    ja .Lvrb_bad
    mov %rbp, %rdi
    call value_to_int               # rax = number, rdx = 1 or 0
    test %rdx, %rdx
    je .Lvrb_bad
    cmp $0, %rax
    jl .Lvrb_bad
    cmp $255, %rax
    ja .Lvrb_bad
    lea p256_der(%rip), %rdx
    mov %al, (%rdx,%rbx,1)
    inc %rbx
    jmp .Lvrb_loop
.Lvrb_ok:
    mov %rbx, %rax
    mov %rbx, p256_der_len(%rip)
    jmp .Lvrb_ret
.Lvrb_bad:
    mov $-1, %rax
.Lvrb_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r12
    pop %rbx
    ret

# verify_parse_der: parse the DER signature in p256_der.
# Out: rax = 0 when it parses (r in p256_n_r, s in p256_n_s),
# 1 when the DER is malformed, 2 when it parses but r or s is
# at least 2^256 (a 33-byte integer without a leading zero):
# well-formed DER, but out of range, so the caller answers
# false. A non-minimal integer (a leading zero the next byte
# does not need) is malformed, as is an integer length outside
# 1..33, a sequence length that does not match the input, or
# trailing bytes after the sequence.
verify_parse_der:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    xor %r15, %r15                  # r15 = out-of-range flag
    lea p256_der(%rip), %r12        # r12 = the bytes
    mov p256_der_len(%rip), %r13    # r13 = the length
    cmp $2, %r13
    jb .Lvpd_bad
    cmpb $0x30, (%r12)
    jne .Lvpd_bad
    movzbq 1(%r12), %rax            # the length byte
    test $0x80, %rax
    jne .Lvpd_long
    mov $2, %rbx                    # rbx = position
    jmp .Lvpd_len
.Lvpd_long:
    cmp $0x81, %rax
    jne .Lvpd_bad
    cmp $3, %r13
    jb .Lvpd_bad
    movzbq 2(%r12), %rax            # the total length
    mov $3, %rbx
.Lvpd_len:
    mov %rbx, %r14
    add %rax, %r14                  # r14 = end = pos + total
    cmp %r13, %r14
    jne .Lvpd_bad
    xor %rbp, %rbp                  # rbp = integer 0 (r), then 1 (s)
.Lvpd_int:
    mov %rbx, %rax
    add $2, %rax
    cmp %r14, %rax
    ja .Lvpd_bad
    cmpb $0x02, (%r12,%rbx,1)
    jne .Lvpd_bad
    movzbq 1(%r12,%rbx,1), %rax    # rax = the integer length
    cmp $1, %rax
    jb .Lvpd_bad
    cmp $33, %rax
    ja .Lvpd_bad
    mov %rax, %rcx                  # rcx = the integer length
    lea 2(%rbx,%rcx,1), %rax        # pos + 2 + length
    cmp %r14, %rax
    ja .Lvpd_bad
    # Non-minimal: a leading zero the next byte does not need.
    cmp $1, %rcx
    je .Lvpd_body_ok
    cmpb $0, 2(%r12,%rbx,1)
    jne .Lvpd_body_ok
    cmpb $0x80, 3(%r12,%rbx,1)
    jae .Lvpd_body_ok
    jmp .Lvpd_bad
.Lvpd_body_ok:
    # A 33-byte integer without a leading zero is at least
    # 2^256: out of range. Remember it, skip the conversion,
    # and still check the rest of the structure.
    cmp $33, %rcx
    jne .Lvpd_convert
    cmpb $0, 2(%r12,%rbx,1)
    je .Lvpd_convert
    mov $1, %r15
    add $2, %rbx
    add %rcx, %rbx
    jmp .Lvpd_next
.Lvpd_convert:
    # Copy the body right-aligned into p256_intbuf. A 33-byte
    # integer with a leading zero loses the zero: the value is
    # the 32 bytes after it. memcpy spends rcx as its counter,
    # and p256_from_bytes spends it too, while the position
    # advance below still needs the integer length: keep it in
    # p256_der_ilen across the whole conversion.
    mov %rcx, p256_der_ilen(%rip)
    mov %rcx, %rdx                  # rdx = the copy length
    lea 2(%r12,%rbx,1), %rsi        # rsi = the body
    cmp $33, %rcx
    jne .Lvpd_copy
    cmpb $0, (%rsi)
    jne .Lvpd_copy
    inc %rsi
    dec %rdx
.Lvpd_copy:
    lea p256_intbuf(%rip), %rdi
    movq $0, (%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    mov $32, %rax
    sub %rdx, %rax
    add %rax, %rdi
    call memcpy
    cmp $0, %rbp
    je .Lvpd_to_r
    lea p256_n_s(%rip), %rdi
    jmp .Lvpd_from
.Lvpd_to_r:
    lea p256_n_r(%rip), %rdi
.Lvpd_from:
    lea p256_intbuf(%rip), %rsi
    call p256_from_bytes
    mov p256_der_ilen(%rip), %rcx   # restore the integer length
    add $2, %rbx
    add %rcx, %rbx
.Lvpd_next:
    inc %rbp
    cmp $2, %rbp
    jb .Lvpd_int
    cmp %r14, %rbx
    jne .Lvpd_bad
    test %r15, %r15
    jne .Lvpd_big
    xor %rax, %rax
    jmp .Lvpd_ret
.Lvpd_big:
    mov $2, %rax
    jmp .Lvpd_ret
.Lvpd_bad:
    mov $1, %rax
.Lvpd_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# verify_fail: fail with "I do not understand the verify: " +
# the item's text + the suffix, and neither as the last
# answer. In: rdi = the item value, rsi = the suffix string.
verify_fail:
    push %rbx
    push %r12
    mov %rdi, %r12
    mov %rsi, %rbx
    call set_last_answer_neither
    lea msg_no_understand_verify(%rip), %rsi
    call print_cstr
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text                 # rax = length, scratch1 = text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    call print_str
    mov %rbx, %rsi
    call print_cstr
    call print_newline
    pop %r12
    pop %rbx
    ret

# verify_set_answer: the logic word in rdi (pointer), rsi
# (length), rdx (history) becomes the working list (one item)
# and the last answer.
verify_set_answer:
    call value_new_word             # rax = the value
    mov cur_items(%rip), %rdx
    mov %rax, (%rdx)
    movq $1, cur_count(%rip)
    mov %rax, last_ans(%rip)
    ret

# cmd_verify_fn: Verify signature. The working list holds four
# items in order: the hash (32 bytes), the signature (DER
# bytes, as a list of byte numbers), and the public key's x and
# y (32 bytes each). The result is a logic value: true when the
# signature verifies, false when it does not. The list becomes
# that single value, and it is also the last answer. The check
# is the standard one: r and s in [1, n-1], w = s^-1 mod n,
# u1 = e*w mod n, u2 = r*w mod n, P = u1*G + u2*Q; valid when P
# is not infinity and P.x mod n == r. A well-formed signature
# that does not verify gives false, a legitimate answer, not a
# failure. Malformed input is a failure: neither AND the
# message, and the list is unchanged.
cmd_verify_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov cur_count(%rip), %rax
    cmp $4, %rax
    je .Lvf_count_ok
    call set_last_answer_neither
    lea msg_no_understand_verify(%rip), %rsi
    call print_cstr
    lea msg_verify_needs(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lvf_ret
.Lvf_count_ok:
    # The hash: item 0, 32 bytes.
    mov cur_items(%rip), %rax
    mov (%rax), %rdi
    mov $32, %rsi
    call p256_read_bytes            # p256_buf = the hash bytes
    test %rax, %rax
    jne .Lvf_bad_hash
    lea p256_n_e(%rip), %rdi
    lea p256_buf(%rip), %rsi
    call p256_from_bytes
    # The signature: item 1, DER bytes of any length to 128.
    mov cur_items(%rip), %rax
    mov 8(%rax), %rdi
    call verify_read_bytes
    test %rax, %rax
    js .Lvf_bad_sig
    call verify_parse_der           # rax = 0 ok, 1 malformed, 2 big
    cmp $1, %rax
    je .Lvf_bad_der
    cmp $2, %rax
    je .Lvf_false                   # out of range: false
    # The key's x: item 2, 32 bytes.
    mov cur_items(%rip), %rax
    mov 16(%rax), %rdi
    mov $32, %rsi
    call p256_read_bytes
    test %rax, %rax
    jne .Lvf_bad_key_x
    lea p256_n_qx(%rip), %rdi
    lea p256_buf(%rip), %rsi
    call p256_from_bytes
    # The key's y: item 3, 32 bytes.
    mov cur_items(%rip), %rax
    mov 24(%rax), %rdi
    mov $32, %rsi
    call p256_read_bytes
    test %rax, %rax
    jne .Lvf_bad_key_y
    lea p256_n_qy(%rip), %rdi
    lea p256_buf(%rip), %rsi
    call p256_from_bytes
    # Q must be on the curve, and not infinity: infinity is
    # not a public key.
    lea p256_n_qx(%rip), %rdi
    lea p256_n_qy(%rip), %rsi
    call p256_on_curve
    test %rax, %rax
    je .Lvf_off_curve
    lea p256_n_qx(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    je .Lvf_on_curve
    lea p256_n_qy(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    je .Lvf_on_curve
    jmp .Lvf_off_curve
.Lvf_on_curve:
    # r and s in [1, n-1]: outside, the signature cannot
    # verify, so the answer is false, not a failure.
    lea p256_n_r(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    jne .Lvf_false
    lea p256_n_r(%rip), %rdi
    lea p256_n(%rip), %rsi
    call p256_cmp
    test %rax, %rax
    jns .Lvf_false                  # r >= n: false
    lea p256_n_s(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    jne .Lvf_false
    lea p256_n_s(%rip), %rdi
    lea p256_n(%rip), %rsi
    call p256_cmp
    test %rax, %rax
    jns .Lvf_false                  # s >= n: false
    # w = s^-1 mod n.
    lea p256_n_w(%rip), %rdi
    lea p256_n_s(%rip), %rsi
    call p256_inv_n
    # u1 = e*w mod n.
    lea p256_n_u1(%rip), %rdi
    lea p256_n_e(%rip), %rsi
    lea p256_n_w(%rip), %rdx
    call p256_mulmod_n
    # u2 = r*w mod n.
    lea p256_n_u2(%rip), %rdi
    lea p256_n_r(%rip), %rsi
    lea p256_n_w(%rip), %rdx
    call p256_mulmod_n
    # P1 = u1*G, saved while u2*Q is computed.
    lea p256_k(%rip), %rdi
    lea p256_n_u1(%rip), %rsi
    call p256_copy
    lea p256_x1(%rip), %rdi
    lea p256_gx_const(%rip), %rsi
    call p256_copy
    lea p256_y1(%rip), %rdi
    lea p256_gy_const(%rip), %rsi
    call p256_copy
    call p256_scalar_mul            # P1 in x3/y3
    lea p256_vx(%rip), %rdi
    lea p256_x3(%rip), %rsi
    call p256_copy
    lea p256_vy(%rip), %rdi
    lea p256_y3(%rip), %rsi
    call p256_copy
    # P2 = u2*Q.
    lea p256_k(%rip), %rdi
    lea p256_n_u2(%rip), %rsi
    call p256_copy
    lea p256_x1(%rip), %rdi
    lea p256_n_qx(%rip), %rsi
    call p256_copy
    lea p256_y1(%rip), %rdi
    lea p256_n_qy(%rip), %rsi
    call p256_copy
    call p256_scalar_mul            # P2 in x3/y3
    # P = P1 + P2.
    lea p256_x2(%rip), %rdi
    lea p256_x3(%rip), %rsi
    call p256_copy
    lea p256_y2(%rip), %rdi
    lea p256_y3(%rip), %rsi
    call p256_copy
    lea p256_x1(%rip), %rdi
    lea p256_vx(%rip), %rsi
    call p256_copy
    lea p256_y1(%rip), %rdi
    lea p256_vy(%rip), %rsi
    call p256_copy
    call p256_point_add             # P in x3/y3
    # P at infinity cannot verify.
    lea p256_x3(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    je .Lvf_check_x
    lea p256_y3(%rip), %rdi
    call p256_is_zero
    test %rax, %rax
    je .Lvf_check_x
    jmp .Lvf_false
.Lvf_check_x:
    # P.x mod n: P.x < p < 2n, so one conditional subtract.
    lea p256_x3(%rip), %rdi
    lea p256_n(%rip), %rsi
    call p256_cmp
    test %rax, %rax
    js .Lvf_cmp_r                   # x < n already
    lea p256_x3(%rip), %rdi
    call p256_sub_n                 # x -= n
.Lvf_cmp_r:
    lea p256_x3(%rip), %rdi
    lea p256_n_r(%rip), %rsi
    call p256_cmp
    test %rax, %rax
    jne .Lvf_false
    lea str_true(%rip), %rdi
    mov $4, %rsi
    lea hist_verified(%rip), %rdx
    call verify_set_answer
    jmp .Lvf_ret
.Lvf_false:
    lea str_false(%rip), %rdi
    mov $5, %rsi
    lea hist_verified(%rip), %rdx
    call verify_set_answer
    jmp .Lvf_ret
.Lvf_bad_hash:
    mov cur_items(%rip), %rax
    mov (%rax), %rdi
    lea msg_not_hash(%rip), %rsi
    call verify_fail
    jmp .Lvf_ret
.Lvf_bad_sig:
    mov cur_items(%rip), %rax
    mov 8(%rax), %rdi
    lea msg_not_signature(%rip), %rsi
    call verify_fail
    jmp .Lvf_ret
.Lvf_bad_der:
    mov cur_items(%rip), %rax
    mov 8(%rax), %rdi
    lea msg_not_der(%rip), %rsi
    call verify_fail
    jmp .Lvf_ret
.Lvf_bad_key_x:
    mov cur_items(%rip), %rax
    mov 16(%rax), %rdi
    lea msg_not_key(%rip), %rsi
    call verify_fail
    jmp .Lvf_ret
.Lvf_bad_key_y:
    mov cur_items(%rip), %rax
    mov 24(%rax), %rdi
    lea msg_not_key(%rip), %rsi
    call verify_fail
    jmp .Lvf_ret
.Lvf_off_curve:
    call set_last_answer_neither
    lea msg_no_understand_verify(%rip), %rsi
    call print_cstr
    mov cur_items(%rip), %rax
    mov 16(%rax), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text                 # rax = length, scratch1 = text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    call print_str
    lea msg_verify_comma(%rip), %rsi
    call print_cstr
    mov cur_items(%rip), %rax
    mov 24(%rax), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text
    mov %rax, %rdx
    lea scratch1(%rip), %rsi
    call print_str
    lea msg_not_on_curve(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lvf_ret
.Lvf_ret:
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
    mov cur_items(%rip), %rax
    mov (%rax,%r13,8), %r12       # r12 = the key item
    mov %r13, %r14
    dec %r14                      # r14 = j
.Lsort_inner:
    cmp $0, %r14
    jl .Lsort_place
    mov cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    mov %r12, %rsi
    call value_cmp
    cmp $0, %rax
    jle .Lsort_place
    # items[j] is bigger than the key: move it one place up.
    mov cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    lea 1(%r14), %rcx
    mov %rdi, (%rax,%rcx,8)
    dec %r14
    jmp .Lsort_inner
.Lsort_place:
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rcx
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
    mov cur_items(%rip), %rax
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
    # A date form first: Add N days/years to [date] adds to a
    # date, it does not add items. See date_shift.
    call date_shift_form
    test %rax, %rax
    je .Ladd_old
    pop %r13
    pop %r12
    pop %rbx
    jmp date_add_entry
.Ladd_old:
    mov d_nwords(%rip), %r12
    test %r12, %r12
    je .Ladd_done
    call list_ensure_one
    test %rax, %rax
    jne .Ladd_done                # a full list takes nothing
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
    mov cur_items(%rip), %rcx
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rcx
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

# accent_base: the plain letter for a Latin-1 accented letter,
# given the second byte of its two-byte UTF-8 form (the byte
# after 0xC3). In: rdi = second byte (0x80-0xBF). Out: rax = the
# base letter, or 0 when the letter has no plain base here (æ is
# not handled here: the caller folds it to two letters).
# The same table as the Python ACCENT_BASE.
accent_base:
    cmp $0x80, %rdi
    jb .Lab_no
    cmp $0x85, %rdi
    jbe .Lab_a
    cmp $0x87, %rdi
    je .Lab_c
    cmp $0x88, %rdi
    jb .Lab_no
    cmp $0x8B, %rdi
    jbe .Lab_e
    cmp $0x8F, %rdi
    jbe .Lab_i
    cmp $0x91, %rdi
    je .Lab_n
    cmp $0x92, %rdi
    jb .Lab_no
    cmp $0x96, %rdi
    jbe .Lab_o
    cmp $0x99, %rdi
    jb .Lab_no
    cmp $0x9C, %rdi
    jbe .Lab_u
    cmp $0xA0, %rdi
    jb .Lab_no
    cmp $0xA5, %rdi
    jbe .Lab_a
    cmp $0xA7, %rdi
    je .Lab_c
    cmp $0xA8, %rdi
    jb .Lab_no
    cmp $0xAB, %rdi
    jbe .Lab_e
    cmp $0xAF, %rdi
    jbe .Lab_i
    cmp $0xB1, %rdi
    je .Lab_n
    cmp $0xB2, %rdi
    jb .Lab_no
    cmp $0xB6, %rdi
    jbe .Lab_o
    cmp $0xB9, %rdi
    jb .Lab_no
    cmp $0xBC, %rdi
    jbe .Lab_u
    cmp $0xBF, %rdi
    je .Lab_y
.Lab_no:
    xor %rax, %rax
    ret
.Lab_a:
    mov $'a', %rax
    ret
.Lab_c:
    mov $'c', %rax
    ret
.Lab_e:
    mov $'e', %rax
    ret
.Lab_i:
    mov $'i', %rax
    ret
.Lab_n:
    mov $'n', %rax
    ret
.Lab_o:
    mov $'o', %rax
    ret
.Lab_u:
    mov $'u', %rax
    ret
.Lab_y:
    mov $'y', %rax
    ret

# normalize_buf: the plain form of a byte string. Accented Latin
# letters fold to their base (é to e, æ to ae), ASCII letters
# and digits stay, and every other byte goes away, except that
# when keep is 1 a space (or tab, or carriage return) is kept, so
# word boundaries survive. The plain form is never longer than
# the input. In: rdi = source, rsi = length, rdx = output,
# rcx = keep spaces (1/0). Out: rax = output length.
normalize_buf:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = source
    mov %rsi, %r13                # r13 = length
    mov %rdx, %r14                # r14 = output
    mov %rcx, %r15                # r15 = keep spaces
    xor %rbx, %rbx                # rbx = input position
    xor %rax, %rax                # rax = output length
.Lnb_loop:
    cmp %r13, %rbx
    jae .Lnb_done
    movzbq (%r12,%rbx,1), %rcx    # rcx = this byte
    cmp $0x80, %rcx
    jae .Lnb_wide
    # ASCII: a letter or digit stays as it is.
    cmp $'a', %rcx
    jb .Lnb_not_lower
    cmp $'z', %rcx
    jbe .Lnb_keep
.Lnb_not_lower:
    cmp $'A', %rcx
    jb .Lnb_not_upper
    cmp $'Z', %rcx
    jbe .Lnb_keep
.Lnb_not_upper:
    cmp $'0', %rcx
    jb .Lnb_not_digit
    cmp $'9', %rcx
    jbe .Lnb_keep
.Lnb_not_digit:
    # Anything else goes, unless it is a space to keep.
    test %r15, %r15
    je .Lnb_drop
    mov %rcx, %rdi
    push %rbx
    push %rax                     # save the output length
    call is_space                 # rax = 1 when a space
    mov %rax, %rdx                # rdx = the space test (rdx is free)
    pop %rax                      # rax = output length again
    pop %rbx
    test %rdx, %rdx
    je .Lnb_drop
    # Keep the space byte itself: rcx still holds it.
    jmp .Lnb_keep
.Lnb_keep:
    movb %cl, (%r14,%rax,1)       # one byte, not eight
    inc %rax
    inc %rbx
    jmp .Lnb_loop
.Lnb_drop:
    inc %rbx
    jmp .Lnb_loop
.Lnb_wide:
    # A byte at or above 0x80: a two-byte Latin-1 letter starts
    # with 0xC3, and Ÿ is 0xC5 0xB8. Anything else is dropped.
    cmp $0xC3, %rcx
    je .Lnb_c3
    cmp $0xC5, %rcx
    jne .Lnb_drop
    # Ÿ: the next byte must be 0xB8.
    mov %rbx, %rcx
    inc %rcx
    cmp %r13, %rcx
    jae .Lnb_drop
    movzbq (%r12,%rcx,1), %rcx
    cmp $0xB8, %rcx
    jne .Lnb_drop
    mov $'y', %rcx
    movb %cl, (%r14,%rax,1)
    inc %rax
    add $2, %rbx
    jmp .Lnb_loop
.Lnb_c3:
    # The next byte must be a continuation byte.
    mov %rbx, %rcx
    inc %rcx
    cmp %r13, %rcx
    jae .Lnb_drop
    movzbq (%r12,%rcx,1), %rcx    # rcx = second byte
    cmp $0x80, %rcx
    jb .Lnb_drop
    cmp $0xBF, %rcx
    ja .Lnb_drop
    # æ folds to two letters.
    cmp $0x86, %rcx
    je .Lnb_ae
    cmp $0xA6, %rcx
    je .Lnb_ae
    mov %rcx, %rdi
    push %rbx
    push %rax                     # save the output length
    call accent_base              # rax = base letter, or 0
    mov %rax, %rcx                # rcx = base letter
    pop %rax                      # rax = output length again
    pop %rbx
    test %rcx, %rcx
    je .Lnb_drop2                 # no plain base: drop both bytes
    movb %cl, (%r14,%rax,1)
    inc %rax
    add $2, %rbx
    jmp .Lnb_loop
.Lnb_ae:
    mov $'a', %rcx
    movb %cl, (%r14,%rax,1)
    inc %rax
    mov $'e', %rcx
    movb %cl, (%r14,%rax,1)
    inc %rax
    add $2, %rbx
    jmp .Lnb_loop
.Lnb_drop2:
    add $2, %rbx
    jmp .Lnb_loop
.Lnb_done:
    pop %r15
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
# The match is exact: "-2" is not "2". Find and Match use the
# plain form instead (see value_has_word_plain).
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

# value_has_word_plain: does a value contain a word, on plain
# forms? The comparison folds accents to their base and drops
# every other non-letter non-digit, so "(la" matches "la",
# "fée)" matches "fée" and "fee", and "555-0101" still matches
# "555-0101". Only Find and Match use this; every other command
# compares words exactly, so a COSE key of -2 stays distinct
# from 2. A word that normalizes to nothing (only punctuation)
# still matches only itself, exactly.
# In: rdi = value, rsi = word pointer, rdx = word length.
# Out: rax = 1/0.
value_has_word_plain:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r15                # r15 = the value
    mov %rsi, %r12                # r12 = the word
    mov %rdx, %r13                # r13 = the word length
    # Normalize the word asked for, into norm_word.
    mov %r12, %rdi
    mov %r13, %rsi
    lea norm_word(%rip), %rdx
    xor %rcx, %rcx                # no spaces kept in one word
    call normalize_buf            # rax = plain length
    test %rax, %rax
    jne .Lvhwp_norm
    # The word is only punctuation, so it normalizes to nothing:
    # compare it exactly, as before.
    mov %r15, %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    jmp value_has_word
.Lvhwp_norm:
    mov %rax, %r13                # r13 = plain word length
    lea norm_word(%rip), %r12     # r12 = plain word
    # Get the value's plain text into scratch1.
    mov %r15, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    # Normalize the text, keeping its spaces, into norm_text.
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    lea norm_text(%rip), %rdx
    mov $1, %rcx
    call normalize_buf            # rax = plain text length
    # Split the plain text into words (w_ptr/w_len/w_count).
    lea norm_text(%rip), %rdi
    mov %rax, %rsi
    call split_words
    mov w_count(%rip), %r14
    xor %rbx, %rbx
.Lvhwp_loop:
    cmp %r14, %rbx
    jae .Lvhwp_no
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
    jne .Lvhwp_yes
    inc %rbx
    jmp .Lvhwp_loop
.Lvhwp_no:
    xor %rax, %rax
    jmp .Lvhwp_done
.Lvhwp_yes:
    mov $1, %rax
.Lvhwp_done:
    pop %r15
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
    mov tmp_items(%rip), %rax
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
    mov part_items(%rip), %rcx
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
    mov 8(%rsp), %rdx             # rdx = piece count
    cmp mem_entry_limit(%rip), %rdx
    jae .Lsp_build
    inc %rdx                      # room for one more piece
    push %rax                     # the piece value, across the ensure
    mov %rdx, %rdi
    call list_ensure_room
    pop %rax
    mov 8(%rsp), %rdx
    mov tmp_items(%rip), %rcx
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
    mov 8(%rsp), %rdx             # rdx = piece count
    cmp mem_entry_limit(%rip), %rdx
    jae .Lsp_build
    inc %rdx                      # room for one more piece
    push %rax                     # the piece value, across the ensure
    mov %rdx, %rdi
    call list_ensure_room
    pop %rax
    mov 8(%rsp), %rdx
    mov tmp_items(%rip), %rcx
    mov %rax, (%rcx,%rdx,8)
    incq 8(%rsp)
.Lsp_build:
    # The working list becomes the pieces.
    mov 8(%rsp), %rcx             # rcx = piece count
    xor %rdx, %rdx
.Lsp_copy:
    cmp %rcx, %rdx
    jae .Lsp_set
    mov tmp_items(%rip), %rax
    mov (%rax,%rdx,8), %rax
    mov cur_items(%rip), %rsi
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
    mov tmp_items(%rip), %rax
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
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    push %rbx
    push %r12
    call item_has_found           # rax = 1 when this item separates
    pop %r12
    pop %rbx
    test %rax, %rax
    jne .Lsp_separator
    # Not a separator: add it to the current part.
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rax
    mov tmp_items(%rip), %rdx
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
    mov part_items(%rip), %rax
    mov (%rax,%rdx,8), %rax
    mov cur_items(%rip), %rsi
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
    mov %r12, %rsi
    add %rdx, %rsi                # rsi = N + index
    mov (%rax,%rsi,8), %rax
    mov tmp_items(%rip), %rsi
    mov %rax, (%rsi,%rdx,8)
    inc %rdx
    jmp .Lga_rem
.Lga_rem_done:
    mov cur_items(%rip), %rax
    mov %r14, (%rax)              # cur_items[0] = the gathered list
    xor %rdx, %rdx
.Lga_put:
    cmp %rcx, %rdx
    jae .Lga_put_done
    mov tmp_items(%rip), %rax
    mov (%rax,%rdx,8), %rax
    mov cur_items(%rip), %rsi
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
    mov cur_items(%rip), %rax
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
    cmp mem_entry_limit(%rip), %r12
    jae .Lfl_build                # the flattened list is capped, like Python
    cmp list_cap(%rip), %r12
    jb .Lfl_room
    push %rcx
    mov %r12, %rdi
    inc %rdi
    call list_ensure_room
    pop %rcx
.Lfl_room:
    mov (%r13,%rcx,8), %rax
    mov tmp_items(%rip), %rdx
    mov %rax, (%rdx,%r12,8)
    inc %r12
    inc %rcx
    jmp .Lfl_inner
.Lfl_keep_word:
    cmp mem_entry_limit(%rip), %r12
    jae .Lfl_build                # the flattened list is capped, like Python
    cmp list_cap(%rip), %r12
    jb .Lfl_room2
    mov %r12, %rdi
    inc %rdi
    call list_ensure_room
.Lfl_room2:
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rax
    mov tmp_items(%rip), %rdx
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
    mov tmp_items(%rip), %rax
    mov (%rax,%rdx,8), %rax
    mov cur_items(%rip), %rsi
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
    mov %rcx, (%rax,%rbx,8)
    inc %rbx
    jmp .Lmk_u_loop
.Lmk_lower:
    xor %rbx, %rbx                # rbx = index
.Lmk_l_loop:
    cmp cur_count(%rip), %rbx
    jae .Lmk_done
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    push %rbx
    call replace_value
    mov %rax, %rcx                # rcx = the new value (save before lea)
    pop %rbx
    mov cur_items(%rip), %rax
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
    # (rbx = the code point. Write it as UTF-8. A high surrogate
    # pairs with the low one after it, the way JSON writes a
    # character past the basic plane; a lone surrogate is not a
    # character, so it becomes the replacement character instead,
    # and the text stays valid UTF-8.)
    cmp $0xD800, %rbx
    jb .Ljps_emit
    cmp $0xDBFF, %rbx
    jbe .Ljps_high
    cmp $0xDFFF, %rbx
    jbe .Ljps_lone
    jmp .Ljps_emit
.Ljps_lone:
    # A low surrogate on its own: the replacement character.
    mov $0xFFFD, %rbx
    jmp .Ljps_emit
.Ljps_high:
    # A high surrogate: is there "\uDC00"-"\uDFFF" right after
    # this escape? rcx is the position after the four hex digits,
    # and the pair needs six more bytes.
    push %rcx
    mov json_len(%rip), %rax
    sub %rcx, %rax
    cmp $6, %rax
    jb .Ljps_pair_lone
    movzbq (%r14,%rcx,1), %rax
    cmp $'\\', %rax
    jne .Ljps_pair_lone
    movzbq 1(%r14,%rcx,1), %rax
    cmp $'u', %rax
    jne .Ljps_pair_lone
    # Parse the four hex digits at rcx+2 into rdx, or fail to
    # lone when a digit is not hex.
    add $2, %rcx
    xor %rdx, %rdx
    mov $4, %r8
.Ljps_pair_hex:
    test %r8, %r8
    je .Ljps_pair_done
    movzbq (%r14,%rcx,1), %rax
    cmp $'0', %rax
    jb .Ljps_pair_lone
    cmp $'9', %rax
    jbe .Ljps_pair_digit
    cmp $'a', %rax
    jb .Ljps_pair_lone
    cmp $'f', %rax
    jbe .Ljps_pair_lower
    cmp $'A', %rax
    jb .Ljps_pair_lone
    cmp $'F', %rax
    ja .Ljps_pair_lone
    sub $'A', %rax
    add $10, %rax
    jmp .Ljps_pair_add
.Ljps_pair_lower:
    sub $'a', %rax
    add $10, %rax
    jmp .Ljps_pair_add
.Ljps_pair_digit:
    sub $'0', %rax
.Ljps_pair_add:
    shl $4, %rdx
    add %rax, %rdx
    inc %rcx
    dec %r8
    jmp .Ljps_pair_hex
.Ljps_pair_done:
    cmp $0xDC00, %rdx
    jb .Ljps_pair_lone
    cmp $0xDFFF, %rdx
    ja .Ljps_pair_lone
    # A pair: the code point is 0x10000 + ((high - 0xD800) << 10)
    # + (low - 0xDC00). rcx is already past the second escape.
    pop %rax                      # drop the saved first position
    sub $0xD800, %rbx
    shl $10, %rbx
    sub $0xDC00, %rdx
    add %rdx, %rbx
    add $0x10000, %rbx
    jmp .Ljps_emit
.Ljps_pair_lone:
    pop %rcx                      # back to after the first escape
    mov $0xFFFD, %rbx
    jmp .Ljps_emit
.Ljps_emit:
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
    cmp $65536, %rbx
    jae .Ljps_utf8_4
    # Three bytes.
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
    jmp .Ljps_u_done
.Ljps_utf8_4:
    # Four bytes.
    mov %rbx, %rax
    shr $18, %rax
    or $240, %rax
    mov %al, (%r12,%r13,1)
    inc %r13
    mov %rbx, %rax
    shr $12, %rax
    and $63, %rax
    or $128, %rax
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
    jmp .Ljps_u_done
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
    # An items array on the heap, room for 8 values to start,
    # doubling as it fills (to 1024): a fixed 8 KB array per
    # parse leaked the heap when a store held a million records.
    mov $64, %rdi
    call alloc
    mov %rax, %r12                # r12 = items array
    xor %r13, %r13                # r13 = count
    movq $8, %r14                 # r14 = capacity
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
    # Room for one more? Double the array when full.
    cmp %r14, %r13
    jb .Ljpa_room
    push %rax                     # the parsed value
    mov %r14, %rax
    shl $1, %rax                  # the new capacity
    mov %rax, %r14
    shl $3, %rax                  # new capacity * 8 bytes
    mov %rax, %rdi
    call alloc                    # rax = the new items array
    mov %rax, %rdi                # the destination
    mov %r12, %rsi                # the old items array
    mov %r13, %rdx
    shl $3, %rdx                  # count * 8 bytes
    call memcpy                   # rdi still holds the new array
    mov %rdi, %r12                # the new items array
    pop %rax                      # the parsed value
.Ljpa_room:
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
    # An items array on the heap, room for 8 values to start,
    # doubling as it fills (to 1024): a fixed 8 KB array per
    # parse leaked the heap when a store held a million records.
    mov $64, %rdi
    call alloc
    mov %rax, %r12                # r12 = items array
    xor %r13, %r13                # r13 = count
    movq $8, %rbx                 # rbx = capacity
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
    mov %rax, %rcx                # rcx = key length
    # The key is copied into scratch2, so it is capped well inside
    # that buffer: the space and the value text still have to fit
    # after it.
    cmp $4096, %rcx
    jbe .Ljpo_key_ok
    mov $4096, %rcx
.Ljpo_key_ok:
    lea scratch2(%rip), %rdi      # destination: scratch2
    lea scratch1(%rip), %rsi      # source: scratch1
    mov %rcx, %rdx                # length: the key length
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
    movb $' ', (%rax,%rcx,1)
    lea 1(%rcx), %rcx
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
    # Room for one more? Double the array when full.
    cmp %rbx, %r13
    jb .Ljpo_room
    push %rax                     # the new word
    mov %rbx, %rax
    shl $1, %rax                  # the new capacity
    mov %rax, %rbx
    shl $3, %rax                  # new capacity * 8 bytes
    mov %rax, %rdi
    call alloc                    # rax = the new items array
    mov %rax, %rdi                # the destination
    mov %r12, %rsi                # the old items array
    mov %r13, %rdx
    shl $3, %rdx                  # count * 8 bytes
    call memcpy                   # rdi still holds the new array
    mov %rdi, %r12                # the new items array
    pop %rax                      # the new word
.Ljpo_room:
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

# write_str: write bytes to a file handle, through a buffer.
# In: rdi = file handle, rsi = pointer, rdx = length.
# The bytes are appended to a 16 MB staging buffer (db_buf, which
# the JSON Store path does not otherwise use) and flushed to the
# file with one write when the buffer fills, or by json_out_flush
# when the Store is done. It used to be one write syscall per
# call, and the JSON writer calls it once per character: storing
# the 1024-line requests.log (28 KB) took ~59 ms in syscalls
# alone, so every served page paid that on every request and
# 200 requests took ~11 s. Buffered, the same Store is a few
# large writes. Preserves the callee-saved registers, like the
# old one did (it used none); the flush path keeps the source
# pointer and length in callee-saved registers across write_all.
write_str:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = file handle (kept for the flush)
    mov %rsi, %r13                # r13 = source pointer
    mov %rdx, %r14                # r14 = bytes left to copy
.Lws_loop:
    test %r14, %r14
    je .Lws_done
    mov json_out_len(%rip), %rax
    mov $DB_BUF_SIZE, %rcx
    sub %rax, %rcx                # rcx = space left in the buffer
    test %rcx, %rcx
    je .Lws_flush
    cmp %r14, %rcx
    jbe .Lws_copy                 # space <= left: copy the space
    mov %r14, %rcx                # left < space: copy the rest
.Lws_copy:
    lea db_buf(%rip), %rbx
    add %rax, %rbx                # rbx = destination in the buffer
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %rcx, %rdx
    call memcpy
    add %rcx, json_out_len(%rip)
    add %rcx, %r13
    sub %rcx, %r14
    jmp .Lws_loop
.Lws_flush:
    call json_out_flush
    jmp .Lws_loop
.Lws_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# json_out_flush: write the buffered JSON bytes to the file, if
# any, and empty the buffer. The file handle is json_out_fd, set
# by store_json_file before it writes.
json_out_flush:
    cmpq $0, json_out_len(%rip)
    je .Ljof_done
    mov json_out_fd(%rip), %rdi
    lea db_buf(%rip), %rsi
    mov json_out_len(%rip), %rdx
    call write_all
    movq $0, json_out_len(%rip)
.Ljof_done:
    ret

    .section .bss
    .align 8
json_hex1:
    .skip 1
json_hex2:
    .skip 1
# The JSON Store's output buffer state: the file handle being
# written to, and how many bytes are staged in db_buf.
json_out_fd:
    .skip 8
json_out_len:
    .skip 8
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
# `Load [file] into [store].db` loads records from a file
# straight into a table store, one record per line: the word
# `into` marks the bulk form, the way `in` marks Find.
cmd_load_fn:
    cmpq $0, d_nwords(%rip)
    je .Lload_done
    lea str_kw_into(%rip), %rdi
    mov $4, %rsi
    call db_keyword
    cmp $0, %rax
    jl .Lload_plain
    push %rax                     # save the `into` index
    inc %rax
    cmp d_nwords(%rip), %rax
    jae .Lload_plain_pop         # `into` is the last word: old form
    lea d_words_ptr(%rip), %rcx
    mov (%rcx,%rax,8), %rdi
    lea d_words_len(%rip), %rcx
    mov (%rcx,%rax,8), %rsi
    lea str_db_ext(%rip), %rdx
    mov $3, %rcx
    call ends_with
    test %rax, %rax
    je .Lload_plain_pop          # not a .db name: old form
    # The source is the words before `into`, joined with spaces.
    mov (%rsp), %rdi
    call db_join_words
    test %rdx, %rdx
    je .Lload_no_src_pop
    push %rdx                     # save the source length
    mov 8(%rsp), %rax             # the `into` index
    inc %rax
    lea d_words_ptr(%rip), %rcx
    mov (%rcx,%rax,8), %rdi      # store name pointer
    lea d_words_len(%rip), %rcx
    mov (%rcx,%rax,8), %rsi      # store name length
    mov %rdi, %rdx                # rdx = store name pointer
    mov %rsi, %rcx                # rcx = store name length
    lea sep_buf(%rip), %rdi       # rdi = source pointer
    mov (%rsp), %rsi              # rsi = source length
    add $16, %rsp                 # drop the source length and `into` index
    call db_bulk_load_file
    ret
.Lload_no_src_pop:
    add $8, %rsp                  # drop the `into` index
    call set_last_answer_neither
    lea msg_db_no_load(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    mov d_rest_len(%rip), %rdx
    call print_str
    call print_newline
    ret
.Lload_plain_pop:
    add $8, %rsp                  # drop the `into` index
.Lload_plain:
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    call open_json_file
.Lload_done:
    ret

# cmd_list_fn: List a file: open it and show it. For a table
# store, its records. When the open fails, the failure message is
# the answer: nothing more is shown.
cmd_list_fn:
    cmpq $0, d_nwords(%rip)
    je .Llist_done
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    call open_json_file
    test %rax, %rax
    jne .Llist_done
    call show_current_text
.Llist_done:
    ret

# open_json_file: read a JSON file and make it the working list.
# In: rdi = file name pointer, rsi = file name length.
# Out: rax = 0 on success, 1 when a table store failed to open
# (neither AND the message; the working list is unchanged).
open_json_file:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    # A table store (.db) is read record by record, not as JSON.
    lea str_db_ext(%rip), %rdx
    mov $3, %rcx
    call ends_with
    test %rax, %rax
    jne .Lojf_db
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
    # The file must be valid UTF-8 text: a lone continuation byte
    # or a truncated sequence is not text the language can hold.
    # Fail cleanly (neither AND the message, the list unchanged)
    # before anything is parsed.
    mov %r15, %rdi
    mov %rbx, %rsi
    call valid_utf8
    test %rax, %rax
    jne .Lojf_utf8_ok
    call set_last_answer_neither
    lea msg_no_understand_file(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Lojf_done
.Lojf_utf8_ok:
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
    # words): its items become the list, truncated to the entry
    # limit, like Python: the list never holds more than the limit.
    # memcpy(dest, src, len): dest is cur_items, src is the
    # parsed list's items, len is count * 8.
    mov V_COUNT(%r12), %rcx
    cmp mem_entry_limit(%rip), %rcx
    jbe .Lojf_room
    mov mem_entry_limit(%rip), %rcx
.Lojf_room:
    push %rcx
    push %rdx
    mov %rcx, %rdi
    call list_ensure_room
    pop %rdx
    pop %rcx
    mov cur_items(%rip), %rdi
    mov %rdx, %rsi
    mov %rcx, %rdx
    shl $3, %rdx
    push %rcx
    call memcpy
    pop %rcx
    mov %rcx, cur_count(%rip)
    xor %rax, %rax                # success
    jmp .Lojf_done
.Lojf_text:
    # Not JSON: the file is plain text. Each line becomes one
    # text item in the working list (history 'line').
    mov %r15, %rdi
    mov %rbx, %rsi
    call open_text_lines
    xor %rax, %rax                # success
    jmp .Lojf_done
.Lojf_close_empty:
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lojf_empty:
    movq $0, cur_count(%rip)
    xor %rax, %rax                # success: a missing file is []
    jmp .Lojf_done
.Lojf_db:
    # A table store: db_open_file returns 0 on success, 1 on failure
    # (the message already printed), 2 when the store is too big
    # for memory mode (neither AND "The store is too big" here).
    mov %r12, %rdi
    mov %r13, %rsi
    call db_open_file
    cmp $2, %rax
    jne .Lojf_done
    call set_last_answer_neither
    lea msg_db_too_big(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Lojf_done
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
    cmp mem_entry_limit(%rip), %r15
    jae .Lotl_next
    # Make room for one more line, growing the arrays first.
    mov %r15, %rdi
    inc %rdi
    push %rbx
    push %r14
    push %r15
    call list_ensure_room
    pop %r15
    pop %r14
    pop %rbx
    lea (%r12,%r14,1), %rdi
    mov %rbx, %rsi
    lea hist_line(%rip), %rdx
    push %r14
    push %r15
    call value_new_word
    pop %r15
    pop %r14
    mov cur_items(%rip), %rcx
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
    # A table store (.db) is saved record by record, plus its index.
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    lea str_db_ext(%rip), %rdx
    mov $3, %rcx
    call ends_with
    test %rax, %rax
    jne .Lstore_db
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    call store_json_file
.Lstore_done:
    ret
.Lstore_db:
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    call db_store_file
    jmp .Lstore_done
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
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
    # The JSON writer buffers through write_str: set the buffer
    # state before it writes, and flush it when it is done.
    mov %r14, json_out_fd(%rip)
    movq $0, json_out_len(%rip)
    # Write the list as a JSON array at indent level 0.
    # Build a list value holding the working list, then write it.
    mov cur_items(%rip), %rdi
    mov cur_count(%rip), %rsi
    lea hist_stored(%rip), %rdx
    call value_new_list
    mov %rax, %rdi
    mov %r14, %rsi
    xor %rdx, %rdx
    call json_write_value
    call json_out_flush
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

# ==================================================================
# The table store: a database in a file.
#
# A store is two files. name.db holds the records, one per line,
# each line one compact JSON array of fields, like
# ["alice", "5551234", "main st"]. name.db.idx holds the index,
# one line per record, "offset key": the byte offset of the
# record's line first, so a key may hold spaces. The key is the
# first field of the record. A plain word or number in the list
# stores as a one-field record. Find reads the index first, then
# seeks straight to the record's line: it never reads the whole
# store. A missing key is a clean empty result, not a failure.
# A store or index that does not parse fails cleanly (neither AND
# the message), and the working list is unchanged. A store holds
# at most 8192 records and 16 MB; the index at most 1 MB. Past
# any cap, Store fails and writes nothing.
# ==================================================================

# db_build_path: path_buf = prog_dir + "/" + name.
# In: rdi = name pointer, rsi = name length.
db_build_path:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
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
    push %rcx
    call memcpy
    pop %rcx
    lea path_buf(%rip), %rax
    add %rcx, %rax
    add %r13, %rax
    movb $0, (%rax)
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_build_index_path: path_buf = prog_dir + "/" + name + ".idx".
# In: rdi = name pointer, rsi = name length.
db_build_index_path:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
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
    push %rcx
    call memcpy
    pop %rcx
    # rcx is dir_len + 1; add the name length, then ".idx".
    add %r13, %rcx
    lea path_buf(%rip), %rax
    lea (%rax,%rcx,1), %rdi
    lea str_idx_ext(%rip), %rsi
    mov $4, %rdx
    push %rcx
    call memcpy
    pop %rcx
    add $4, %rcx
    lea path_buf(%rip), %rax
    add %rcx, %rax
    movb $0, (%rax)
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_keyword: find a whole word among the rest words, ignoring case.
# In: rdi = word pointer, rsi = word length.
# Out: rax = its index, or -1 when the word is not there.
db_keyword:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    xor %rbx, %rbx
.Ldbk_loop:
    cmp d_nwords(%rip), %rbx
    jae .Ldbk_no
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    mov %r12, %rdx
    mov %r13, %rcx
    push %rbx
    call memeq_ci
    pop %rbx
    test %rax, %rax
    jne .Ldbk_found
    inc %rbx
    jmp .Ldbk_loop
.Ldbk_no:
    mov $-1, %rax
    jmp .Ldbk_done
.Ldbk_found:
    mov %rbx, %rax
.Ldbk_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_join_words: join the rest words before an index with single
# spaces, into sep_buf. In: rdi = end index (exclusive).
# Out: rax = sep_buf, rdx = length (0 when there are no words).
# The text is capped at the buffer, the way every other use of an
# item's text is capped.
db_join_words:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12                # r12 = end index
    lea sep_buf(%rip), %r13       # r13 = write position
    xor %rbx, %rbx                # rbx = word index
.Ldjw_loop:
    cmp %r12, %rbx
    jae .Ldjw_done
    # A space before every word but the first, when there is room.
    test %rbx, %rbx
    je .Ldjw_word
    lea sep_buf+SCRATCH_SIZE(%rip), %rax
    cmp %rax, %r13
    jae .Ldjw_done
    movb $' ', (%r13)
    inc %r13
.Ldjw_word:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rsi      # word pointer
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rdx      # word length
    # Copy at most what fits.
    lea sep_buf+SCRATCH_SIZE(%rip), %rax
    sub %r13, %rax                # rax = room left
    cmp %rdx, %rax
    cmovb %rax, %rdx              # rdx = min(word length, room)
    mov %r13, %rdi
    push %rbx
    push %r12
    push %r13
    push %rdx
    call memcpy
    pop %rdx
    pop %r13
    pop %r12
    pop %rbx
    add %rdx, %r13
    inc %rbx
    jmp .Ldjw_loop
.Ldjw_done:
    lea sep_buf(%rip), %rax
    mov %r13, %rdx
    lea sep_buf(%rip), %rcx
    sub %rcx, %rdx
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_parse_record: parse one line as a record.
# In: rdi = line pointer, rsi = line length.
# Out: rax = the record value (a list), or 0 when the line is not
# one JSON array that uses the whole line.
db_parse_record:
    mov %rdi, json_text(%rip)
    mov %rsi, json_len(%rip)
    movq $0, json_pos(%rip)
    call json_parse_value
    test %rax, %rax
    je .Ldpr_no
    mov %rax, db_tmp_value(%rip)
    call json_skip_ws
    mov json_pos(%rip), %rax
    cmp json_len(%rip), %rax
    jne .Ldpr_no
    mov db_tmp_value(%rip), %rax
    mov V_ITEMS(%rax), %rdx
    test %rdx, %rdx
    je .Ldpr_no
    # A JSON object parses as a list of "key value" words too, but
    # it is not a record: only an array (history 'stored') counts.
    lea hist_stored(%rip), %rdx
    cmp %rdx, V_HIST(%rax)
    jne .Ldpr_no
    mov db_tmp_value(%rip), %rax
    ret
.Ldpr_no:
    xor %rax, %rax
    ret

# db_record_key: the key of a record, its first field's text.
# In: rdi = record value, rsi = buffer, rdx = buffer size.
# Out: rax = key length (0 when the record has no fields).
# A plain word is its own key. The text is capped at the buffer,
# the way every other use of an item's text is capped.
db_record_key:
    mov V_ITEMS(%rdi), %rax
    test %rax, %rax
    je .Ldrk_text                # a plain word: it is its own key
    cmpq $0, V_COUNT(%rdi)
    je .Ldrk_no
    mov (%rax), %rdi              # the first field
.Ldrk_text:
    call value_text
    ret
.Ldrk_no:
    xor %rax, %rax
    ret

# db_key_has_break: does a key hold a line break?
# In: rsi = key pointer, rdx = key length. Out: rax = 1/0.
db_key_has_break:
    xor %rcx, %rcx
.Ldkb_loop:
    cmp %rdx, %rcx
    jae .Ldkb_no
    movzbq (%rsi,%rcx,1), %rax
    cmp $10, %rax
    je .Ldkb_yes
    cmp $13, %rax
    je .Ldkb_yes
    inc %rcx
    jmp .Ldkb_loop
.Ldkb_no:
    xor %rax, %rax
    ret
.Ldkb_yes:
    mov $1, %rax
    ret

# db_buf_put: write one byte into a buffer.
# In: rdi = byte, rsi = write position, rdx = buffer end.
# Out: rax = the new position, or 0 when the buffer is full.
db_buf_put:
    cmp %rdx, %rsi
    jae .Ldbp_no
    movb %dil, (%rsi)
    lea 1(%rsi), %rax
    ret
.Ldbp_no:
    xor %rax, %rax
    ret

# db_buf_write: write bytes into a buffer.
# In: rdi = write position, rsi = source, rdx = length, rcx = end.
# Out: rax = the new position, or 0 when it does not fit.
db_buf_write:
    mov %rcx, %rax
    sub %rdi, %rax                # rax = room left
    cmp %rdx, %rax
    jb .Ldbw_no
    push %rdi
    push %rdx
    call memcpy
    pop %rdx
    pop %rdi
    lea (%rdi,%rdx,1), %rax
    ret
.Ldbw_no:
    xor %rax, %rax
    ret

# db_write_json: write one value as compact JSON into a buffer.
# In: rdi = value, rsi = write position, rdx = buffer end.
# Out: rax = the new position, or 0 when it does not fit.
# A list is [a, b, c]; a word is a quoted string, a number
# (history "number") is bare. The separators match Python's
# json.dumps, so the bytes match the reference interpreter.
db_write_json:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = value
    mov %rsi, %r13                # r13 = write position
    mov %rdx, %r14                # r14 = buffer end
    mov V_ITEMS(%r12), %rax
    test %rax, %rax
    je .Ldwj_word
    # A list: '[' then the items separated by ", " then ']'.
    mov $'[', %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    call db_buf_put
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    mov V_COUNT(%r12), %r15
    xor %rbx, %rbx                # rbx = item index
.Ldwj_loop:
    cmp %r15, %rbx
    jae .Ldwj_close
    test %rbx, %rbx
    je .Ldwj_item
    # ", " before every item but the first.
    mov $',', %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    call db_buf_put
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    mov $' ', %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    call db_buf_put
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
.Ldwj_item:
    mov V_ITEMS(%r12), %rax
    mov (%rax,%rbx,8), %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call db_write_json
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    inc %rbx
    jmp .Ldwj_loop
.Ldwj_close:
    mov $']', %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    call db_buf_put
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    jmp .Ldwj_ok
.Ldwj_word:
    # A number (history "number") is bare; anything else is quoted.
    mov V_HIST(%r12), %rax
    lea hist_number(%rip), %rcx
    cmp %rcx, %rax
    je .Ldwj_number
    # A quoted string: '"' then the escaped text then '"'.
    mov $'"', %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    call db_buf_put
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text               # rax = length, scratch1 = text
    mov %rax, %r15                # r15 = text length
    xor %rbx, %rbx                # rbx = character index
.Ldwj_char:
    cmp %r15, %rbx
    jae .Ldwj_quote
    lea scratch1(%rip), %rax
    movzbq (%rax,%rbx,1), %rcx
    cmp $'"', %rcx
    je .Ldwj_esc_quote
    cmp $'\\', %rcx
    je .Ldwj_esc_back
    cmp $10, %rcx
    je .Ldwj_esc_n
    cmp $13, %rcx
    je .Ldwj_esc_r
    cmp $9, %rcx
    je .Ldwj_esc_t
    cmp $8, %rcx
    je .Ldwj_esc_b
    cmp $12, %rcx
    je .Ldwj_esc_f
    cmp $32, %rcx
    jb .Ldwj_esc_u
    # An ordinary character: write it.
    mov %rcx, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    call db_buf_put
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    inc %rbx
    jmp .Ldwj_char
.Ldwj_esc_quote:
    lea str_esc_quote(%rip), %rsi
    mov $2, %rdx
    jmp .Ldwj_esc_write
.Ldwj_esc_back:
    lea str_esc_back(%rip), %rsi
    mov $2, %rdx
    jmp .Ldwj_esc_write
.Ldwj_esc_n:
    lea str_esc_n(%rip), %rsi
    mov $2, %rdx
    jmp .Ldwj_esc_write
.Ldwj_esc_r:
    lea str_esc_r(%rip), %rsi
    mov $2, %rdx
    jmp .Ldwj_esc_write
.Ldwj_esc_t:
    lea str_esc_t(%rip), %rsi
    mov $2, %rdx
    jmp .Ldwj_esc_write
.Ldwj_esc_b:
    lea str_esc_b(%rip), %rsi
    mov $2, %rdx
    jmp .Ldwj_esc_write
.Ldwj_esc_f:
    lea str_esc_f(%rip), %rsi
    mov $2, %rdx
    jmp .Ldwj_esc_write
.Ldwj_esc_u:
    # A control character: write \u00XX (the two hex digits follow).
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
    mov %r14, %rcx
    call db_buf_write
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    mov %r13, %rdi
    lea json_hex1(%rip), %rsi
    mov $2, %rdx
    mov %r14, %rcx
    call db_buf_write
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    inc %rbx
    jmp .Ldwj_char
.Ldwj_esc_write:
    # rsi = escape text, rdx = its length. Write it, then the next char.
    mov %r13, %rdi
    mov %r14, %rcx
    call db_buf_write
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    inc %rbx
    jmp .Ldwj_char
.Ldwj_quote:
    mov $'"', %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    call db_buf_put
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    jmp .Ldwj_ok
.Ldwj_number:
    # A number: write its digits bare, no quotes.
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call value_text
    mov %r13, %rdi
    lea scratch1(%rip), %rsi
    mov %rax, %rdx
    mov %r14, %rcx
    call db_buf_write
    test %rax, %rax
    je .Ldwj_no
    mov %rax, %r13
    jmp .Ldwj_ok
.Ldwj_ok:
    mov %r13, %rax
    jmp .Ldwj_done
.Ldwj_no:
    xor %rax, %rax
.Ldwj_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_line_ensure: grow the line buffer to at least rdi bytes.
# In: rdi = bytes needed, rsi = bytes already in the buffer to keep.
# Out: rax = the line buffer pointer. It preserves rbx and r12-r15.
db_line_ensure:
    push %rbx
    push %r12
    push %r13
    mov db_line_cap(%rip), %rax
    cmp %rdi, %rax
    jae .Ldle_done
    mov %rax, %r12                # r12 = old capacity
    shl $1, %rax                  # double, ...
    cmp %rdi, %rax
    cmovb %rdi, %rax              # ... at least what is needed
    mov %rax, %r13                # r13 = new capacity
    mov %rsi, %rbx                # rbx = bytes to keep
    mov %rax, %rdi
    call alloc
    mov %rax, %rdi
    mov db_line_ptr(%rip), %rsi
    mov %rbx, %rdx
    push %rax                     # the new buffer, across the copy
    call memcpy
    pop %rax
    mov %rax, db_line_ptr(%rip)
    mov %r13, db_line_cap(%rip)
.Ldle_done:
    mov db_line_ptr(%rip), %rax
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_key_cmp: compare two keys, byte by byte.
# In: rdi = first key, rsi = its length, rdx = second key, rcx = its length.
# Out: rax = -1 when the first is smaller, 0 when they are equal,
# 1 when the first is greater. A key that is a prefix of the other is
# smaller, the way Python compares byte strings. It preserves rbx
# and r12-r15.
db_key_cmp:
    push %rbx
    push %r12
    push %r13
    mov %rsi, %r12                # r12 = first length
    mov %rcx, %r13                # r13 = second length
    cmp %rcx, %rsi
    cmovb %rcx, %rsi              # rsi = the shorter length
    xor %rbx, %rbx                # rbx = position
.Ldkc_loop:
    cmp %rsi, %rbx
    jae .Ldkc_len
    movzbq (%rdi,%rbx,1), %rax
    movzbq (%rdx,%rbx,1), %rcx
    cmp %rcx, %rax
    jb .Ldkc_less
    ja .Ldkc_greater
    inc %rbx
    jmp .Ldkc_loop
.Ldkc_len:
    cmp %r13, %r12
    jb .Ldkc_less
    ja .Ldkc_greater
    xor %rax, %rax
    jmp .Ldkc_ret
.Ldkc_less:
    mov $-1, %rax
    jmp .Ldkc_ret
.Ldkc_greater:
    mov $1, %rax
.Ldkc_ret:
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_parse_index_line: parse one index line ("<offset> <key>").
# In: rdi = line pointer, rsi = line length (the newline already
# stripped; a trailing carriage return is dropped here, the way
# Python drops it). Out: rax = 1 when the line is an entry (rdx =
# offset, rcx = key pointer, r8 = key length), 0 when it is not: not
# UTF-8, no space, no digits, more than 19 digits, a negative offset,
# or an empty key. It preserves rbx and r12-r15.
db_parse_index_line:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12                # r12 = line pointer
    mov %rsi, %r13                # r13 = line length
    call valid_utf8
    test %rax, %rax
    je .Ldpil_no
    test %r13, %r13
    je .Ldpil_no
    cmpb $13, -1(%r12,%r13,1)     # a trailing carriage return
    jne .Ldpil_find_space
    dec %r13
    test %r13, %r13
    je .Ldpil_no
.Ldpil_find_space:
    xor %rbx, %rbx                # rbx = position
.Ldpil_space:
    cmp %r13, %rbx
    jae .Ldpil_no                 # no space in the line
    cmpb $' ', (%r12,%rbx,1)
    je .Ldpil_found_space
    inc %rbx
    jmp .Ldpil_space
.Ldpil_found_space:
    test %rbx, %rbx
    je .Ldpil_no                 # the line starts with a space
    cmp $19, %rbx
    ja .Ldpil_no                 # more than 19 digits: past 64 bits
    mov %r12, %rdi
    mov %rbx, %rsi
    push %rbx
    call atoi_word                # rax = offset, rdx = 1 when a number
    pop %rbx
    test %rdx, %rdx
    je .Ldpil_no
    cmp $0, %rax
    jl .Ldpil_no                 # a negative offset is not an entry
    mov %rax, %rdx                # rdx = offset
    lea 1(%r12,%rbx,1), %rcx     # rcx = key pointer
    mov %r13, %r8
    sub %rbx, %r8
    dec %r8                       # r8 = key length
    test %r8, %r8
    je .Ldpil_no                 # an empty key is not an entry
    mov $1, %rax
    jmp .Ldpil_ret
.Ldpil_no:
    xor %rax, %rax
.Ldpil_ret:
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_reader_init: start reading lines from a file, one at a time.
# In: rdi = the file handle. The reader fills its chunk buffer from
# the file as lines are asked for; it never reads past a line it has
# not handed out yet, except into its own chunk buffer, which is its
# own. It preserves rbx and r12-r15.
db_reader_init:
    push %rbx
    mov %rdi, db_rd_fd(%rip)
    movq $0, db_rd_pos(%rip)
    movq $0, db_rd_len(%rip)
    movq $0, db_rd_eof(%rip)
    movq $0, db_line_len(%rip)
    pop %rbx
    ret

# db_next_line: the next line from the reader's file.
# Out: rax = the line pointer (the line buffer), rdx = the line
# length without its newline, or rax = 0 and rdx = 0 at the end of
# the file. A line longer than the chunk buffer is grown into the
# line buffer; a file that does not end with a newline still gives
# its last line. It preserves rbx and r12-r15.
db_next_line:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    movq $0, db_line_len(%rip)
.Ldnl_loop:
    mov db_rd_pos(%rip), %rax
    cmp db_rd_len(%rip), %rax
    jb .Ldnl_have
    cmpq $1, db_rd_eof(%rip)
    je .Ldnl_eof
    mov db_rd_fd(%rip), %rdi
    mov db_chunk_ptr(%rip), %rsi
    mov $65536, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Ldnl_eof_set
    mov %rax, db_rd_len(%rip)
    movq $0, db_rd_pos(%rip)
.Ldnl_have:
    mov db_chunk_ptr(%rip), %r12  # r12 = chunk base
    mov db_rd_pos(%rip), %r13     # r13 = position in the chunk
    mov db_rd_len(%rip), %r14     # r14 = bytes in the chunk
    mov %r13, %rbx
.Ldnl_scan:
    cmp %r14, %rbx
    jae .Ldnl_no_nl
    cmpb $10, (%r12,%rbx,1)
    je .Ldnl_found_nl
    inc %rbx
    jmp .Ldnl_scan
.Ldnl_no_nl:
    # No newline in the rest of the chunk: take it all into the line.
    mov %r14, %rax
    sub %r13, %rax                # rax = bytes to take
    mov db_line_len(%rip), %rdi
    add %rax, %rdi
    mov db_line_len(%rip), %rsi
    push %rax
    call db_line_ensure
    pop %rdx                      # rdx = bytes to take
    mov db_line_ptr(%rip), %rdi
    add db_line_len(%rip), %rdi
    lea (%r12,%r13,1), %rsi
    call memcpy
    add %rdx, db_line_len(%rip)
    mov %r14, db_rd_pos(%rip)     # the chunk is spent
    jmp .Ldnl_loop
.Ldnl_found_nl:
    # The newline is at rbx: take the chunk up to it, then the line
    # is done.
    mov %rbx, %rax
    sub %r13, %rax                # rax = bytes to take
    mov db_line_len(%rip), %rdi
    add %rax, %rdi
    mov db_line_len(%rip), %rsi
    push %rax
    call db_line_ensure
    pop %rdx                      # rdx = bytes to take
    mov db_line_ptr(%rip), %rdi
    add db_line_len(%rip), %rdi
    lea (%r12,%r13,1), %rsi
    call memcpy
    add %rdx, db_line_len(%rip)
    lea 1(%rbx), %rax
    mov %rax, db_rd_pos(%rip)     # past the newline
    jmp .Ldnl_done
.Ldnl_eof_set:
    movq $1, db_rd_eof(%rip)
.Ldnl_eof:
    # The file is spent: a line with bytes in it is the last line.
    mov db_line_len(%rip), %rax
    test %rax, %rax
    je .Ldnl_none
    jmp .Ldnl_done
.Ldnl_none:
    xor %rax, %rax
    xor %rdx, %rdx
    jmp .Ldnl_ret
.Ldnl_done:
    mov db_line_ptr(%rip), %rax
    mov db_line_len(%rip), %rdx
.Ldnl_ret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_read_line_at: read the line starting at an offset in a file.
# In: rdi = the file handle, rsi = the offset. Out: rax = the line
# pointer (the line buffer), rdx = the line length without its
# newline, r8 = the bytes taken (the line plus its newline when
# there was one), or rax = 0 when there is no line there (the offset
# is at or past the end). A line of any length is read, the buffer
# growing as it needs. It preserves rbx and r12-r15.
db_read_line_at:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r12                # r12 = file handle
    mov %rsi, %r13                # r13 = offset
    mov %r12, %rdi
    mov %r13, %rsi
    xor %rdx, %rdx                # SEEK_SET
    mov $SYS_LSEEK, %rax
    syscall
    movq $0, db_line_len(%rip)
    xor %rbp, %rbp                # rbp = bytes taken
.Ldrla_chunk:
    mov %r12, %rdi
    mov db_chunk_ptr(%rip), %rsi
    mov $65536, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Ldrla_done               # end of file or a read error
    mov %rax, %r14                # r14 = bytes read
    xor %rbx, %rbx                # rbx = position in the chunk
.Ldrla_scan:
    cmp %r14, %rbx
    jae .Ldrla_take_all
    mov db_chunk_ptr(%rip), %rax
    cmpb $10, (%rax,%rbx,1)
    je .Ldrla_found_nl
    inc %rbx
    jmp .Ldrla_scan
.Ldrla_take_all:
    # No newline in this chunk: take it all into the line.
    mov %r14, %rax
    mov db_line_len(%rip), %rdi
    add %rax, %rdi
    mov db_line_len(%rip), %rsi
    push %rax
    push %r14
    call db_line_ensure
    pop %r14
    pop %rdx                      # rdx = bytes to take
    mov db_line_ptr(%rip), %rdi
    add db_line_len(%rip), %rdi
    mov db_chunk_ptr(%rip), %rsi
    call memcpy
    add %rdx, db_line_len(%rip)
    add %rdx, %rbp
    jmp .Ldrla_chunk
.Ldrla_found_nl:
    # The newline is at rbx: take the chunk up to it, and the line
    # is done.
    mov %rbx, %rax
    mov db_line_len(%rip), %rdi
    add %rax, %rdi
    mov db_line_len(%rip), %rsi
    push %rax
    call db_line_ensure
    pop %rdx                      # rdx = bytes to take
    mov db_line_ptr(%rip), %rdi
    add db_line_len(%rip), %rdi
    mov db_chunk_ptr(%rip), %rsi
    call memcpy
    add %rdx, db_line_len(%rip)
    add %rdx, %rbp
    inc %rbp                      # past the newline
    jmp .Ldrla_done
.Ldrla_done:
    test %rbp, %rbp
    je .Ldrla_none                # nothing read: no line there
    mov db_line_ptr(%rip), %rax
    mov db_line_len(%rip), %rdx
    mov %rbp, %r8
    jmp .Ldrla_ret
.Ldrla_none:
    xor %rax, %rax
    xor %rdx, %rdx
    xor %r8, %r8
.Ldrla_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_index_line_at: the index line starting at or after a byte.
# In: rdi = the index file handle, rsi = the index size, rdx = the
# byte to start at. Out: rax = 1 when a line was found (rdx = its
# start, rcx = the byte after it, r8 = its record offset, r9 = its
# key pointer, r10 = its key length), 0 when there is no line there
# (the byte is past the last line), -1 when the line is malformed.
# It preserves rbx and r12-r15.
db_index_line_at:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r12                # r12 = file handle
    mov %rsi, %r13                # r13 = index size
    mov %rdx, %r14                # r14 = the byte to start at
    cmp %r13, %r14
    jae .Ldila_none               # past the end: no line
    test %r14, %r14
    je .Ldila_start0
    # The byte before the start: a newline means the start is a line.
    mov %r12, %rdi
    mov %r14, %rsi
    dec %rsi
    xor %rdx, %rdx                # SEEK_SET
    mov $SYS_LSEEK, %rax
    syscall
    mov %r12, %rdi
    lea scratch1(%rip), %rsi
    mov $1, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $1, %rax
    jne .Ldila_none               # cannot read: no line
    cmpb $10, scratch1(%rip)
    je .Ldila_mid_is_start
    # Scan forward from the start for the next newline.
    mov %r14, %r15                # r15 = scan position
.Ldila_scan:
    cmp %r13, %r15
    jae .Ldila_none               # no newline to the end: no line
    mov %r12, %rdi
    mov %r15, %rsi
    xor %rdx, %rdx                # SEEK_SET
    mov $SYS_LSEEK, %rax
    syscall
    mov %r12, %rdi
    mov db_chunk_ptr(%rip), %rsi
    mov $65536, %rdx
    mov %r13, %rcx
    sub %r15, %rcx                # bytes left in the file
    cmp %rdx, %rcx
    cmovb %rcx, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Ldila_none
    mov %rax, %rbp                # rbp = bytes read
    xor %rbx, %rbx                # rbx = position in the chunk
.Ldila_scan_chunk:
    cmp %rbp, %rbx
    jae .Ldila_scan_next
    mov db_chunk_ptr(%rip), %rax
    cmpb $10, (%rax,%rbx,1)
    je .Ldila_found_nl
    inc %rbx
    jmp .Ldila_scan_chunk
.Ldila_scan_next:
    add %rbp, %r15
    jmp .Ldila_scan
.Ldila_found_nl:
    add %rbx, %r15
    inc %r15                      # the line starts after the newline
    cmp %r13, %r15
    jae .Ldila_none               # the newline was the last byte
    jmp .Ldila_read_line
.Ldila_mid_is_start:
    mov %r14, %r15                # the line starts at the byte
    jmp .Ldila_read_line
.Ldila_start0:
    xor %r15, %r15                # the line starts at 0
.Ldila_read_line:
    mov %r12, %rdi
    mov %r15, %rsi
    call db_read_line_at          # rax = line, rdx = length, r8 = taken
    test %rax, %rax
    je .Ldila_none
    mov %rax, %rdi
    mov %rdx, %rsi
    push %r8                      # the bytes taken, across the parse
    push %r15                     # the line start, across the parse
    call db_parse_index_line      # rax = 1/0, rdx = offset, rcx = key, r8 = key len
    pop %r15                      # the line start
    pop %rbp                      # the bytes taken
    test %rax, %rax
    je .Ldila_bad
    mov %r8, %r10                 # r10 = key length
    mov %rcx, %r9                 # r9 = key pointer
    mov %rdx, %r8                 # r8 = offset
    mov %r15, %rdx                # rdx = start
    add %r15, %rbp
    mov %rbp, %rcx                # rcx = the byte after the line
    mov $1, %rax
    jmp .Ldila_ret
.Ldila_bad:
    mov $-1, %rax
    jmp .Ldila_ret
.Ldila_none:
    xor %rax, %rax
.Ldila_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_index_search: find a key's offset in a store's index.
# In: rdi = name, rsi = name length, rdx = key pointer, rcx = key
# length. Out: rax = the record offset when found, -1 on a miss,
# -2 on failure (neither AND the message, already printed). The
# binary search runs first, over the sorted index; on a miss, a
# linear scan of the whole index follows, checking every line: a key
# the search missed is there when the index is not sorted, and a bad
# line anywhere fails. It preserves rbx and r12-r15.
db_index_search:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    mov %rdx, %r14                # r14 = key pointer
    mov %rcx, %r15                # r15 = key length
    # The store must exist.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_path
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldis_no_store
    mov %rax, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # The index must exist.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_index_path
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldis_no_index
    mov %rax, %rbp                # rbp = index file
    # The index size.
    mov %rbp, %rdi
    xor %rsi, %rsi
    mov $2, %rdx                  # SEEK_END
    mov $SYS_LSEEK, %rax
    syscall
    cmp $0, %rax
    jl .Ldis_bad_close
    mov %rax, %rbx                # rbx = index size
    test %rbx, %rbx
    je .Ldis_miss_close           # an empty index: a miss
    # Binary search: lo, hi, found, and the probe byte live on the stack.
    sub $32, %rsp
    movq $0, 0(%rsp)              # lo
    mov %rbx, 8(%rsp)             # hi = size
    movq $-1, 16(%rsp)            # found = -1
.Ldis_bs:
    mov 0(%rsp), %rax
    cmp 8(%rsp), %rax
    jae .Ldis_bs_done
    mov 0(%rsp), %rax
    add 8(%rsp), %rax
    shr $1, %rax                  # mid = (lo + hi) / 2
    mov %rax, 24(%rsp)            # the probe byte, across the call
    mov %rbp, %rdi
    mov %rbx, %rsi
    mov %rax, %rdx
    call db_index_line_at         # rax = 0/1/-1; rdx=start, rcx=end, r8=off, r9=key, r10=len
    cmp $-1, %rax
    je .Ldis_bad_stack
    test %rax, %rax
    je .Ldis_bs_no_line
    cmp 8(%rsp), %rdx             # the line starts at or after hi?
    jae .Ldis_bs_no_line
    push %rdx                     # start
    push %rcx                     # end
    push %r8                      # offset
    mov %r9, %rdi                 # the line's key
    mov %r10, %rsi                # the line's key length
    mov %r14, %rdx                # the sought key
    mov %r15, %rcx                # the sought key length
    call db_key_cmp               # rax = -1/0/1
    test %rax, %rax
    je .Ldis_bs_equal
    jl .Ldis_bs_less
    # The line's key is greater: hi = start.
    pop %r8                       # drop the offset
    pop %rcx                      # drop the end
    pop %rdx                      # start
    mov %rdx, 8(%rsp)
    jmp .Ldis_bs
.Ldis_bs_less:
    # The line's key is smaller: lo = end.
    pop %r8                       # drop the offset
    pop %rcx                      # end
    pop %rdx                      # drop the start
    mov %rcx, 0(%rsp)
    jmp .Ldis_bs
.Ldis_bs_equal:
    # Equal: found = offset, hi = start (keep going left for an
    # earlier record with the same key).
    pop %r8                       # offset
    pop %rcx                      # drop the end
    pop %rdx                      # start
    mov %r8, 16(%rsp)
    mov %rdx, 8(%rsp)
    jmp .Ldis_bs
.Ldis_bs_no_line:
    # No line at the probe byte, or the line starts at or after hi:
    # hi = the probe byte.
    mov 24(%rsp), %rax
    mov %rax, 8(%rsp)
    jmp .Ldis_bs
.Ldis_bs_done:
    cmpq $-1, 16(%rsp)
    jne .Ldis_found_stack
    # Linear fallback: scan the whole index from the start.
    mov %rbp, %rdi
    xor %rsi, %rsi
    xor %rdx, %rdx                # SEEK_SET
    mov $SYS_LSEEK, %rax
    syscall
    mov %rbp, %rdi
    call db_reader_init
.Ldis_lin:
    call db_next_line              # rax = line, rdx = length
    test %rax, %rax
    je .Ldis_miss_stack           # the end of the index: a miss
    mov %rax, %rdi
    mov %rdx, %rsi
    call db_parse_index_line      # rax = 1/0, rdx = offset, rcx = key, r8 = key len
    test %rax, %rax
    je .Ldis_bad_stack
    push %rdx                     # the offset, across the compare
    mov %rcx, %rdi                # the line's key
    mov %r8, %rsi                 # the line's key length
    mov %r14, %rdx                # the sought key
    mov %r15, %rcx                # the sought key length
    call db_key_cmp
    test %rax, %rax
    jne .Ldis_lin_next
    pop %rax                      # the offset: the answer
    jmp .Ldis_ret_close
.Ldis_lin_next:
    pop %rdx                      # drop the offset
    jmp .Ldis_lin
.Ldis_found_stack:
    mov 16(%rsp), %rax            # found
    jmp .Ldis_ret_close
.Ldis_miss_stack:
    mov $-1, %rax
    jmp .Ldis_ret_close
.Ldis_ret_close:
    push %rax                     # the answer, across the close
    mov %rbp, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    pop %rax
    add $32, %rsp
    jmp .Ldis_ret
.Ldis_bad_stack:
    mov %rbp, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    add $32, %rsp
    call set_last_answer_neither
    lea msg_db_bad_index(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $-2, %rax
    jmp .Ldis_ret
.Ldis_miss_close:
    mov %rbp, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov $-1, %rax
    jmp .Ldis_ret
.Ldis_bad_close:
    mov %rbp, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    call set_last_answer_neither
    lea msg_db_bad_index(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $-2, %rax
    jmp .Ldis_ret
.Ldis_no_store:
    call set_last_answer_neither
    lea msg_db_no_store(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $-2, %rax
    jmp .Ldis_ret
.Ldis_no_index:
    call set_last_answer_neither
    lea msg_db_no_index(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $-2, %rax
.Ldis_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_pair_cmp: compare two record pairs by (key, record place).
# In: rdi = first pair, rsi = second pair. A pair is 32 bytes: key
# pointer, key length, record offset, record place. Out: rax = -1/0/1.
# It preserves rbx and r12-r15.
db_pair_cmp:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov (%rdi), %r12                # r12 = first key pointer
    mov 8(%rdi), %rbx               # rbx = first key length
    mov 24(%rdi), %r13              # r13 = first record place
    mov (%rsi), %rdx                # rdx = second key pointer
    mov 8(%rsi), %rcx               # rcx = second key length
    mov 24(%rsi), %r14              # r14 = second record place
    mov %r12, %rdi
    mov %rbx, %rsi
    call db_key_cmp                 # rax = -1/0/1
    test %rax, %rax
    jne .Ldpc_ret
    cmp %r14, %r13                  # the key ties: the earlier record first
    jb .Ldpc_less
    ja .Ldpc_greater
    xor %rax, %rax
    jmp .Ldpc_ret
.Ldpc_less:
    mov $-1, %rax
    jmp .Ldpc_ret
.Ldpc_greater:
    mov $1, %rax
.Ldpc_ret:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_pair_copy: copy one pair (32 bytes).
# In: rdi = destination, rsi = source. It clobbers only rax.
db_pair_copy:
    mov (%rsi), %rax
    mov %rax, (%rdi)
    mov 8(%rsi), %rax
    mov %rax, 8(%rdi)
    mov 16(%rsi), %rax
    mov %rax, 16(%rdi)
    mov 24(%rsi), %rax
    mov %rax, 24(%rdi)
    ret

# db_sort_pairs: sort record pairs by (key, record place).
# In: rdi = the pairs (32 bytes each), rsi = the count, rdx = a
# scratch buffer the same size. Out: the pairs sorted, the scratch
# buffer spent. A bottom-up mergesort: it merges runs of doubling
# width, swapping source and destination each pass, so it is stable
# (a tie keeps the earlier record first) and never recurses. It
# preserves rbx and r12-r15.
db_sort_pairs:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $48, %rsp
    mov %rdi, %r12                # r12 = source pairs
    mov %rsi, %r13                # r13 = count
    mov %rdx, %r14                # r14 = destination scratch
    mov %rdi, 32(%rsp)            # the pairs, as the caller gave them
    cmp $2, %r13
    jb .Ldsp_ret                  # zero or one pair: already sorted
    movq $1, %rbp                 # rbp = run width
.Ldsp_width:
    cmp %r13, %rbp
    jae .Ldsp_ret
    xor %rbx, %rbx                # rbx = run start
.Ldsp_runs:
    cmp %r13, %rbx
    jae .Ldsp_next_width
    # The left run is [rbx, mid), the right run [mid, end).
    mov %rbx, %rax
    add %rbp, %rax
    cmp %r13, %rax
    cmova %r13, %rax
    mov %rax, %r15                # r15 = mid
    mov %rbx, %rax
    mov %rbp, %rcx
    shl $1, %rcx
    add %rcx, %rax
    cmp %r13, %rax
    cmova %r13, %rax
    mov %rax, 24(%rsp)            # end
    mov %rbx, 0(%rsp)             # i = run start
    mov %r15, 8(%rsp)             # j = mid
    mov %rbx, 16(%rsp)            # k = run start
.Ldsp_merge:
    mov 0(%rsp), %rax             # i
    cmp %r15, %rax
    jae .Ldsp_left_done
    mov 8(%rsp), %rax             # j
    cmp 24(%rsp), %rax
    jae .Ldsp_right_done
    mov %r12, %rax
    mov 0(%rsp), %rcx
    shl $5, %rcx                  # i * 32
    lea (%rax,%rcx,1), %rdi      # pair i
    mov %r12, %rax
    mov 8(%rsp), %rcx
    shl $5, %rcx                  # j * 32
    lea (%rax,%rcx,1), %rsi      # pair j
    call db_pair_cmp              # rax = -1/0/1
    cmp $0, %rax
    jg .Ldsp_take_right
    # Take the left pair (a tie goes left, so the sort is stable).
    mov %r12, %rsi
    mov 0(%rsp), %rax
    shl $5, %rax
    add %rax, %rsi                # pair i
    mov %r14, %rdi
    mov 16(%rsp), %rax
    shl $5, %rax
    add %rax, %rdi                # pair k
    call db_pair_copy
    incq 0(%rsp)                  # i++
    incq 16(%rsp)                 # k++
    jmp .Ldsp_merge
.Ldsp_take_right:
    mov %r12, %rsi
    mov 8(%rsp), %rax
    shl $5, %rax
    add %rax, %rsi                # pair j
    mov %r14, %rdi
    mov 16(%rsp), %rax
    shl $5, %rax
    add %rax, %rdi                # pair k
    call db_pair_copy
    incq 8(%rsp)                  # j++
    incq 16(%rsp)                 # k++
    jmp .Ldsp_merge
.Ldsp_left_done:
    # The left run is spent: copy the rest of the right run.
    mov 8(%rsp), %rax             # j
    cmp 24(%rsp), %rax
    jae .Ldsp_run_done
    mov %r12, %rsi
    mov %rax, %rcx
    shl $5, %rcx
    add %rcx, %rsi                # pair j
    mov %r14, %rdi
    mov 16(%rsp), %rax
    shl $5, %rax
    add %rax, %rdi                # pair k
    call db_pair_copy
    incq 8(%rsp)                  # j++
    incq 16(%rsp)                 # k++
    jmp .Ldsp_left_done
.Ldsp_right_done:
    # The right run is spent: copy the rest of the left run.
    mov 0(%rsp), %rax             # i
    cmp %r15, %rax
    jae .Ldsp_run_done
    mov %r12, %rsi
    mov %rax, %rcx
    shl $5, %rcx
    add %rcx, %rsi                # pair i
    mov %r14, %rdi
    mov 16(%rsp), %rax
    shl $5, %rax
    add %rax, %rdi                # pair k
    call db_pair_copy
    incq 0(%rsp)                  # i++
    incq 16(%rsp)                 # k++
    jmp .Ldsp_right_done
.Ldsp_run_done:
    # The next pair of runs starts two widths on.
    mov %rbp, %rax
    shl $1, %rax
    add %rax, %rbx
    jmp .Ldsp_runs
.Ldsp_next_width:
    # Swap source and destination, double the width.
    mov %r12, %rax
    mov %r14, %r12
    mov %rax, %r14
    shl $1, %rbp
    jmp .Ldsp_width
.Ldsp_ret:
    # The sorted pairs may be in the scratch buffer: copy them back.
    cmp 32(%rsp), %r12
    je .Ldsp_done
    mov 32(%rsp), %rdi            # the pairs, as the caller gave them
    mov %r12, %rsi                # the sorted pairs
    mov %r13, %rdx
    shl $5, %rdx                  # count * 32
    call memcpy
.Ldsp_done:
    add $48, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_build_tmp_path: db_tmp_path = prog_dir + "/" + name + ".tmp".
# In: rdi = name pointer, rsi = name length.
db_build_tmp_path:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    lea db_tmp_path(%rip), %rdi
    lea prog_dir(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    call memcpy
    lea db_tmp_path(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $'/', (%rax,%rcx,1)
    inc %rcx
    lea (%rax,%rcx,1), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    push %rcx
    call memcpy
    pop %rcx
    add %r13, %rcx
    lea db_tmp_path(%rip), %rax
    lea (%rax,%rcx,1), %rdi
    lea str_tmp_ext(%rip), %rsi
    mov $4, %rdx
    push %rcx
    call memcpy
    pop %rcx
    add $4, %rcx
    lea db_tmp_path(%rip), %rax
    add %rcx, %rax
    movb $0, (%rax)
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_build_tmp_index_path: db_tmp_path = prog_dir + "/" + name + ".idx.tmp".
# In: rdi = name pointer, rsi = name length.
db_build_tmp_index_path:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    lea db_tmp_path(%rip), %rdi
    lea prog_dir(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    call memcpy
    lea db_tmp_path(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $'/', (%rax,%rcx,1)
    inc %rcx
    lea (%rax,%rcx,1), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    push %rcx
    call memcpy
    pop %rcx
    add %r13, %rcx
    lea db_tmp_path(%rip), %rax
    lea (%rax,%rcx,1), %rdi
    lea str_idx_ext(%rip), %rsi
    mov $4, %rdx
    push %rcx
    call memcpy
    pop %rcx
    add $4, %rcx
    lea db_tmp_path(%rip), %rax
    lea (%rax,%rcx,1), %rdi
    lea str_tmp_ext(%rip), %rsi
    mov $4, %rdx
    push %rcx
    call memcpy
    pop %rcx
    add $4, %rcx
    lea db_tmp_path(%rip), %rax
    add %rcx, %rax
    movb $0, (%rax)
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_open_file: open a table store into the working list.
# In: rdi = name pointer, rsi = name length.
# Out: rax = 0 on success, 1 on failure (neither AND the message,
# the working list unchanged), 2 when the store is too big for
# memory mode (no message here: the caller prints it, or switches
# to the streaming path). A missing file
# is an empty list, the way Open reads a missing file. The file is
# streamed one line at a time, never buffered whole, and the records
# are staged in the scratch list until every line has parsed, so a
# failure leaves the working list exactly as it was.
db_open_file:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    call db_build_path
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldof_empty                # no such file: empty list
    mov %rax, %r14                # r14 = file handle
    # A file bigger than the memory limit is too big for memory mode.
    mov %r14, %rdi
    xor %rsi, %rsi
    mov $2, %rdx                  # SEEK_END
    mov $SYS_LSEEK, %rax
    syscall
    cmp $0, %rax
    jl .Ldof_too_big_close
    cmp lim_memory(%rip), %rax
    ja .Ldof_too_big_close
    mov %r14, %rdi
    xor %rsi, %rsi
    xor %rdx, %rdx                # SEEK_SET
    mov $SYS_LSEEK, %rax
    syscall
    mov %r14, %rdi
    call db_reader_init
    xor %rbp, %rbp                # rbp = record count so far
.Ldof_line:
    call db_next_line              # rax = line, rdx = length
    test %rax, %rax
    je .Ldof_parsed               # the end of the file
    # Drop a carriage return at the end of the line.
    test %rdx, %rdx
    je .Ldof_bad_close            # an empty line is not a record
    cmpb $13, -1(%rax,%rdx,1)
    jne .Ldof_have_len
    dec %rdx
    test %rdx, %rdx
    je .Ldof_bad_close
.Ldof_have_len:
    # The line must be valid UTF-8, the way the Python interpreter
    # reads it: a bad byte fails the whole store.
    mov %rax, %rdi
    mov %rdx, %rsi
    push %rax                     # the line pointer, across the check
    push %rdx                     # the line length, across the check
    call valid_utf8
    pop %rdx
    pop %rax
    test %rax, %rax
    je .Ldof_bad_close
    # Parse the line as one JSON array (a record) with a key.
    mov %rax, %rdi                # line pointer
    mov %rdx, %rsi                # line length
    call db_parse_record          # rax = the record, or 0
    test %rax, %rax
    je .Ldof_bad_close
    # It must have a key: a non-empty first field.
    mov db_tmp_value(%rip), %rdi  # the record
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call db_record_key
    test %rax, %rax
    je .Ldof_bad_close
    # More records than the entry limit is too big, not a skip: the
    # store would come back short.
    cmp mem_entry_limit(%rip), %rbp
    jae .Ldof_too_big_close
    # Make room for one more record in the scratch list, then stage it.
    mov %rbp, %rdi
    inc %rdi
    push %rbp
    call list_ensure_room
    pop %rbp
    mov tmp_items(%rip), %rax
    mov db_tmp_value(%rip), %rcx
    mov %rcx, (%rax,%rbp,8)
    inc %rbp
    jmp .Ldof_line
.Ldof_parsed:
    # Every line parsed: the scratch list becomes the working list.
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov tmp_items(%rip), %rax
    mov cur_items(%rip), %rdx
    xor %rcx, %rcx
.Ldof_copy:
    cmp %rbp, %rcx
    jae .Ldof_copied
    mov (%rax,%rcx,8), %rsi
    mov %rsi, (%rdx,%rcx,8)
    inc %rcx
    jmp .Ldof_copy
.Ldof_copied:
    mov %rbp, cur_count(%rip)
    xor %rax, %rax                # success
    jmp .Ldof_ret
.Ldof_empty:
    movq $0, cur_count(%rip)
    xor %rax, %rax
    jmp .Ldof_ret
.Ldof_bad_close:
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    jmp .Ldof_bad
.Ldof_bad:
    call set_last_answer_neither
    lea msg_db_bad_store(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Ldof_ret
.Ldof_too_big_close:
    mov %r14, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    jmp .Ldof_too_big
.Ldof_too_big:
    # Too big for memory mode: return 2 without printing. The
    # caller decides: Open prints "The store is too big", Remove
    # switches to the streaming path and prints nothing.
    mov $2, %rax
    jmp .Ldof_ret
.Ldof_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_store_file: save the working list as a table store, records plus index.
# In: rdi = name pointer, rsi = name length.
# Out: rax = 0 on success, 1 on failure (neither AND the message,
# and nothing written). The records are written one at a time, never
# buffered whole; the index is written sorted by key (ties by the
# record's place), so Find can binary-search it.
db_store_file:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    # Every record is checked first, so a failure writes nothing.
    # The pairs (key, offset, place) are collected on the heap: a
    # pair is 32 bytes (key pointer, key length, offset, place).
    mov cur_count(%rip), %rbx     # rbx = record count
    mov %rbx, %rdi
    shl $5, %rdi                  # count * 32
    call alloc
    mov %rax, %r14                # r14 = pairs
    mov %rbx, %rdi
    shl $5, %rdi
    call alloc
    mov %rax, %r15                # r15 = scratch pairs
    xor %rbp, %rbp                # rbp = record index
.Ldsf_check:
    cmp %rbx, %rbp
    jae .Ldsf_checked
    mov cur_items(%rip), %rax
    mov (%rax,%rbp,8), %rdi      # the record
    lea scratch2(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %rbp
    call db_record_key
    pop %rbp
    test %rax, %rax
    je .Ldsf_no_key
    mov %rax, %rcx                # rcx = key length
    # A key cannot hold a line break: it would break the index line.
    lea scratch2(%rip), %rsi
    mov %rcx, %rdx
    push %rcx
    push %rbp
    call db_key_has_break
    pop %rbp
    pop %rcx
    test %rax, %rax
    jne .Ldsf_key_break
    # Heap-dup the key for the pair.
    lea scratch2(%rip), %rdi
    mov %rcx, %rsi
    push %rcx
    push %rbp
    call dup_str                  # rax = the key's copy
    pop %rbp
    pop %rcx
    mov %rbp, %rdx
    shl $5, %rdx
    mov %rax, (%r14,%rdx,1)       # pair.key = the copy
    mov %rcx, 8(%r14,%rdx,1)      # pair.key_len
    movq $0, 16(%r14,%rdx,1)      # pair.offset: filled in below
    mov %rbp, 24(%r14,%rdx,1)     # pair.place
    inc %rbp
    jmp .Ldsf_check
.Ldsf_checked:
    # Open both files before writing either, so a failure cannot
    # leave the records replaced and the index stale.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_path
    lea path_buf(%rip), %rdi
    mov $(O_WRONLY+O_CREAT+O_TRUNC), %rsi
    mov $0644, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldsf_ret_ok               # cannot open: nothing written (like Store)
    push %rax                     # the records file
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_index_path
    lea path_buf(%rip), %rdi
    mov $(O_WRONLY+O_CREAT+O_TRUNC), %rsi
    mov $0644, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldsf_close_data           # the index would not open: write nothing
    push %rax                     # the index file
    # The frame: 0(%rsp) = the running offset, 8(%rsp) = the index
    # file, 16(%rsp) = the records file.
    sub $8, %rsp
    movq $0, 0(%rsp)
    xor %rbp, %rbp                # rbp = record index
.Ldsf_write_record:
    cmp %rbx, %rbp
    jae .Ldsf_written
    mov cur_items(%rip), %rax
    mov (%rax,%rbp,8), %rdi      # the record
    mov db_line_ptr(%rip), %rsi  # write position
    mov db_line_cap(%rip), %rdx
    add %rsi, %rdx                # line end
    push %rbp
    call db_write_json
    pop %rbp
    test %rax, %rax
    jne .Ldsf_json_ok
    # The line did not fit: grow the buffer and try again.
    mov db_line_cap(%rip), %rdi
    shl $1, %rdi
    xor %rsi, %rsi
    push %rbp
    call db_line_ensure
    pop %rbp
    jmp .Ldsf_write_record
.Ldsf_json_ok:
    # rax = the end of the JSON; the record's line is [line_ptr, rax).
    mov db_line_ptr(%rip), %rsi
    mov %rax, %rdx
    sub %rsi, %rdx                # rdx = JSON length
    mov %rbp, %rax
    shl $5, %rax
    mov 0(%rsp), %rcx             # rcx = the running offset
    mov %rcx, 16(%r14,%rax,1)     # pair.offset
    add %rdx, 0(%rsp)             # offset += JSON length
    incq 0(%rsp)                  # offset += the newline
    # Write the JSON, then a newline, to the records file.
    mov 16(%rsp), %rdi            # records file
    mov db_line_ptr(%rip), %rsi
    call write_all
    mov 16(%rsp), %rdi            # records file
    lea str_newline(%rip), %rsi
    mov $1, %rdx
    call write_all
    inc %rbp
    jmp .Ldsf_write_record
.Ldsf_written:
    # Sort the pairs by (key, record place).
    mov %r14, %rdi
    mov %rbx, %rsi
    mov %r15, %rdx
    call db_sort_pairs
    # Write the index: one line per pair, "<offset> <key>\n".
    xor %rbp, %rbp                # rbp = pair index
.Ldsf_index:
    cmp %rbx, %rbp
    jae .Ldsf_index_done
    mov %rbp, %rax
    shl $5, %rax
    mov 16(%r14,%rax,1), %rdi    # the pair's offset
    lea num_buf(%rip), %rsi
    call int_to_str               # rax = offset text, rdx = length
    mov 8(%rsp), %rdi             # index file
    mov %rax, %rsi
    call write_all
    mov 8(%rsp), %rdi             # index file
    lea str_space(%rip), %rsi
    mov $1, %rdx
    call write_all
    mov %rbp, %rax
    shl $5, %rax
    mov (%r14,%rax,1), %rsi      # the pair's key
    mov 8(%r14,%rax,1), %rdx     # the pair's key length
    mov 8(%rsp), %rdi             # index file
    call write_all
    mov 8(%rsp), %rdi             # index file
    lea str_newline(%rip), %rsi
    mov $1, %rdx
    call write_all
    inc %rbp
    jmp .Ldsf_index
.Ldsf_index_done:
    # Close both files.
    mov 8(%rsp), %rdi             # index file
    mov $SYS_CLOSE, %rax
    syscall
    mov 16(%rsp), %rdi            # records file
    mov $SYS_CLOSE, %rax
    syscall
    add $8, %rsp                  # drop the offset slot
    pop %rax                      # drop the index file
    pop %rax                      # drop the records file
    jmp .Ldsf_ret_ok
.Ldsf_close_data:
    mov (%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    pop %rax                      # drop the records file
.Ldsf_ret_ok:
    xor %rax, %rax
    jmp .Ldsf_ret
.Ldsf_no_key:
    call set_last_answer_neither
    lea msg_db_no_key(%rip), %rsi
    call print_cstr
    call print_newline
    mov $1, %rax
    jmp .Ldsf_ret
.Ldsf_key_break:
    call set_last_answer_neither
    lea msg_db_key_break(%rip), %rsi
    call print_cstr
    call print_newline
    mov $1, %rax
    jmp .Ldsf_ret
.Ldsf_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_bulk_load_file: load records from a file straight into a table
# store, one record per line, each line one JSON array of fields.
# In: rdi = source pointer, rsi = source length, rdx = store name
# pointer, rcx = store name length.
# Out: rax = 0 on success (the working list is one item, the number
# of records loaded), 1 on failure (neither AND the message, the
# working list unchanged, the store files unchanged). The source is
# streamed line by line, never buffered whole, and only the index
# pairs are held, not the records. The store is written to temp
# files and renamed over the store and the index only when every
# line has parsed, so a failed load writes nothing.
db_bulk_load_file:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $104, %rsp
    mov %rdi, %r12                # r12 = source pointer
    mov %rsi, %r13                # r13 = source length
    mov %rdx, %r14                # r14 = store name pointer
    mov %rcx, %r15                # r15 = store name length
    # The frame: 0(%rsp) = pairs pointer, 8(%rsp) = pair count,
    # 16(%rsp) = pair capacity, 24(%rsp) = running offset,
    # 32(%rsp) = source file, 40(%rsp) = temp records file,
    # 48(%rsp) = temp index file, 56(%rsp) = record count,
    # 64(%rsp) = line length, 72(%rsp) = saved key copy,
    # 80(%rsp) = saved key length, 88(%rsp) = scratch pairs,
    # 96(%rsp) = heap mark for this line's parse.
    movq $0, 0(%rsp)
    movq $0, 8(%rsp)
    movq $0, 16(%rsp)
    movq $0, 24(%rsp)
    movq $-1, 32(%rsp)
    movq $-1, 40(%rsp)
    movq $-1, 48(%rsp)
    movq $0, 56(%rsp)
    # Open the source file.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_path
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lbl_no_src
    mov %rax, 32(%rsp)            # the source file
    # Open the temp records file.
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_path
    lea db_tmp_path(%rip), %rdi
    mov $(O_WRONLY+O_CREAT+O_TRUNC), %rsi
    mov $0644, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lbl_no_tmp
    mov %rax, 40(%rsp)            # the temp records file
    # Open the temp index file.
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_index_path
    lea db_tmp_path(%rip), %rdi
    mov $(O_WRONLY+O_CREAT+O_TRUNC), %rsi
    mov $0644, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Lbl_no_tmp
    mov %rax, 48(%rsp)            # the temp index file
    # The pairs start at room for 1024, and double as they fill.
    mov $1024, %rdi
    shl $5, %rdi                  # 1024 * 32
    call alloc
    mov %rax, 0(%rsp)             # the pairs
    movq $1024, 16(%rsp)          # the capacity
    # Stream the source, one line at a time.
    mov 32(%rsp), %rdi
    call db_reader_init
.Lbl_line:
    call db_next_line              # rax = line, rdx = length
    test %rax, %rax
    je .Lbl_loaded                 # the end of the source
    mov %rdx, 64(%rsp)            # the line length
    test %rdx, %rdx
    je .Lbl_bad_line               # an empty line is not a record
    # Drop a carriage return at the end of the line.
    mov db_line_ptr(%rip), %rax
    cmpb $13, -1(%rax,%rdx,1)
    jne .Lbl_have_len
    dec %rdx
    mov %rdx, 64(%rsp)
    test %rdx, %rdx
    je .Lbl_bad_line
.Lbl_have_len:
    # The line must be valid UTF-8, then one JSON array with a key.
    mov db_line_ptr(%rip), %rdi
    mov 64(%rsp), %rsi
    call valid_utf8
    test %rax, %rax
    je .Lbl_bad_line
    # Mark the heap: the parse builds values on it that are garbage
    # once the key is out, so the heap is wound back to the mark
    # after the key is read, the way Serve winds the heap back
    # between visitors. The line buffer was grown before the mark,
    # so it is kept; the key is duped after the rewind, so it is
    # kept too; the pairs grow after it as well.
    mov heap_ptr(%rip), %rax
    mov %rax, 96(%rsp)
    mov db_line_ptr(%rip), %rdi
    mov 64(%rsp), %rsi
    call db_parse_record          # rax = the record, or 0
    test %rax, %rax
    je .Lbl_bad_line
    # The record's key, in scratch2.
    mov db_tmp_value(%rip), %rdi
    lea scratch2(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call db_record_key            # rax = key length
    test %rax, %rax
    je .Lbl_bad_line
    mov %rax, %rbx                # rbx = key length
    lea scratch2(%rip), %rsi
    mov %rbx, %rdx
    call db_key_has_break
    test %rax, %rax
    jne .Lbl_bad_line
    # Wind the heap back to the mark: the parsed record is garbage.
    mov 96(%rsp), %rax
    mov %rax, heap_ptr(%rip)
    # Heap-dup the key for the pair.
    lea scratch2(%rip), %rdi
    mov %rbx, %rsi
    call dup_str                  # rax = the key's copy
    mov %rax, %rcx                # rcx = the key copy
    # Room for one more pair? Double the pairs when full.
    mov 8(%rsp), %rax             # the pair count
    cmp 16(%rsp), %rax
    jb .Lbl_room
    mov 16(%rsp), %rax            # the capacity
    shl $1, %rax                  # double it
    mov %rax, 16(%rsp)            # the new capacity
    shl $5, %rax                  # new capacity * 32 bytes
    mov %rax, %rdi
    mov %rcx, 72(%rsp)            # save the key copy
    mov %rbx, 80(%rsp)            # save the key length
    call alloc                    # rax = the new pairs
    mov %rax, %rdi                # the destination
    mov 0(%rsp), %rsi             # the old pairs
    mov 8(%rsp), %rdx             # the pair count
    shl $5, %rdx                  # count * 32 bytes
    call memcpy                   # rdi still holds the new pairs
    mov %rdi, 0(%rsp)             # the new pairs
    mov 72(%rsp), %rcx            # the key copy
    mov 80(%rsp), %rbx            # the key length
.Lbl_room:
    # Fill the pair: key, key length, offset, place.
    mov 8(%rsp), %rax             # the pair count
    shl $5, %rax
    mov 0(%rsp), %rdx             # the pairs
    lea (%rdx,%rax,1), %rdx       # the pair
    mov %rcx, (%rdx)              # pair.key
    mov %rbx, 8(%rdx)             # pair.key_len
    mov 24(%rsp), %rax            # the running offset
    mov %rax, 16(%rdx)            # pair.offset
    mov 56(%rsp), %rax            # the record count
    mov %rax, 24(%rdx)            # pair.place
    # Write the line, then a newline, to the temp records file.
    mov 40(%rsp), %rdi
    mov db_line_ptr(%rip), %rsi
    mov 64(%rsp), %rdx            # the line length
    call write_all
    test %rax, %rax
    jne .Lbl_bad_write
    mov 40(%rsp), %rdi
    lea str_newline(%rip), %rsi
    mov $1, %rdx
    call write_all
    test %rax, %rax
    jne .Lbl_bad_write
    # The offset moves past the line and its newline; count the record.
    mov 64(%rsp), %rax
    inc %rax
    add %rax, 24(%rsp)
    incq 8(%rsp)
    incq 56(%rsp)
    jmp .Lbl_line
.Lbl_loaded:
    # Sort the pairs by (key, record place).
    mov 8(%rsp), %rdi             # the pair count
    shl $5, %rdi                  # count * 32
    call alloc                    # rax = scratch pairs
    mov %rax, 88(%rsp)
    mov 0(%rsp), %rdi             # the pairs
    mov 8(%rsp), %rsi             # the count
    mov 88(%rsp), %rdx            # the scratch
    call db_sort_pairs
    # Write the index: one line per pair, "<offset> <key>\n".
    xor %rbp, %rbp                # rbp = pair index
.Lbl_index:
    cmp 8(%rsp), %rbp
    jae .Lbl_index_done
    mov %rbp, %rax
    shl $5, %rax
    mov 0(%rsp), %rcx             # the pairs
    mov 16(%rcx,%rax,1), %rdi    # the pair's offset
    lea num_buf(%rip), %rsi
    call int_to_str               # rax = offset text, rdx = length
    mov 48(%rsp), %rdi            # the temp index file
    mov %rax, %rsi
    call write_all
    test %rax, %rax
    jne .Lbl_bad_write
    mov 48(%rsp), %rdi
    lea str_space(%rip), %rsi
    mov $1, %rdx
    call write_all
    test %rax, %rax
    jne .Lbl_bad_write
    mov %rbp, %rax
    shl $5, %rax
    mov 0(%rsp), %rcx             # the pairs
    mov (%rcx,%rax,1), %rsi      # the pair's key
    mov 8(%rcx,%rax,1), %rdx     # the pair's key length
    mov 48(%rsp), %rdi
    call write_all
    test %rax, %rax
    jne .Lbl_bad_write
    mov 48(%rsp), %rdi
    lea str_newline(%rip), %rsi
    mov $1, %rdx
    call write_all
    test %rax, %rax
    jne .Lbl_bad_write
    inc %rbp
    jmp .Lbl_index
.Lbl_index_done:
    # Close the temp files and the source.
    mov 48(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov 40(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov 32(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # Rename the temp files over the store and the index.
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_path
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_path
    lea db_tmp_path(%rip), %rdi
    lea path_buf(%rip), %rsi
    mov $SYS_RENAME, %rax
    syscall
    cmp $0, %rax
    jl .Lbl_bad_rename
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_index_path
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_index_path
    lea db_tmp_path(%rip), %rdi
    lea path_buf(%rip), %rsi
    mov $SYS_RENAME, %rax
    syscall
    cmp $0, %rax
    jl .Lbl_bad_rename
    # Success: the working list is one item, the record count.
    mov $1, %rdi
    call list_ensure_room
    mov 56(%rsp), %rdi
    call int_value                # rax = the count as a number value
    mov cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
    mov 56(%rsp), %rdi
    call set_last_answer_int
    call show_current_text
    xor %rax, %rax                # success
    jmp .Lbl_ret
.Lbl_no_src:
    call set_last_answer_neither
    lea msg_no_copy_src(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Lbl_ret
.Lbl_no_tmp:
    # A temp file would not open: close the source and any temp
    # records file already open, drop the temp files, and fail.
    mov 32(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    cmpq $0, 40(%rsp)
    jl .Lbl_no_tmp_unlink
    mov 40(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lbl_no_tmp_unlink:
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_path
    lea db_tmp_path(%rip), %rdi
    mov $SYS_UNLINK, %rax
    syscall
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_index_path
    lea db_tmp_path(%rip), %rdi
    mov $SYS_UNLINK, %rax
    syscall
    call set_last_answer_neither
    lea msg_no_copy_src(%rip), %rsi
    call print_cstr
    mov %r14, %rsi
    mov %r15, %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Lbl_ret
.Lbl_bad_line:
    # Close the files that are open, and drop the temp files.
    cmpq $0, 32(%rsp)
    jl .Lbl_bl1
    mov 32(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lbl_bl1:
    cmpq $0, 40(%rsp)
    jl .Lbl_bl2
    mov 40(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lbl_bl2:
    cmpq $0, 48(%rsp)
    jl .Lbl_bl3
    mov 48(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lbl_bl3:
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_path
    lea db_tmp_path(%rip), %rdi
    mov $SYS_UNLINK, %rax
    syscall
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_index_path
    lea db_tmp_path(%rip), %rdi
    mov $SYS_UNLINK, %rax
    syscall
    call set_last_answer_neither
    lea msg_db_bad_record(%rip), %rsi
    call print_cstr
    call print_newline
    mov $1, %rax
    jmp .Lbl_ret
.Lbl_bad_write:
    # Close the files that are open, and drop the temp files.
    cmpq $0, 32(%rsp)
    jl .Lbl_bw1
    mov 32(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lbl_bw1:
    cmpq $0, 40(%rsp)
    jl .Lbl_bw2
    mov 40(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lbl_bw2:
    cmpq $0, 48(%rsp)
    jl .Lbl_bw3
    mov 48(%rsp), %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lbl_bw3:
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_path
    lea db_tmp_path(%rip), %rdi
    mov $SYS_UNLINK, %rax
    syscall
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_index_path
    lea db_tmp_path(%rip), %rdi
    mov $SYS_UNLINK, %rax
    syscall
    call set_last_answer_neither
    lea msg_db_bad_store(%rip), %rsi
    call print_cstr
    mov %r14, %rsi
    mov %r15, %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Lbl_ret
.Lbl_bad_rename:
    # The files are already closed: just drop the temp files.
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_path
    lea db_tmp_path(%rip), %rdi
    mov $SYS_UNLINK, %rax
    syscall
    mov %r14, %rdi
    mov %r15, %rsi
    call db_build_tmp_index_path
    lea db_tmp_path(%rip), %rdi
    mov $SYS_UNLINK, %rax
    syscall
    call set_last_answer_neither
    lea msg_db_bad_store(%rip), %rsi
    call print_cstr
    mov %r14, %rsi
    mov %r15, %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Lbl_ret
.Lbl_ret:
    add $104, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_find_record: find one record by its key, using the index.
# In: rdi = name, rsi = name length, rdx = key pointer, rcx = key length.
# Out: rax = 0 on success (the record is the working list, or the
# list is empty on a miss), 1 on failure (neither AND the message).
# The index is searched by binary search, then the record's line is
# read straight from the store at its offset: one line only.
db_find_record:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    mov %rdx, %r14                # r14 = key pointer
    mov %rcx, %r15                # r15 = key length
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov %r15, %rcx
    call db_index_search          # rax = offset, -1 miss, -2 failure
    cmp $-2, %rax
    je .Ldf_load_failed           # the message is already printed
    cmp $-1, %rax
    je .Ldf_miss
    mov %rax, %rbp                # rbp = offset
    # Open the store and read the record's line at the offset.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_path
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldf_no_store              # the store vanished since the index was read
    mov %rax, %rbx                # rbx = store file
    mov %rbx, %rdi
    mov %rbp, %rsi
    call db_read_line_at          # rax = line, rdx = length
    test %rax, %rax
    je .Ldf_bad_close             # no line at the offset: corrupt
    # Drop a carriage return at the end of the line.
    test %rdx, %rdx
    je .Ldf_bad_close             # an empty line is not a record
    cmpb $13, -1(%rax,%rdx,1)
    jne .Ldf_parse
    dec %rdx
    test %rdx, %rdx
    je .Ldf_bad_close
.Ldf_parse:
    # The line must be valid UTF-8, the way the Python interpreter
    # reads it.
    mov %rax, %rdi
    mov %rdx, %rsi
    push %rax                     # the line pointer, across the check
    push %rdx                     # the line length, across the check
    call valid_utf8
    pop %rdx
    pop %rax
    test %rax, %rax
    je .Ldf_bad_close
    mov %rax, %rdi
    mov %rdx, %rsi
    call db_parse_record
    test %rax, %rax
    je .Ldf_bad_close
    # Close the store: the record is parsed and on the heap.
    mov %rbx, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # The record at the offset must carry the key, or the store is
    # corrupt (its index no longer matches its records).
    mov db_tmp_value(%rip), %rdi  # the record
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call db_record_key            # rax = key length, scratch1 = key text
    cmp %r15, %rax
    jne .Ldf_bad
    lea scratch1(%rip), %rdi
    mov %rax, %rsi                # the record's key length
    mov %r14, %rdx                # the sought key
    mov %r15, %rcx                # the sought key length
    call memeq
    test %rax, %rax
    je .Ldf_bad
    mov db_tmp_value(%rip), %rax
    mov cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
    # The answer is the record, as a one-item list.
    mov tmp_items(%rip), %rcx
    mov %rax, (%rcx)
    mov tmp_items(%rip), %rdi
    mov $1, %rsi
    lea hist_list(%rip), %rdx
    call value_new_list
    mov %rax, last_ans(%rip)
    call show_current_text
    xor %rax, %rax
    jmp .Ldf_ret
.Ldf_miss:
    # A missing key is a clean empty result, not a failure.
    movq $0, cur_count(%rip)
    mov cur_items(%rip), %rdi
    mov $0, %rsi
    lea hist_list(%rip), %rdx
    call value_new_list
    mov %rax, last_ans(%rip)
    call show_current_text
    xor %rax, %rax
    jmp .Ldf_ret
.Ldf_load_failed:
    mov $1, %rax
    jmp .Ldf_ret
.Ldf_bad_close:
    mov %rbx, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    jmp .Ldf_bad
.Ldf_bad:
    call set_last_answer_neither
    lea msg_db_bad_store(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Ldf_ret
.Ldf_no_store:
    call set_last_answer_neither
    lea msg_db_no_store(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $1, %rax
.Ldf_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_count_records: count the records in a store, from its index.
# In: rdi = name, rsi = name length.
# Out: rax = 0 on success (the count is printed and is the answer),
# 1 on failure (neither AND the message). The index is streamed one
# line at a time, and every line is checked; the data file is not
# read at all.
db_count_records:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    # The store must exist.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_path
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldc_no_store
    mov %rax, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # The index must exist.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_index_path
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldc_no_index
    mov %rax, %rbx                # rbx = index file
    mov %rbx, %rdi
    call db_reader_init
    xor %r14, %r14                # r14 = count
.Ldc_line:
    call db_next_line              # rax = line, rdx = length
    test %rax, %rax
    je .Ldc_done                  # the end of the index
    mov %rax, %rdi
    mov %rdx, %rsi
    call db_parse_index_line
    test %rax, %rax
    je .Ldc_bad_close
    inc %r14
    jmp .Ldc_line
.Ldc_done:
    mov %rbx, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov %r14, %rdi
    call print_int
    call print_newline
    mov %r14, %rdi
    call set_last_answer_int
    xor %rax, %rax
    jmp .Ldc_ret
.Ldc_bad_close:
    mov %rbx, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    jmp .Ldc_bad_index
.Ldc_bad_index:
    call set_last_answer_neither
    lea msg_db_bad_index(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Ldc_ret
.Ldc_no_store:
    call set_last_answer_neither
    lea msg_db_no_store(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Ldc_ret
.Ldc_no_index:
    call set_last_answer_neither
    lea msg_db_no_index(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $1, %rax
.Ldc_ret:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_remove_record: drop the record with the key from a store.
# In: rdi = name, rsi = name length, rdx = key pointer, rcx = key length.
# Out: rax = 0 on success, 1 on failure (neither AND the message).
# A missing key changes nothing, and a missing store is a failure. A
# store too big for memory mode is rewritten streaming, and the
# working list is left unchanged: it cannot hold the whole store.
db_remove_record:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    mov %rdx, %r14                # r14 = key pointer
    mov %rcx, %r15                # r15 = key length
    # The store must exist.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_path
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldrm_no_store
    mov %rax, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov %r12, %rdi
    mov %r13, %rsi
    call db_open_file
    cmp $2, %rax
    je .Ldrm_disk                 # too big for memory mode: stream it
    test %rax, %rax
    jne .Ldrm_ret                 # 1: the message is already printed
    xor %rbx, %rbx                # rbx = record index
.Ldrm_loop:
    cmp cur_count(%rip), %rbx
    jae .Ldrm_ret_ok              # no such key: nothing changes
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %rbx                     # save the record index
    call db_record_key            # rax = key length, scratch1 = key text
    pop %rbx                      # the record index
    cmp %r15, %rax
    jne .Ldrm_next
    lea scratch1(%rip), %rdi
    mov %rax, %rsi                # the record's key length
    mov %r14, %rdx                # the sought key
    mov %r15, %rcx                # the sought key length
    call memeq
    test %rax, %rax
    jne .Ldrm_found
.Ldrm_next:
    inc %rbx
    jmp .Ldrm_loop
.Ldrm_found:
    # Drop the record: shift the ones after it down one slot.
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx      # rcx = the dropped record
    push %rcx                     # save it
    push %rbx                     # save its index
    mov %rbx, %rcx                # rcx = write index
.Ldrm_shift:
    mov %rcx, %rax
    inc %rax
    cmp cur_count(%rip), %rax
    jae .Ldrm_shifted
    mov cur_items(%rip), %rdx
    mov (%rdx,%rax,8), %rsi
    mov %rsi, (%rdx,%rcx,8)
    inc %rcx
    jmp .Ldrm_shift
.Ldrm_shifted:
    decq cur_count(%rip)
    # Save what is left, and put the record back when saving fails.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_store_file
    test %rax, %rax
    je .Ldrm_stored
    pop %rbx                      # its index
    pop %rcx                      # the record
    mov cur_count(%rip), %rax     # rax = count
.Ldrm_unshift:
    cmp %rbx, %rax
    je .Ldrm_unshifted
    dec %rax
    mov cur_items(%rip), %rdx
    mov (%rdx,%rax,8), %rsi
    mov %rsi, 8(%rdx,%rax,8)
    jmp .Ldrm_unshift
.Ldrm_unshifted:
    mov cur_items(%rip), %rdx
    mov %rcx, (%rdx,%rbx,8)
    incq cur_count(%rip)
    jmp .Ldrm_ret                 # rax is already 1 from db_store_file
.Ldrm_stored:
    add $16, %rsp                 # drop the saved record and index
    jmp .Ldrm_ret_ok
.Ldrm_disk:
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov %r15, %rcx
    call db_remove_disk
    jmp .Ldrm_ret                 # rax is already 0 or 1
.Ldrm_ret_ok:
    xor %rax, %rax
    jmp .Ldrm_ret
.Ldrm_no_store:
    call set_last_answer_neither
    lea msg_db_no_store(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    mov $1, %rax
.Ldrm_ret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# db_remove_disk: drop one record from a disk-mode store, streaming.
# In: rdi = name, rsi = name length, rdx = key pointer, rcx = key length.
# Out: rax = 0 on success, 1 on failure (neither AND the message).
# The record is found in the index, its line is read for the length
# and checked against the key, the records past it are copied to a
# temp file, and the index is rewritten with the offsets after it
# moved down. The temp files are renamed over the store and the
# index only when both are written; a failure leaves the store as it
# was. The working list is unchanged.
db_remove_disk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    mov %rdx, %r14                # r14 = key pointer
    mov %rcx, %r15                # r15 = key length
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov %r15, %rcx
    call db_index_search          # rax = offset, -1 miss, -2 failure
    cmp $-2, %rax
    je .Ldrd_failed               # the message is already printed
    cmp $-1, %rax
    je .Ldrd_ret_ok               # no such key: nothing changes
    mov %rax, %rbx                # rbx = offset
    mov %rax, db_rm_off(%rip)
    # Open the store and read the record's line at the offset.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_path
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldrd_no_store
    mov %rax, %rbp                # rbp = store file
    mov %rbp, %rdi
    mov %rbx, %rsi
    call db_read_line_at          # rax = line, rdx = length, r8 = taken
    test %rax, %rax
    je .Ldrd_bad_store_close      # no line at the offset: corrupt
    mov %r8, db_rm_len(%rip)      # the line's length, with its newline
    # The line must be a record carrying the key.
    test %rdx, %rdx
    je .Ldrd_bad_store_close      # an empty line is not a record
    cmpb $13, -1(%rax,%rdx,1)
    jne .Ldrd_have_len
    dec %rdx
    test %rdx, %rdx
    je .Ldrd_bad_store_close
.Ldrd_have_len:
    mov %rax, %rdi
    mov %rdx, %rsi
    push %rax                     # the line pointer, across the check
    push %rdx                     # the line length, across the check
    call valid_utf8
    pop %rdx
    pop %rax
    test %rax, %rax
    je .Ldrd_bad_store_close
    mov %rax, %rdi
    mov %rdx, %rsi
    call db_parse_record
    test %rax, %rax
    je .Ldrd_bad_store_close
    mov db_tmp_value(%rip), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    call db_record_key
    cmp %r15, %rax
    jne .Ldrd_bad_store_close
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    mov %r14, %rdx
    mov %r15, %rcx
    call memeq
    test %rax, %rax
    je .Ldrd_bad_store_close
    # Copy the store to a temp file, skipping the record's line.
    mov %rbp, db_rm_src(%rip)
    movq $0, db_rm_pos(%rip)
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_tmp_path
    lea db_tmp_path(%rip), %rdi
    mov $(O_WRONLY+O_CREAT+O_TRUNC), %rsi
    mov $0644, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldrd_bad_store_close
    mov %rax, db_rm_dst(%rip)
    mov db_rm_src(%rip), %rdi
    xor %rsi, %rsi
    xor %rdx, %rdx                # SEEK_SET
    mov $SYS_LSEEK, %rax
    syscall
.Ldrd_copy:
    mov db_rm_src(%rip), %rdi
    mov db_chunk_ptr(%rip), %rsi
    mov $65536, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Ldrd_copied              # end of file or a read error: done
    mov %rax, %rbp                # rbp = bytes read
    # First part: [pos, min(offset, pos+n)).
    mov db_rm_pos(%rip), %rax
    add %rbp, %rax                # rax = pos + n
    cmp db_rm_off(%rip), %rax
    cmova db_rm_off(%rip), %rax   # rax = min(offset, pos+n)
    mov db_rm_pos(%rip), %rcx
    sub %rcx, %rax                # rax = first part length
    jle .Ldrd_second
    push %rbp
    mov db_rm_dst(%rip), %rdi
    mov db_chunk_ptr(%rip), %rsi
    mov %rax, %rdx
    call write_all
    pop %rbp
.Ldrd_second:
    # Second part: [max(offset+len, pos), pos+n).
    mov db_rm_off(%rip), %rax
    add db_rm_len(%rip), %rax     # rax = offset + len
    mov db_rm_pos(%rip), %rcx
    cmp %rcx, %rax
    cmovb %rcx, %rax              # rax = max(offset+len, pos)
    mov db_rm_pos(%rip), %rcx
    add %rbp, %rcx                # rcx = pos + n
    sub %rax, %rcx                # rcx = second part length
    jle .Ldrd_advance
    mov %rax, %rdx
    sub db_rm_pos(%rip), %rdx     # rdx = the start in the chunk
    push %rbp
    push %rcx
    mov db_rm_dst(%rip), %rdi
    mov db_chunk_ptr(%rip), %rsi
    add %rdx, %rsi
    mov %rcx, %rdx
    call write_all
    pop %rcx
    pop %rbp
.Ldrd_advance:
    add %rbp, db_rm_pos(%rip)     # pos += n
    jmp .Ldrd_copy
.Ldrd_copied:
    mov db_rm_dst(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov db_rm_src(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # Rewrite the index: drop the entry at the offset, and move the
    # offsets after it down by the line's length.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_index_path
    lea path_buf(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldrd_bad_tmp
    mov %rax, db_rm_src(%rip)
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_tmp_index_path
    lea db_tmp_path(%rip), %rdi
    mov $(O_WRONLY+O_CREAT+O_TRUNC), %rsi
    mov $0644, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ldrd_bad_index_close
    mov %rax, db_rm_dst(%rip)
    mov db_rm_src(%rip), %rdi
    call db_reader_init
.Ldrd_index:
    call db_next_line              # rax = line, rdx = length
    test %rax, %rax
    je .Ldrd_index_done           # the end of the index
    mov %rax, %rdi
    mov %rdx, %rsi
    call db_parse_index_line      # rax = 1/0, rdx = offset, rcx = key, r8 = key len
    test %rax, %rax
    je .Ldrd_bad_index_files
    cmp db_rm_off(%rip), %rdx
    je .Ldrd_index_next           # this entry: drop it
    jb .Ldrd_index_write          # before the removed record: keep it
    sub db_rm_len(%rip), %rdx     # after it: move the offset down
.Ldrd_index_write:
    # Write "<offset> <key>\n" to the temp index.
    push %rdx                     # the offset
    push %rcx                     # the key pointer
    push %r8                      # the key length
    mov %rdx, %rdi
    lea num_buf(%rip), %rsi
    call int_to_str               # rax = offset text, rdx = length
    mov db_rm_dst(%rip), %rdi
    mov %rax, %rsi
    call write_all
    mov db_rm_dst(%rip), %rdi
    lea str_space(%rip), %rsi
    mov $1, %rdx
    call write_all
    pop %r8                       # the key length
    pop %rcx                      # the key pointer
    pop %rdx                      # the offset (spent)
    mov db_rm_dst(%rip), %rdi
    mov %rcx, %rsi
    mov %r8, %rdx
    call write_all
    mov db_rm_dst(%rip), %rdi
    lea str_newline(%rip), %rsi
    mov $1, %rdx
    call write_all
.Ldrd_index_next:
    jmp .Ldrd_index
.Ldrd_index_done:
    mov db_rm_dst(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov db_rm_src(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # Rename the temp files over the store and the index.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_tmp_path
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_path
    lea db_tmp_path(%rip), %rdi
    lea path_buf(%rip), %rsi
    mov $SYS_RENAME, %rax
    syscall
    cmp $0, %rax
    jl .Ldrd_bad_rename
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_tmp_index_path
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_index_path
    lea db_tmp_path(%rip), %rdi
    lea path_buf(%rip), %rsi
    mov $SYS_RENAME, %rax
    syscall
    cmp $0, %rax
    jl .Ldrd_bad_rename
    jmp .Ldrd_ret_ok
.Ldrd_bad_rename:
    # The rename failed: drop the temp files and fail.
    jmp .Ldrd_bad_tmp
.Ldrd_bad_tmp:
    # A failure after the temp store was written: drop both temp files.
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_tmp_path
    lea db_tmp_path(%rip), %rdi
    mov $SYS_UNLINK, %rax
    syscall
    mov %r12, %rdi
    mov %r13, %rsi
    call db_build_tmp_index_path
    lea db_tmp_path(%rip), %rdi
    mov $SYS_UNLINK, %rax
    syscall
    jmp .Ldrd_bad
.Ldrd_bad_index_close:
    mov db_rm_src(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    jmp .Ldrd_bad_tmp
.Ldrd_bad_index_files:
    mov db_rm_dst(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov db_rm_src(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    jmp .Ldrd_bad_tmp
.Ldrd_bad_store_close:
    mov %rbp, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    jmp .Ldrd_bad
.Ldrd_bad:
    call set_last_answer_neither
    lea msg_db_bad_store(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    jmp .Ldrd_failed
.Ldrd_no_store:
    call set_last_answer_neither
    lea msg_db_no_store(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    jmp .Ldrd_failed
.Ldrd_failed:
    mov $1, %rax
    jmp .Ldrd_ret
.Ldrd_ret_ok:
    xor %rax, %rax
.Ldrd_ret:
    pop %rbp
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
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
# serve_in_child: 1 in a forked child answering a visitor, 0 in
# the parent (and when a fork failed and the request is answered
# inline). The child leaves with exit instead of looping back to
# serve the next visitor. serve_lock_fd is the route lock's file
# handle, -1 when no lock is held.
serve_in_child:
    .skip 8
serve_lock_fd:
    .skip 8
http_status:
    .skip 8
# The working list as it was when Serve started, and the request
# items of the visitor being answered. Both are heap arrays that
# grow with the working list: every list array holds list_cap slots.
snap_items:
    .skip 8
snap_count:
    .skip 8
req_items:
    .skip 8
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
# lim_memory is the store's in-memory limit (half the machine's
# memory by default, changeable with Set 'memory'); it lives with
# the other limits because Set owns it, and the entry limit in
# mem_entry_limit follows it.
lim_req_size:
    .skip 8
lim_max_conn:
    .skip 8
lim_field:
    .skip 8
lim_req_time:
    .skip 8
# lim_memory is the store's in-memory limit: half the machine's
# memory by default, changeable with Set 'memory' (its ceiling is
# all the machine's memory). The entry limit in mem_entry_limit
# follows it: one entry per kilobyte, at least one.
lim_memory:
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
# req_bad_utf8: 1 when a decoded path or field of the current
# request was not valid UTF-8. parse_request fails the request
# then, the way it fails a malformed one.
req_bad_utf8:
    .skip 8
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
    lea set_name_buf(%rip), %rdi
    lea str_name_memory(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lset_memory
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
.Lset_memory:
    # The store's in-memory limit: at most the machine's memory.
    lea lim_memory(%rip), %r14
    mov sys_mem_total(%rip), %r13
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
    # A new memory limit changes the store's entry limit with it:
    # one entry per kilobyte, at least one.
    lea lim_memory(%rip), %rcx
    cmp %rcx, %r14
    jne .Lset_done
    mov %rax, %rcx
    shr $10, %rcx
    test %rcx, %rcx
    jne .Lset_mem_ok
    mov $1, %rcx
.Lset_mem_ok:
    mov %rcx, mem_entry_limit(%rip)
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

# contact_value_ok: is this dealer-contact value a phone number,
# a Telegram username, or a Signal username? In: rdi = pointer,
# rsi = length. Out: rax = 1 when it is one of the three, else 0.
# A phone is an optional +, then digits and dashes, with at least
# 7 digits. A Telegram username is an optional @, then a letter,
# then letters, digits, or underscores. A Signal username is a
# letter, then letters, digits, or underscores, optionally a dot
# and digits. The same shapes as the Python contact_value_ok.
contact_value_ok:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12                # r12 = text
    mov %rsi, %r13                # r13 = length
    test %r13, %r13
    je .Lcvo_no
    # --- phone: optional +, digits and dashes, 7+ digits.
    xor %rbx, %rbx                # rbx = position
    xor %r14, %r14                # r14 = digits seen
    movzbq (%r12), %rax
    cmp $'+', %rax
    jne .Lcvo_ph_loop
    inc %rbx
.Lcvo_ph_loop:
    cmp %r13, %rbx
    jae .Lcvo_ph_end
    movzbq (%r12,%rbx,1), %rax
    cmp $'0', %rax
    jb .Lcvo_ph_dash
    cmp $'9', %rax
    jbe .Lcvo_ph_digit
.Lcvo_ph_dash:
    cmp $'-', %rax
    jne .Lcvo_tg                  # not a phone: try Telegram
    jmp .Lcvo_ph_next
.Lcvo_ph_digit:
    inc %r14
.Lcvo_ph_next:
    inc %rbx
    jmp .Lcvo_ph_loop
.Lcvo_ph_end:
    cmp $7, %r14
    jae .Lcvo_yes
    # --- Telegram: optional @, a letter, then letters/digits/_.
.Lcvo_tg:
    xor %rbx, %rbx
    movzbq (%r12), %rax
    cmp $'@', %rax
    jne .Lcvo_tg_first
    inc %rbx
    cmp %r13, %rbx
    jae .Lcvo_sg                  # "@" alone: no name after it
.Lcvo_tg_first:
    # The first name byte must be a letter.
    movzbq (%r12,%rbx,1), %rax
    cmp $'a', %rax
    jb .Lcvo_tg_upper
    cmp $'z', %rax
    jbe .Lcvo_tg_rest
.Lcvo_tg_upper:
    cmp $'A', %rax
    jb .Lcvo_sg
    cmp $'Z', %rax
    ja .Lcvo_sg
.Lcvo_tg_rest:
    inc %rbx
.Lcvo_tg_loop:
    cmp %r13, %rbx
    jae .Lcvo_yes
    movzbq (%r12,%rbx,1), %rax
    cmp $'a', %rax
    jb .Lcvo_tg_not_lower
    cmp $'z', %rax
    jbe .Lcvo_tg_next
.Lcvo_tg_not_lower:
    cmp $'A', %rax
    jb .Lcvo_tg_not_upper
    cmp $'Z', %rax
    jbe .Lcvo_tg_next
.Lcvo_tg_not_upper:
    cmp $'0', %rax
    jb .Lcvo_tg_not_digit
    cmp $'9', %rax
    jbe .Lcvo_tg_next
.Lcvo_tg_not_digit:
    cmp $'_', %rax
    je .Lcvo_tg_next
    jmp .Lcvo_sg                  # not a Telegram name: try Signal
.Lcvo_tg_next:
    inc %rbx
    jmp .Lcvo_tg_loop
    # --- Signal: a letter, letters/digits/_, optionally .digits.
.Lcvo_sg:
    xor %rbx, %rbx
    movzbq (%r12), %rax
    cmp $'a', %rax
    jb .Lcvo_sg_upper
    cmp $'z', %rax
    jbe .Lcvo_sg_rest
.Lcvo_sg_upper:
    cmp $'A', %rax
    jb .Lcvo_no
    cmp $'Z', %rax
    ja .Lcvo_no
.Lcvo_sg_rest:
    inc %rbx
.Lcvo_sg_loop:
    cmp %r13, %rbx
    jae .Lcvo_yes
    movzbq (%r12,%rbx,1), %rax
    cmp $'.', %rax
    je .Lcvo_sg_dot
    cmp $'a', %rax
    jb .Lcvo_sg_not_lower
    cmp $'z', %rax
    jbe .Lcvo_sg_next
.Lcvo_sg_not_lower:
    cmp $'A', %rax
    jb .Lcvo_sg_not_upper
    cmp $'Z', %rax
    jbe .Lcvo_sg_next
.Lcvo_sg_not_upper:
    cmp $'0', %rax
    jb .Lcvo_sg_not_digit
    cmp $'9', %rax
    jbe .Lcvo_sg_next
.Lcvo_sg_not_digit:
    cmp $'_', %rax
    je .Lcvo_sg_next
    jmp .Lcvo_no
.Lcvo_sg_next:
    inc %rbx
    jmp .Lcvo_sg_loop
.Lcvo_sg_dot:
    # A dot: digits must follow, to the end.
    inc %rbx
    cmp %r13, %rbx
    jae .Lcvo_no                  # nothing after the dot
.Lcvo_sg_digits:
    cmp %r13, %rbx
    jae .Lcvo_yes
    movzbq (%r12,%rbx,1), %rax
    cmp $'0', %rax
    jb .Lcvo_no
    cmp $'9', %rax
    ja .Lcvo_no
    inc %rbx
    jmp .Lcvo_sg_digits
.Lcvo_yes:
    mov $1, %rax
    jmp .Lcvo_done
.Lcvo_no:
    xor %rax, %rax
.Lcvo_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# validate_submission: is this request a report submission, and if
# so is it well-formed? A POST to /report must carry every required
# field (phone, name, corner, city, country, note) exactly once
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
    mov req_items(%rip), %rax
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
    mov req_items(%rip), %rax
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
    jae .Lvs_contact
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
    mov req_items(%rip), %rax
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
.Lvs_contact:
    # The phone field is the dealer contact: its value must be a
    # phone number, a Telegram username, or a Signal username.
    # Anything else is refused like a missing field.
    xor %rbx, %rbx                # rbx = item index
.Lvs_ct_scan:
    cmp req_count(%rip), %rbx
    jae .Lvs_dup                  # no phone item: cannot happen here
    mov req_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    push %rbx
    call field_key                # rax = key, rcx = has value
    mov %rax, %rdi
    lea str_f_phone(%rip), %rsi
    call streq
    pop %rbx
    test %rax, %rax
    jne .Lvs_ct_found
    inc %rbx
    jmp .Lvs_ct_scan
.Lvs_ct_found:
    # The value is the item's text after its first word.
    mov req_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %rbx
    call value_text               # rax = length, scratch1 = text
    pop %rbx
    mov %rax, %r14                # r14 = text length
    lea scratch1(%rip), %rdi
    mov %rax, %rsi
    push %rbx
    push %r14
    call split_words              # rax = word count
    pop %r14
    pop %rbx
    cmp $2, %rax
    jb .Lvs_bad                   # no value word: cannot happen here
    lea w_ptr(%rip), %rax
    mov 8(%rax), %rax             # second word = value start
    lea scratch1(%rip), %rcx
    sub %rcx, %rax                # rax = value offset
    lea scratch1(%rip), %rdi
    add %rax, %rdi                # rdi = value pointer
    mov %r14, %rsi
    sub %rax, %rsi                # rsi = value length
    call contact_value_ok
    test %rax, %rax
    je .Lvs_bad
    jmp .Lvs_dup
.Lvs_dup:
    # No field name may appear twice, required or not.
    mov $2, %rbx                  # rbx = first item index
.Lvs_dup_outer:
    cmp req_count(%rip), %rbx
    jae .Lvs_ok
    mov req_items(%rip), %rax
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
    mov req_items(%rip), %rax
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
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    mov snap_items(%rip), %rax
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
    call accept_visitor
    cmp $1, %rax
    je .Lsrv_done                 # timeout: no visitor, return
    cmp $2, %rax
    je .Lsrv_loop                 # a bad accept: carry on serving
    # A visitor is connected. Fork: the child reads the request
    # and answers it, the parent goes back to listening, so one
    # slow visitor never stalls the others. Forking after accept
    # but before reading is what keeps a dribbling visitor from
    # holding the server: the reading happens in the child.
    mov $SYS_FORK, %rax
    syscall
    cmp $0, %rax
    jg .Lsrv_parent               # parent: a child has the visitor
    jl .Lsrv_fork_inline          # fork failed: answer inline
    # The child: it owns the visitor now. The listener stays
    # with the parent.
    movq $1, serve_in_child(%rip)
    cmpq $-1, server_fd(%rip)
    je .Lsrv_child_read
    mov server_fd(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, server_fd(%rip)
.Lsrv_child_read:
    call read_request
    cmp $2, %rax
    je .Lsrv_child_exit           # bad, slow, or oversize: closed already
    jmp .Lsrv_save_setup          # a request is ready: answer it
.Lsrv_parent:
    # The parent keeps listening: close its copy of the visitor's
    # socket (the child owns it now) and serve the next one. If
    # it did not close it, the visitor would never see the
    # connection end.
    cmpq $-1, conn_fd(%rip)
    je .Lsrv_loop
    mov conn_fd(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, conn_fd(%rip)
    jmp .Lsrv_loop
.Lsrv_fork_inline:
    # No child: answer this visitor here, the old way.
    call read_request
    cmp $2, %rax
    je .Lsrv_loop                 # a bad request: carry on serving
.Lsrv_save_setup:
    # A request is ready: the working list is the request. Save it.
    mov cur_count(%rip), %rax
    mov %rax, req_count(%rip)
    xor %rbx, %rbx
.Lsrv_save_req:
    cmp req_count(%rip), %rbx
    jae .Lsrv_validate
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    mov req_items(%rip), %rax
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
    mov cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
    jmp .Lsrv_answer
.Lsrv_route:
    # The path is the second item of the request.
    cmpq $2, req_count(%rip)
    jb .Lsrv_404
    mov req_items(%rip), %rax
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
    # One route at a time: take the route lock before the route
    # runs, and let it go when it is done (see serve_lock). The
    # lock call clobbers rsi, so the route name's length is
    # worked out again after it.
    call serve_lock_acquire
    mov %r14, %rdi
    call strlen
    mov %rax, %rsi
    mov %r14, %rdi
    call read_t_file              # builds the page in the working list
    call serve_lock_release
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
    mov cur_items(%rip), %rcx
    mov %rax, (%rcx)
    movq $1, cur_count(%rip)
.Lsrv_answer:
    call send_response
    # Close the visit, then serve the next one.
    cmpq $-1, conn_fd(%rip)
    je .Lsrv_next
    mov conn_fd(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, conn_fd(%rip)
.Lsrv_next:
    cmpq $1, serve_in_child(%rip)
    je .Lsrv_child_exit
    jmp .Lsrv_loop
.Lsrv_child_exit:
    # The child is done with this visitor: let the route lock go
    # if it holds it, and leave. The parent keeps serving.
    call serve_lock_release
    mov $SYS_EXIT, %rax
    xor %rdi, %rdi
    syscall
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
    mov snap_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    mov cur_items(%rip), %rax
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
    push %rbx
    call list_ensure_one
    pop %rbx
    test %rax, %rax
    jne .Lsls_done               # no room: stop (the list is capped)
    mov cur_count(%rip), %rax
    mov req_items(%rip), %rcx
    mov (%rcx,%rbx,8), %rcx
    mov cur_items(%rip), %rdx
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
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    push %rbx
    call value_has_word_plain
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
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
    call text_has_word_plain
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
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    mov tmp_items(%rip), %rax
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
    mov tmp_items(%rip), %rax
    mov (%rax,%rbx,8), %rcx
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
    mov (%rax), %r12              # r12 = first item
    mov V_TEXT(%r12), %rax
    test %rax, %rax
    jne .Lrun_no_target
    # Target first: need a second item, the line.
    cmpq $2, cur_count(%rip)
    jb .Lrun_done                 # only the target: nothing to run
    mov V_ITEMS(%r12), %r13       # r13 = target items array
    mov V_COUNT(%r12), %r14       # r14 = target count
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rdi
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
    mov cur_items(%rip), %rsi     # src = the working list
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
    mov cur_items(%rip), %rax
    mov %r14, (%rax)
    xor %rbx, %rbx                # rbx = rest index
.Lrun_restore:
    cmp %rcx, %rbx
    jae .Lrun_restored
    mov (%r13,%rbx,8), %rax
    mov cur_items(%rip), %rdx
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

# ==================================================================
# Debugger (piece 9a). `Debug [file]` steps through a program one
# line at a time, printing `Step N: <line>`, running the line, then
# showing the list. `Debug [file] with [control-file]` steps under
# the control file: Step, Run, Stop, or an inspection line run on
# the current list. A line that fails stops the debug with
# `Stopped at line N: <line>`. The debugger does not change the
# result: a stepped run ends with the same list as a normal run.
# All state lives on the stack, so a Debug inside a debugged
# program works. This section does not touch the server, the HTTP
# client, crypto, the database, concurrency, dates, Unicode, or
# decimals.
# ==================================================================
    .section .rodata
    .align 8
dbg_step_str:
    .asciz "step"
dbg_stop_str:
    .asciz "stop"
dbg_run_str:
    .asciz "run"
dbg_cap:
    .asciz "Debug"
msg_dbg_step:
    .asciz "Step "
msg_dbg_colon:
    .asciz ": "
msg_dbg_stopped:
    .asciz "Stopped at line "
msg_dbg_no_program:
    .asciz "I do not know the program: "
    .section .text

# read_debug_file: read a whole file into a fresh heap buffer.
# In: rdi = file name pointer, rsi = file name length.
# Out: rax = buffer pointer (0 when the file is missing),
# rdx = byte count (or -1 when the file is not valid UTF-8: the
# failure message is already printed and the last answer is
# already neither, so the caller just stops). The name is taken
# as given (no suffix added) and read from the program's
# directory. A file holds at most 64 KB, the .t limit.
read_debug_file:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdi, %r12                # r12 = name
    mov %rsi, %r13                # r13 = name length
    push %r12
    push %r13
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
    jl .Lrdf_missing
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
    mov %rax, %r12                # r12 = bytes read (save it before
    mov %r14, %rdi                # the close below overwrites rax)
    mov $SYS_CLOSE, %rax
    syscall
    cmp $0, %r12
    jl .Lrdf_missing_buf          # read error: no file to debug
    # The file must be valid UTF-8 text: a bad byte fails cleanly
    # (neither AND the message), and nothing runs.
    mov %rbx, %rdi
    mov %r12, %rsi
    call valid_utf8
    test %rax, %rax
    jne .Lrdf_ok
    call set_last_answer_neither
    lea msg_no_understand_file(%rip), %rsi
    call print_cstr
    mov 8(%rsp), %rsi             # the saved name pointer
    mov (%rsp), %rdx              # the saved name length
    call print_str
    call print_newline
    mov $-1, %rdx
    xor %rax, %rax
    jmp .Lrdf_done
.Lrdf_ok:
    mov %rbx, %rax                # rax = buffer
    mov %r12, %rdx                # rdx = byte count
    jmp .Lrdf_done
.Lrdf_missing_buf:
    xor %rax, %rax
    xor %rdx, %rdx
    jmp .Lrdf_done
.Lrdf_missing:
    xor %rax, %rax
    xor %rdx, %rdx
.Lrdf_done:
    pop %r13
    pop %r12
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# last_answer_is_neither: is the last answer the neither word?
# A failed command gives neither, so the debugger stops there.
# A list value is never neither, even a list holding neither.
# Out: rax = 1 when yes, 0 when no.
last_answer_is_neither:
    mov last_ans(%rip), %rax
    test %rax, %rax
    je .Llai_no
    cmpq $0, V_ITEMS(%rax)
    jne .Llai_no
    mov V_TEXT(%rax), %rdi
    test %rdi, %rdi
    je .Llai_no
    push %rdi
    call strlen
    pop %rdi
    cmp $7, %rax
    jne .Llai_no
    mov $7, %rsi
    lea str_neither(%rip), %rdx
    mov $7, %rcx
    call memeq
    ret
.Llai_no:
    xor %rax, %rax
    ret

# cmd_debug_fn: Debug [file] [with [control-file]].
# The step loop lives on the stack: 0 target pointer, 8 target
# length, 16 target position, 24 control pointer, 32 control
# length, 40 control position, 48 step number, 56 file line
# number, 64 run-to-end flag, 72 control present, 80 trimmed
# line pointer, 88 trimmed line length, 96 line pointer, 104
# line length, 112 next position, 120 in-comment flag, 128
# control trimmed pointer, 136 control trimmed length, 144
# control next position, 152 control name pointer, 160 control
# name length. The names live in locals, never pushed: a push
# would move rsp and shift every local offset below it.
cmd_debug_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $176, %rsp
    xor %rax, %rax
    mov %rax, 0(%rsp)
    mov %rax, 8(%rsp)
    mov %rax, 16(%rsp)
    mov %rax, 24(%rsp)
    mov %rax, 32(%rsp)
    mov %rax, 40(%rsp)
    mov %rax, 48(%rsp)
    mov %rax, 56(%rsp)
    mov %rax, 64(%rsp)
    mov %rax, 72(%rsp)
    mov %rax, 80(%rsp)
    mov %rax, 88(%rsp)
    mov %rax, 96(%rsp)
    mov %rax, 104(%rsp)
    mov %rax, 112(%rsp)
    mov %rax, 120(%rsp)
    mov %rax, 128(%rsp)
    mov %rax, 136(%rsp)
    mov %rax, 144(%rsp)
    mov %rax, 152(%rsp)
    mov %rax, 160(%rsp)
    # No words at all: fail, naming the command.
    cmpq $0, d_nwords(%rip)
    je .Ldbg_no_words
    # The target is the first rest word. Look for "with" among
    # the rest words after it: the word after "with" is the
    # control file.
    lea d_words_ptr(%rip), %rax
    mov (%rax), %r12              # r12 = target name
    lea d_words_len(%rip), %rax
    mov (%rax), %r13              # r13 = target name length
    mov d_nwords(%rip), %r14      # r14 = rest word count
    mov $1, %r15                  # r15 = index to check
.Ldbg_with_loop:
    cmp %r14, %r15
    jae .Ldbg_no_with
    lea d_words_ptr(%rip), %rax
    mov (%rax,%r15,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%r15,8), %rsi
    lea str_with(%rip), %rdx
    mov $4, %rcx
    call memeq
    test %rax, %rax
    jne .Ldbg_with_found
    inc %r15
    jmp .Ldbg_with_loop
.Ldbg_with_found:
    inc %r15                      # r15 = control name index
    cmp %r14, %r15
    jae .Ldbg_with_no_name
    lea d_words_ptr(%rip), %rax
    mov (%rax,%r15,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%r15,8), %rsi
    mov %rdi, 152(%rsp)           # keep the control name in locals
    mov %rsi, 160(%rsp)
    movq $1, 72(%rsp)             # control present
    jmp .Ldbg_read_target
.Ldbg_no_with:
    jmp .Ldbg_read_target
.Ldbg_with_no_name:
    # "with" with nothing after it: fail, naming the line.
    call set_last_answer_neither
    lea msg_dbg_no_program(%rip), %rsi
    call print_cstr
    lea dbg_cap(%rip), %rsi
    call print_cstr
    mov $' ', %rdi
    call print_char
    lea d_rest(%rip), %rsi
    mov d_rest_len(%rip), %rdx
    call print_str
    call print_newline
    jmp .Ldbg_done
.Ldbg_no_words:
    call set_last_answer_neither
    lea msg_dbg_no_program(%rip), %rsi
    call print_cstr
    lea dbg_cap(%rip), %rsi
    call print_cstr
    call print_newline
    jmp .Ldbg_done
.Ldbg_read_target:
    # The target name is still in (r12, r13) when there is no
    # control file; with one, the control name was pushed and the
    # target name is still in the first rest word.
    cmpq $0, 72(%rsp)
    je .Ldbg_target_name
    lea d_words_ptr(%rip), %rax
    mov (%rax), %r12
    lea d_words_len(%rip), %rax
    mov (%rax), %r13
.Ldbg_target_name:
    mov %r12, %rdi
    mov %r13, %rsi
    call read_debug_file
    test %rax, %rax
    jne .Ldbg_target_ok
    cmp $-1, %rdx
    je .Ldbg_done                 # not UTF-8: already reported
    call set_last_answer_neither
    lea msg_dbg_no_program(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    jmp .Ldbg_done
.Ldbg_target_ok:
    mov %rax, 0(%rsp)             # target pointer
    mov %rdx, 8(%rsp)             # target length
    cmpq $0, 72(%rsp)
    je .Ldbg_loop
    # Read the control file: its name is in the locals.
    mov 152(%rsp), %r12           # control name pointer
    mov 160(%rsp), %r13           # control name length
    mov %r12, %rdi
    mov %r13, %rsi
    call read_debug_file
    test %rax, %rax
    jne .Ldbg_control_ok
    cmp $-1, %rdx
    je .Ldbg_done                 # not UTF-8: already reported
    call set_last_answer_neither
    lea msg_dbg_no_program(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %r13, %rdx
    call print_str
    call print_newline
    jmp .Ldbg_done
.Ldbg_control_ok:
    mov %rax, 24(%rsp)            # control pointer
    mov %rdx, 32(%rsp)            # control length
.Ldbg_loop:
    # Done when the target position reaches its length.
    mov 16(%rsp), %rax
    cmp 8(%rsp), %rax
    jae .Ldbg_done
    # The next line is [pos, newline). Count the file line.
    mov 56(%rsp), %rax
    inc %rax
    mov %rax, 56(%rsp)
    mov 0(%rsp), %r12             # r12 = target text
    mov 8(%rsp), %r13             # r13 = target length
    mov 16(%rsp), %rax            # rax = line start
.Ldbg_find_nl:
    cmp %r13, %rax
    jae .Ldbg_line_end
    cmpb $10, (%r12,%rax,1)
    je .Ldbg_line_end
    inc %rax
    jmp .Ldbg_find_nl
.Ldbg_line_end:
    mov %rax, %r14                # r14 = line end
    mov %rax, %rcx
    cmp %r13, %rax
    jae .Ldbg_next_is_end
    inc %rcx                      # skip the newline
.Ldbg_next_is_end:
    mov %rcx, 112(%rsp)           # next position
    mov 16(%rsp), %rax
    lea (%r12,%rax,1), %rdi       # rdi = line pointer
    mov %r14, %rsi
    sub 16(%rsp), %rsi            # rsi = line length
    mov %rdi, 96(%rsp)
    mov %rsi, 104(%rsp)
    call trim
    mov %rax, 80(%rsp)            # trimmed pointer
    mov %rdx, 88(%rsp)            # trimmed length
    # Inside a comment: skip until a line ends with '!'.
    cmpq $0, 120(%rsp)
    je .Ldbg_not_comment
    cmpq $0, 88(%rsp)
    je .Ldbg_advance
    mov 80(%rsp), %rax
    mov 88(%rsp), %rcx
    movzbq -1(%rax,%rcx,1), %rax
    cmp $'!', %rax
    jne .Ldbg_advance
    movq $0, 120(%rsp)
    jmp .Ldbg_advance
.Ldbg_not_comment:
    cmpq $0, 88(%rsp)
    je .Ldbg_advance              # empty line
    mov 80(%rsp), %rax
    cmpb $'#', (%rax)
    je .Ldbg_advance
    # A lowercase first letter starts a comment, unless the line
    # ends with '?' (a question) or '!' (a one-line comment).
    movzbq (%rax), %rdi
    call is_lower
    test %rax, %rax
    je .Ldbg_runnable
    mov 80(%rsp), %rax
    mov 88(%rsp), %rcx
    movzbq -1(%rax,%rcx,1), %rax
    cmp $'?', %rax
    je .Ldbg_runnable
    cmp $'!', %rax
    je .Ldbg_advance
    movq $1, 120(%rsp)
    jmp .Ldbg_advance
.Ldbg_advance:
    mov 112(%rsp), %rax
    mov %rax, 16(%rsp)
    jmp .Ldbg_loop
.Ldbg_runnable:
    # With a control file and not running to the end, the next
    # control decides: Step, Run, Stop, or an inspection.
    cmpq $0, 72(%rsp)
    je .Ldbg_run_step
    cmpq $0, 64(%rsp)
    jne .Ldbg_run_step
.Ldbg_control:
    mov 40(%rsp), %rax
    cmp 32(%rsp), %rax
    jae .Ldbg_done                # controls run out: stop
    mov 24(%rsp), %r12            # r12 = control text
    mov 32(%rsp), %r13            # r13 = control length
    mov 40(%rsp), %rax            # rax = control line start
.Ldbg_ctl_find_nl:
    cmp %r13, %rax
    jae .Ldbg_ctl_line_end
    cmpb $10, (%r12,%rax,1)
    je .Ldbg_ctl_line_end
    inc %rax
    jmp .Ldbg_ctl_find_nl
.Ldbg_ctl_line_end:
    mov %rax, %r14
    mov %rax, %rcx
    cmp %r13, %rax
    jae .Ldbg_ctl_next_is_end
    inc %rcx
.Ldbg_ctl_next_is_end:
    mov %rcx, 144(%rsp)           # control next position
    mov 40(%rsp), %rax
    lea (%r12,%rax,1), %rdi
    mov %r14, %rsi
    sub 40(%rsp), %rsi
    call trim
    mov %rax, 128(%rsp)           # control trimmed pointer
    mov %rdx, 136(%rsp)           # control trimmed length
    mov 144(%rsp), %rax
    mov %rax, 40(%rsp)            # advance the control position
    cmpq $0, 136(%rsp)
    je .Ldbg_run_step             # a blank control line is a Step
    mov 128(%rsp), %rax
    cmpb $'#', (%rax)
    je .Ldbg_run_step
    # The first word, lowercased into cmd_buf, decides.
    mov 128(%rsp), %rdi
    mov 136(%rsp), %rsi
    call split_words
    cmp $0, %rax
    je .Ldbg_run_step
    lea w_ptr(%rip), %rax
    mov (%rax), %rdi
    lea w_len(%rip), %rax
    mov (%rax), %rsi
    lea cmd_buf(%rip), %rdx
    call lower_copy
    lea cmd_buf(%rip), %rdi
    lea dbg_step_str(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Ldbg_run_step
    lea cmd_buf(%rip), %rdi
    lea dbg_run_str(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Ldbg_control_run
    lea cmd_buf(%rip), %rdi
    lea dbg_stop_str(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Ldbg_done
    # An inspection: a lowercase line that is not a question is
    # a comment line in the control file, so skip it. Otherwise
    # run it on the current list and stay paused.
    mov 128(%rsp), %rax
    movzbq (%rax), %rdi
    call is_lower
    test %rax, %rax
    je .Ldbg_inspect
    mov 128(%rsp), %rax
    mov 136(%rsp), %rcx
    movzbq -1(%rax,%rcx,1), %rax
    cmp $'?', %rax
    je .Ldbg_inspect
    jmp .Ldbg_control             # comment: next control
.Ldbg_inspect:
    mov 128(%rsp), %rdi
    mov 136(%rsp), %rsi
    xor %rbx, %rbx                # inspections have no comment state
    call run_one_line
    jmp .Ldbg_control
.Ldbg_control_run:
    movq $1, 64(%rsp)             # run the rest to the end
.Ldbg_run_step:
    mov 48(%rsp), %rax
    inc %rax
    mov %rax, 48(%rsp)            # step number
    lea msg_dbg_step(%rip), %rsi
    call print_cstr
    mov 48(%rsp), %rdi
    call print_int
    lea msg_dbg_colon(%rip), %rsi
    call print_cstr
    mov 80(%rsp), %rsi
    mov 88(%rsp), %rdx
    call print_str
    call print_newline
    # Run the line, carrying the comment state in rbx.
    mov 120(%rsp), %rbx
    mov 96(%rsp), %rdi
    mov 104(%rsp), %rsi
    call run_one_line
    mov %rbx, 120(%rsp)
    call show_current_text
    call last_answer_is_neither
    test %rax, %rax
    je .Ldbg_step_done
    lea msg_dbg_stopped(%rip), %rsi
    call print_cstr
    mov 56(%rsp), %rdi
    call print_int
    lea msg_dbg_colon(%rip), %rsi
    call print_cstr
    mov 80(%rsp), %rsi
    mov 88(%rsp), %rdx
    call print_str
    call print_newline
    jmp .Ldbg_done
.Ldbg_step_done:
    mov 112(%rsp), %rax
    mov %rax, 16(%rsp)
    jmp .Ldbg_loop
.Ldbg_done:
    add $176, %rsp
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
    # A cut at the byte cap can end mid-character: drop the
    # incomplete tail sequence, so the text ends on a boundary.
    mov %r14, %rdi
    mov %r10, %rsi
    call utf8_trim_tail           # rax = length, tail trimmed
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
    # The decoded key must be valid UTF-8 text.
    lea field_key_buf(%rip), %rdi
    mov %rax, %rsi
    call valid_utf8
    test %rax, %rax
    jne .Lpf_key_ok
    movq $1, req_bad_utf8(%rip)
.Lpf_key_ok:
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
    # The decoded value must be valid UTF-8 text too.
    lea field_val_buf(%rip), %rdi
    mov %rax, %rsi
    call valid_utf8
    test %rax, %rax
    jne .Lpf_val_ok
    movq $1, req_bad_utf8(%rip)
.Lpf_val_ok:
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
    lea field_key_buf(%rip), %rdi
    mov %rax, %rsi
    call valid_utf8
    test %rax, %rax
    jne .Lpf_key2_ok
    movq $1, req_bad_utf8(%rip)
.Lpf_key2_ok:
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
    push %rax                     # the field value, across the ensure
    call list_ensure_one
    test %rax, %rax
    jne .Lpf_full
    pop %rax
    mov cur_count(%rip), %rcx
    mov cur_items(%rip), %rdx
    mov %rax, (%rdx,%rcx,8)
    incq cur_count(%rip)
    jmp .Lpf_advance
.Lpf_full:
    pop %rax                      # drop the field value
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
    # No bad UTF-8 seen in this request yet.
    movq $0, req_bad_utf8(%rip)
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
    mov cur_items(%rip), %rcx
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
    # The decoded path must be valid UTF-8 text.
    lea req_path_buf(%rip), %rdi
    mov %r15, %rsi
    call valid_utf8
    test %rax, %rax
    je .Lpr_bad
    lea req_path_buf(%rip), %rdi
    mov %r15, %rsi
    lea hist_word(%rip), %rdx
    call value_new_word
    mov cur_items(%rip), %rcx
    mov %rax, 8(%rcx)
    movq $2, cur_count(%rip)
    # query = target[r14+1..end). Parse its fields.
    lea (%r12,%r14,1), %rax
    lea 1(%rax), %rdi
    mov %r13, %rsi
    sub %r14, %rsi
    dec %rsi
    call parse_fields
    cmpq $0, req_bad_utf8(%rip)
    jne .Lpr_bad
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
    call valid_utf8
    test %rax, %rax
    je .Lpr_bad
    lea req_path_buf(%rip), %rdi
    mov %r15, %rsi
    lea hist_word(%rip), %rdx
    call value_new_word
    mov cur_items(%rip), %rcx
    mov %rax, 8(%rcx)
    movq $2, cur_count(%rip)
.Lpr_body:
    # A POST form body is read the same way as a query string, but
    # only when the body is a form (or says nothing about its type).
    # The method is the first item of the list.
    mov cur_items(%rip), %rax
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
    cmpq $0, req_bad_utf8(%rip)
    jne .Lpr_bad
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
    push %rax                     # the ip item, across the ensure
    call list_ensure_one
    test %rax, %rax
    jne .Lipi_full
    pop %rax
    push %rax                     # keep the value across the shift
    # Shift items 2..count-1 one place right, from the end down.
    mov cur_count(%rip), %rcx
.Lipi_shift:
    cmp $2, %rcx
    jbe .Lipi_shift_done
    mov cur_items(%rip), %rdx
    mov -8(%rdx,%rcx,8), %rax     # item rcx-1
    mov %rax, (%rdx,%rcx,8)       # to slot rcx
    dec %rcx
    jmp .Lipi_shift
.Lipi_shift_done:
    pop %rax
    mov cur_items(%rip), %rdx
    mov %rax, 16(%rdx)            # slot 2
    incq cur_count(%rip)
    jmp .Lipi_done
.Lipi_full:
    pop %rax                      # drop the ip item
.Lipi_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# ==================================================================
# Concurrency: one child per visitor, one route at a time.
# Serve forks after accept but before reading (see cmd_serve_fn),
# so a slow visitor stalls only its own child. accept_request is
# therefore split in two: accept_visitor waits for a visitor and
# accepts them, read_request reads the request on the open
# connection. A bare Accept still calls accept_request, which
# does both, so its behaviour is unchanged.
# ==================================================================

# accept_visitor: wait for a visitor and accept them. In: rdi =
# timeout in milliseconds, or -1 to wait forever. Out: rax = 0
# when a visitor is connected (conn_fd is open), 1 when no
# visitor arrived in time, 2 when it failed (neither is set and
# the message is printed).
accept_visitor:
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
    je .Lav_timeout               # 0: no visitor in time
    jl .Lav_fail                  # error: cannot accept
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
    jl .Lav_fail
    mov %rax, conn_fd(%rip)
    xor %rax, %rax                # 0: a visitor is connected
    jmp .Lav_done
.Lav_timeout:
    mov $1, %rax
    jmp .Lav_done
.Lav_fail:
    call set_last_answer_neither
    lea msg_no_accept(%rip), %rsi
    call print_cstr
    call print_newline
    mov $2, %rax
.Lav_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# read_request: read the request on the open connection (conn_fd)
# and make it the working list. Out: rax = 0 when a request is
# ready (the working list is the request and conn_fd is open),
# 2 when it failed (neither is set and the message is printed,
# and the connection is closed). The request has lim_req_time
# seconds from here to arrive in full: a visitor that dribbles
# a byte at a time is cut off, and the connection closed.
read_request:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # The request has lim_req_time seconds from here to arrive in full.
    call now_sec
    add lim_req_time(%rip), %rax
    mov %rax, req_deadline(%rip)
    # Read the request into req_buf, until the headers are complete
    # and the body the headers promise has arrived, or the buffer
    # fills, or the visitor goes quiet (5 seconds) or goes away.
    movq $0, req_len(%rip)
    movq $0, req_head_len(%rip)
.Lrr_read_loop:
    mov req_len(%rip), %rax
    cmp lim_req_size(%rip), %rax
    jae .Lrr_buf_full             # full: over the cap, or exactly at it
    # Ten seconds from accept is all a request gets: a visitor
    # that dribbles one byte at a time must not hold the server.
    call now_sec
    cmp req_deadline(%rip), %rax
    jae .Lrr_too_slow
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
    jbe .Lrr_poll_set
    mov $5000, %rax
.Lrr_poll_set:
    mov %rax, %rdx
    mov $SYS_POLL, %rax
    syscall
    cmp $0, %rax
    jg .Lrr_do_read                # bytes waiting: read them
    # The poll timed out, or errored: past the deadline the
    # visitor was too slow, so cut it off with the slow message;
    # otherwise take what has arrived so far.
    call now_sec
    cmp req_deadline(%rip), %rax
    jae .Lrr_too_slow
    jmp .Lrr_have_request
.Lrr_do_read:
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
    jle .Lrr_have_request         # closed or error: take what we have
    add %rax, req_len(%rip)
    # Are the headers complete? Look for the blank line.
    call req_headers_complete
    test %rax, %rax
    je .Lrr_read_loop             # not yet: keep reading
    # The headers are complete. Is the body complete?
    call req_body_needed
    test %rax, %rax
    je .Lrr_have_request
    jmp .Lrr_read_loop
.Lrr_buf_full:
    # The buffer is full, so the request is at least the
    # request-size limit bytes. Headers alone filling it, or a body
    # promise that has not all arrived, means it is over the cap.
    call req_headers_complete
    test %rax, %rax
    je .Lrr_too_big
    call req_body_needed
    test %rax, %rax
    jne .Lrr_too_big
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
    jle .Lrr_have_request         # quiet: exactly at the cap, answer it
    mov conn_fd(%rip), %rdi
    lea req_probe(%rip), %rsi
    mov $1, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Lrr_have_request         # closed: exactly at the cap, answer it
    jmp .Lrr_too_big
.Lrr_too_big:
    # Answer 413 with the fixed page, close, and carry on serving.
    cmpq $-1, conn_fd(%rip)
    je .Lrr_big_msg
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
.Lrr_big_msg:
    call set_last_answer_neither
    lea msg_request_too_big(%rip), %rsi
    call print_cstr
    call print_newline
    mov $2, %rax
    jmp .Lrr_done
.Lrr_have_request:
    # Parse the request into the working list.
    call parse_request
    test %rax, %rax
    jne .Lrr_malformed
    # Then put the visitor's IP in, as the third item.
    call insert_peer_ip
    xor %rax, %rax                # 0: a request is ready
    jmp .Lrr_done
.Lrr_malformed:
    # Close the connection: a malformed request gets no answer.
    mov conn_fd(%rip), %rdi
    cmp $-1, %rdi
    je .Lrr_malformed_msg
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, conn_fd(%rip)
.Lrr_malformed_msg:
    call set_last_answer_neither
    lea msg_no_request(%rip), %rsi
    call print_cstr
    call print_newline
    mov $2, %rax
    jmp .Lrr_done
.Lrr_too_slow:
    # Close the connection: a visitor that never finishes its
    # request gets no answer, and the server moves on.
    mov conn_fd(%rip), %rdi
    cmp $-1, %rdi
    je .Lrr_slow_msg
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, conn_fd(%rip)
.Lrr_slow_msg:
    call set_last_answer_neither
    lea msg_slow_visitor(%rip), %rsi
    call print_cstr
    call print_newline
    mov $2, %rax
.Lrr_done:
    pop %r15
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
# the connection is closed). A bare Accept calls this; Serve calls
# accept_visitor and read_request separately so it can fork between
# them.
accept_request:
    call accept_visitor
    test %rax, %rax
    jne .Lar_ret                  # 1 or 2: pass it through
    call read_request
.Lar_ret:
    ret

# serve_lock_acquire: take the route lock: an exclusive flock on
# <prog_dir>/.serve.lock, so only one route runs at a time (see
# COMMANDS.md). The lock is held from here until
# serve_lock_release, which the child calls when its route is
# done; the kernel releases it too when the child exits, even if
# the child dies mid-route. When the lock file cannot be opened,
# or the flock fails, the child carries on without the lock: the
# route's own Stores would fail in that directory too, so
# nothing can be corrupted through this server. serve_lock_fd
# holds the file handle, -1 when no lock is held.
serve_lock_acquire:
    push %rbx
    push %r12
    push %r13
    # Build path_buf = prog_dir + "/" + ".serve.lock".
    lea path_buf(%rip), %rdi
    lea prog_dir(%rip), %rsi
    mov prog_dir_len(%rip), %rdx
    call memcpy
    lea path_buf(%rip), %rax
    mov prog_dir_len(%rip), %rcx
    movb $'/', (%rax,%rcx,1)
    inc %rcx
    lea (%rax,%rcx,1), %rdi
    lea str_lock_name(%rip), %rsi
    mov $11, %rdx
    # memcpy uses rcx as its counter, so the offset in rcx must be
    # saved across the copy.
    push %rcx
    call memcpy
    pop %rcx
    lea path_buf(%rip), %rax
    add %rcx, %rax
    add $11, %rax
    movb $0, (%rax)
    # Open the lock file, creating it when it is not there.
    lea path_buf(%rip), %rdi
    mov $(O_RDWR+O_CREAT), %rsi
    mov $0644, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Llock_done                  # no lock file: carry on without it
    mov %rax, serve_lock_fd(%rip)
    mov %rax, %rdi
    mov $SYS_FLOCK, %rax
    mov $LOCK_EX, %rsi
    syscall
    cmp $0, %rax
    jge .Llock_done                 # locked
    # The flock failed: close the file and carry on without it.
    mov serve_lock_fd(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, serve_lock_fd(%rip)
.Llock_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# serve_lock_release: let the route lock go (see above). A child
# that exits without calling this still releases the lock: the
# kernel drops a flock when its file handle closes.
serve_lock_release:
    cmpq $-1, serve_lock_fd(%rip)
    je .Lunlock_done
    mov serve_lock_fd(%rip), %rdi
    mov $SYS_FLOCK, %rax
    mov $LOCK_UN, %rsi
    syscall
    mov serve_lock_fd(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, serve_lock_fd(%rip)
.Lunlock_done:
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
    mov cur_items(%rip), %rax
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

# ==================================================================
# Web client: Fetch and Post. Plain HTTP only; HTTPS comes later
# with TLS. Fetch GETs a URL, Post POSTs to one with a body. The
# answer's body becomes the working list, one line per item, exactly
# like Open on a text file (open_text_lines): the headers are read
# but not exposed, and no JSON parsing is done. The caps reuse the
# server limits: request size caps the whole answer, headers +
# body; request time caps the whole fetch, connect plus answer. A
# failure gives neither AND prints its message, and the working
# list is unchanged. This section does not touch the server path
# (Listen, Accept, Serve, Write, Close): it has its own buffers
# and helpers, and only reads the same Set limits.
# ==================================================================
    .section .bss
    .align 8
# The raw answer bytes, and where its headers end.
cli_buf:
    .skip REQ_BUF_SIZE
cli_len:
    .skip 8
cli_head_len:
    .skip 8
# cli_deadline: the second the whole fetch must finish by.
cli_deadline:
    .skip 8
cli_sock:
    .skip 8
# The parsed URL: the host, the port, the path, and whether the
# port was written in the URL (the Host header carries it then).
cli_host:
    .skip 256
cli_host_len:
    .skip 8
cli_port:
    .skip 8
cli_port_given:
    .skip 8
cli_path:
    .skip 4096
cli_path_len:
    .skip 8
# The host as four address bytes, for connect().
cli_ip:
    .skip 4
cli_addr:
    .skip 16
# The request being sent: the request line, the headers, the body.
cli_req_buf:
    .skip CLI_REQ_SIZE
cli_req_len:
    .skip 8
# The Post body, joined from the words after "with".
cli_body_buf:
    .skip CLI_BODY_SIZE
cli_body_len:
    .skip 8
# cli_poll: the pollfd used while connecting and reading.
cli_poll:
    .skip 8
# cli_probe: one byte, for peeking past an answer that exactly
# fills the cap.
cli_probe:
    .skip 8
# cli_soerr: the error a failed connect reports, and its length.
cli_soerr:
    .skip 4
cli_soerr_len:
    .skip 4
    .section .text

# cli_parse_url: split a URL into host, port, and path.
# In: rdi = URL pointer, rsi = URL length.
# Out: rax = 0 when it parsed (cli_host/cli_host_len, cli_port,
# cli_port_given, cli_path/cli_path_len are set), 1 when it is not
# an http URL, 2 when it is https (TLS is not built yet). The URL
# is http://host[:port][/path]: the port is 80 and the path is /
# when not said. A port that is not a whole number, or out of
# range, or an empty host, is not an http URL.
cli_parse_url:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = URL
    mov %rsi, %r13                # r13 = URL length
    # https:// first: that is a failure of its own (TLS is not
    # built yet), not a malformed URL.
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_https_prefix(%rip), %rdx
    mov $8, %rcx
    xor %r8, %r8
    call find_substr
    cmp $0, %rax
    je .Lcpu_https
    # http://, seven bytes, or it is not a URL we fetch.
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_http_prefix(%rip), %rdx
    mov $7, %rcx
    xor %r8, %r8
    call find_substr
    cmp $0, %rax
    jne .Lcpu_not_http
    # The rest is host[:port][/path].
    lea 7(%r12), %r14             # r14 = rest pointer
    sub $7, %r13                  # r13 = rest length
    # Find the first '/': the host and port come before it, the
    # path from it on. No '/' means the path is '/'.
    mov %r14, %rdi
    mov %r13, %rsi
    lea .Lcpu_slash(%rip), %rdx
    mov $1, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lcpu_no_slash
    mov %rax, %rbx                # rbx = position of '/'
    lea cli_path(%rip), %rdi
    lea (%r14,%rbx,1), %rsi
    mov %r13, %rdx
    sub %rbx, %rdx
    push %rbx
    push %r14
    call memcpy
    pop %r14
    pop %rbx
    mov %r13, %rax
    sub %rbx, %rax
    mov %rax, cli_path_len(%rip)
    jmp .Lcpu_have_hostport
.Lcpu_no_slash:
    lea cli_path(%rip), %rax
    movb $'/', (%rax)
    movq $1, cli_path_len(%rip)
    mov %r13, %rbx                # rbx = host and port length
.Lcpu_have_hostport:
    # The host and port are the rest before the '/'. Find ':'.
    mov %r14, %rdi
    mov %rbx, %rsi
    lea .Lcpu_colon(%rip), %rdx
    mov $1, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lcpu_no_port
    mov %rax, %rcx                # rcx = position of ':'
    # The port is the digits after the ':'.
    lea (%r14,%rcx,1), %rdi
    mov %rbx, %rsi
    sub %rcx, %rsi
    dec %rsi
    inc %rdi
    push %rcx
    push %rbx
    call atoi_word                # rax = port, rdx = 1 when whole
    pop %rbx
    pop %rcx
    test %rdx, %rdx
    je .Lcpu_not_http
    cmp $1, %rax
    jb .Lcpu_not_http
    cmp $65535, %rax
    ja .Lcpu_not_http
    mov %rax, cli_port(%rip)
    movq $1, cli_port_given(%rip)
    mov %rcx, %rbx                # rbx = host length now
    jmp .Lcpu_have_host
.Lcpu_no_port:
    movq $80, cli_port(%rip)
    movq $0, cli_port_given(%rip)
.Lcpu_have_host:
    # The host must not be empty.
    test %rbx, %rbx
    je .Lcpu_not_http
    cmp $255, %rbx
    ja .Lcpu_not_http
    lea cli_host(%rip), %rdi
    mov %r14, %rsi
    mov %rbx, %rdx
    call memcpy
    lea cli_host(%rip), %rax
    movb $0, (%rax,%rbx,1)
    mov %rbx, cli_host_len(%rip)
    xor %rax, %rax
    jmp .Lcpu_done
.Lcpu_https:
    mov $2, %rax
    jmp .Lcpu_done
.Lcpu_not_http:
    mov $1, %rax
.Lcpu_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .section .rodata
.Lcpu_slash:
    .ascii "/"
.Lcpu_colon:
    .ascii ":"
    .section .text

# cli_resolve_host: turn the host into four address bytes.
# In: none (reads cli_host/cli_host_len). Out: rax = 0 when it
# resolved (cli_ip holds the four bytes), 1 when the host is
# unknown. The seed has no DNS resolver (no libc, syscalls only),
# so only "localhost" (127.0.0.1) and a literal dotted quad
# resolve here; any other name is unknown.
cli_resolve_host:
    push %rbx
    push %r12
    push %r13
    push %r14
    # localhost is 127.0.0.1.
    cmpq $9, cli_host_len(%rip)
    jne .Lcrh_quad
    lea cli_host(%rip), %rdi
    mov $9, %rsi
    lea str_localhost(%rip), %rdx
    mov $9, %rcx
    call memeq_ci
    test %rax, %rax
    je .Lcrh_quad
    lea cli_ip(%rip), %rax
    movb $127, (%rax)
    movb $0, 1(%rax)
    movb $0, 2(%rax)
    movb $1, 3(%rax)
    xor %rax, %rax
    jmp .Lcrh_done
.Lcrh_quad:
    # A dotted quad: four decimal numbers 0-255, split by dots.
    lea cli_host(%rip), %r12      # r12 = host text
    mov cli_host_len(%rip), %r13  # r13 = host length
    xor %r14, %r14                # r14 = position
    xor %rbx, %rbx                # rbx = which number (0-3)
.Lcrh_num:
    cmp $4, %rbx
    jae .Lcrh_bad                 # a fifth number
    xor %rax, %rax                # rax = the number so far
    xor %rcx, %rcx                # rcx = digits read
.Lcrh_digit:
    cmp %r13, %r14
    jae .Lcrh_num_end
    movzbq (%r12,%r14,1), %rdx
    cmp $'0', %rdx
    jb .Lcrh_num_end
    cmp $'9', %rdx
    ja .Lcrh_num_end
    imul $10, %rax
    sub $'0', %rdx
    add %rdx, %rax
    inc %rcx
    inc %r14
    jmp .Lcrh_digit
.Lcrh_num_end:
    # At least one digit, at most 255.
    test %rcx, %rcx
    je .Lcrh_bad
    cmp $255, %rax
    ja .Lcrh_bad
    lea cli_ip(%rip), %rdx
    mov %al, (%rdx,%rbx,1)
    inc %rbx
    cmp %r13, %r14
    jae .Lcrh_end
    # A dot must follow, unless this was the last number.
    movzbq (%r12,%r14,1), %rdx
    cmp $'.', %rdx
    jne .Lcrh_bad
    inc %r14
    jmp .Lcrh_num
.Lcrh_end:
    cmp $4, %rbx
    jne .Lcrh_bad
    xor %rax, %rax
    jmp .Lcrh_done
.Lcrh_bad:
    mov $1, %rax
.Lcrh_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cli_connect: connect to the host. Out: rax = 0 when connected
# (cli_sock holds the socket), 1 when the host cannot be reached,
# 2 when the connect did not finish by the deadline. The socket
# is non-blocking while connecting, so the connect can be timed
# out with poll; it is put back to blocking once connected, and
# the read loop polls before every read.
cli_connect:
    push %rbx
    push %r12
    push %r13
    # socket(AF_INET, SOCK_STREAM, 0).
    mov $AF_INET, %rdi
    mov $SOCK_STREAM, %rsi
    xor %rdx, %rdx
    mov $SYS_SOCKET, %rax
    syscall
    cmp $0, %rax
    jl .Lcc_reach
    mov %rax, %rbx                # rbx = socket
    # Non-blocking, so the connect can be timed out with poll.
    mov %rbx, %rdi
    mov $F_SETFL, %rsi
    mov $O_NONBLOCK, %rdx
    mov $SYS_FCNTL, %rax
    syscall
    # Build the address: family 2, port in network order, the host.
    # (htons clobbers rcx, so the address is reloaded after it.)
    lea cli_addr(%rip), %rcx
    movw $AF_INET, (%rcx)
    lea cli_ip(%rip), %rax
    mov (%rax), %r12d             # r12d = the four address bytes
    mov %r12d, 4(%rcx)
    movq $0, 8(%rcx)
    mov cli_port(%rip), %rdi
    call htons
    lea cli_addr(%rip), %rcx
    mov %ax, 2(%rcx)
    mov %rbx, %rdi
    lea cli_addr(%rip), %rsi
    mov $16, %rdx
    mov $SYS_CONNECT, %rax
    syscall
    cmp $0, %rax
    je .Lcc_connected             # connected at once
    cmp $-EINPROGRESS, %rax
    jne .Lcc_close_reach          # another error: refused, no route
    # In progress: poll for writability until the deadline.
.Lcc_poll:
    call now_sec
    cmp cli_deadline(%rip), %rax
    jae .Lcc_close_timeout
    mov cli_deadline(%rip), %r13
    call now_sec
    sub %rax, %r13                # r13 = seconds left
    imul $1000, %r13
    cmp $5000, %r13
    jbe .Lcc_poll_set
    mov $5000, %r13
.Lcc_poll_set:
    lea cli_poll(%rip), %rax
    mov %rbx, %rcx                   # the socket, not cli_sock yet
    mov %ecx, (%rax)
    movw $POLLOUT, 4(%rax)
    movw $0, 6(%rax)
    lea cli_poll(%rip), %rdi
    mov $1, %rsi
    mov %r13, %rdx
    mov $SYS_POLL, %rax
    syscall
    cmp $0, %rax
    jl .Lcc_close_reach           # poll error
    je .Lcc_poll                  # nothing yet: poll again
    # Writable (or an error): ask the socket what happened.
    mov %rbx, %rdi
    mov $SOL_SOCKET, %rsi
    mov $SO_ERROR, %rdx
    lea cli_soerr(%rip), %r10
    lea cli_soerr_len(%rip), %r8
    movl $4, (%r8)
    mov $SYS_GETSOCKOPT, %rax
    syscall
    cmp $0, %rax
    jl .Lcc_close_reach
    cmpl $0, cli_soerr(%rip)
    jne .Lcc_close_reach
.Lcc_connected:
    # Back to blocking: the read loop polls before every read.
    mov %rbx, %rdi
    mov $F_SETFL, %rsi
    xor %rdx, %rdx
    mov $SYS_FCNTL, %rax
    syscall
    mov %rbx, cli_sock(%rip)
    xor %rax, %rax
    jmp .Lcc_done
.Lcc_close_timeout:
    mov %rbx, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    mov $2, %rax
    jmp .Lcc_done
.Lcc_close_reach:
    mov %rbx, %rdi
    mov $SYS_CLOSE, %rax
    syscall
.Lcc_reach:
    mov $1, %rax
.Lcc_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# cli_put: append bytes to the request buffer.
# In: rdi = source pointer, rsi = length. The caller keeps the
# request within CLI_REQ_SIZE: the method, the path, the host, and
# the headers are small, and the body is capped at CLI_BODY_SIZE.
cli_put:
    push %rbx
    push %r12
    mov %rdi, %r12                # r12 = source
    mov %rsi, %rbx                # rbx = length
    lea cli_req_buf(%rip), %rdi
    add cli_req_len(%rip), %rdi   # rdi = destination
    mov %r12, %rsi                # rsi = source
    mov %rbx, %rdx                # rdx = length
    call memcpy
    add %rbx, cli_req_len(%rip)
    pop %r12
    pop %rbx
    ret

# cli_put_cstr: append a null-terminated string to the request.
# In: rdi = pointer.
cli_put_cstr:
    push %rdi
    call strlen
    mov %rax, %rsi
    pop %rdi
    call cli_put
    ret

# cli_put_num: append a number as decimal text to the request.
# In: rdi = the number.
cli_put_num:
    lea num_buf(%rip), %rsi
    call int_to_str               # rax = pointer, rdx = length
    mov %rax, %rdi
    mov %rdx, %rsi
    call cli_put
    ret

# cli_send_request: build the request and send it.
# In: rdi = 1 when POST, 0 when GET. The Post body is in
# cli_body_buf/cli_body_len. Out: rax = 0 when it went out, 1 on
# error. The request is "METHOD path HTTP/1.1", a Host header (the
# port when the URL wrote one), Content-Type and Content-Length
# for a Post, "Connection: close", then the body.
cli_send_request:
    push %rbx
    push %r12
    mov %rdi, %r12                # r12 = 1 when POST
    movq $0, cli_req_len(%rip)
    test %r12, %r12
    je .Lcsr_get
    lea str_post_method(%rip), %rdi
    call cli_put_cstr
    jmp .Lcsr_path
.Lcsr_get:
    lea str_get(%rip), %rdi
    call cli_put_cstr
.Lcsr_path:
    lea cli_path(%rip), %rdi
    mov cli_path_len(%rip), %rsi
    call cli_put
    lea str_http_version(%rip), %rdi
    call cli_put_cstr
    lea cli_host(%rip), %rdi
    mov cli_host_len(%rip), %rsi
    call cli_put
    cmpq $0, cli_port_given(%rip)
    je .Lcsr_host_done
    lea str_colon(%rip), %rdi
    call cli_put_cstr
    mov cli_port(%rip), %rdi
    call cli_put_num
.Lcsr_host_done:
    test %r12, %r12
    je .Lcsr_close
    lea str_client_type(%rip), %rdi
    call cli_put_cstr
    mov cli_body_len(%rip), %rdi
    call cli_put_num
.Lcsr_close:
    lea str_client_close(%rip), %rdi
    call cli_put_cstr
    test %r12, %r12
    je .Lcsr_send
    lea cli_body_buf(%rip), %rdi
    mov cli_body_len(%rip), %rsi
    call cli_put
.Lcsr_send:
    mov cli_sock(%rip), %rdi
    lea cli_req_buf(%rip), %rsi
    mov cli_req_len(%rip), %rdx
    call write_all
    test %rax, %rax
    je .Lcsr_ok
    mov $1, %rax
    jmp .Lcsr_done
.Lcsr_ok:
    xor %rax, %rax
.Lcsr_done:
    pop %r12
    pop %rbx
    ret

# cli_headers_complete: have the answer's headers arrived? Out:
# rax = 1 when the blank line ending the headers is there
# (cli_head_len is set to just past it), 0 when not.
cli_headers_complete:
    lea cli_buf(%rip), %rdi
    mov cli_len(%rip), %rsi
    lea .Lch_crlf2(%rip), %rdx
    mov $4, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    jne .Lch_found4
    lea cli_buf(%rip), %rdi
    mov cli_len(%rip), %rsi
    lea .Lch_lf2(%rip), %rdx
    mov $2, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lch_no
    add $2, %rax
    mov %rax, cli_head_len(%rip)
    mov $1, %rax
    ret
.Lch_found4:
    add $4, %rax
    mov %rax, cli_head_len(%rip)
    mov $1, %rax
    ret
.Lch_no:
    xor %rax, %rax
    ret
    .section .rodata
.Lch_crlf2:
    .ascii "\r\n\r\n"
.Lch_lf2:
    .ascii "\n\n"
    .section .text

# cli_content_length: the body length the answer's headers
# promise. Out: rax = the promised length, or -1 when there is no
# Content-Length header, or it has no digits.
cli_content_length:
    push %rbx
    push %r12
    push %r13
    push %r14
    # Copy the headers into scratch2, lowercased, so the search is
    # case-insensitive. Only the first 8192 bytes are searched: the
    # headers that matter are near the top.
    mov cli_head_len(%rip), %rax
    cmp $SCRATCH_SIZE, %rax
    jbe .Lctl_len_ok
    mov $SCRATCH_SIZE, %rax
.Lctl_len_ok:
    mov %rax, %r14                # r14 = bytes to search
    lea cli_buf(%rip), %rsi
    lea scratch2(%rip), %rdi
    mov %rax, %rdx
    call memcpy
    lea scratch2(%rip), %rdi
    mov %r14, %rsi
    call str_lower
    xor %rbx, %rbx                # rbx = search start
.Lctl_search:
    lea scratch2(%rip), %rdi
    mov %r14, %rsi
    lea str_content_length_name(%rip), %rdx
    mov $14, %rcx
    mov %rbx, %r8
    call find_substr
    cmp $-1, %rax
    je .Lctl_none
    mov %rax, %r12                # r12 = position of the name
    # The byte after the name must be ':', and inside the headers.
    mov %r12, %rax
    add $14, %rax
    cmp %r14, %rax
    jae .Lctl_next
    lea scratch2(%rip), %rdx
    movzbq 14(%rdx,%r12,1), %rax
    cmp $':', %rax
    jne .Lctl_next
    # The value starts after the name and colon, in the original
    # (not lowercased) headers. Skip spaces and tabs, then digits.
    mov %r12, %rcx
    add $15, %rcx                 # rcx = offset of the value
.Lctl_skip:
    cmp cli_head_len(%rip), %rcx
    jae .Lctl_none
    lea cli_buf(%rip), %rax
    movzbq (%rax,%rcx,1), %rax
    cmp $' ', %rax
    je .Lctl_skip_next
    cmp $9, %rax
    je .Lctl_skip_next
    jmp .Lctl_digits
.Lctl_skip_next:
    inc %rcx
    jmp .Lctl_skip
.Lctl_digits:
    xor %rax, %rax                # rax = the promised length
    xor %rbx, %rbx                # rbx = digits read
.Lctl_digit_loop:
    cmp cli_head_len(%rip), %rcx
    jae .Lctl_have
    lea cli_buf(%rip), %rdx
    movzbq (%rdx,%rcx,1), %rdx
    cmp $'0', %rdx
    jb .Lctl_have
    cmp $'9', %rdx
    ja .Lctl_have
    imul $10, %rax
    sub $'0', %rdx
    add %rdx, %rax
    inc %rbx
    inc %rcx
    jmp .Lctl_digit_loop
.Lctl_have:
    test %rbx, %rbx
    je .Lctl_none                  # no digits: no promised length
    jmp .Lctl_done
.Lctl_next:
    mov %r12, %rbx
    inc %rbx
    jmp .Lctl_search
.Lctl_none:
    mov $-1, %rax
.Lctl_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cli_body_needed: how many more body bytes are wanted? The headers
# promise a length (Content-Length); the body so far is what arrived
# past the headers. Out: rax = bytes still wanted (0 when the body
# is complete, or when there is no body).
cli_body_needed:
    call cli_content_length       # rax = promised, or -1
    cmp $0, %rax
    jl .Lcb_none
    mov cli_len(%rip), %rdx
    sub cli_head_len(%rip), %rdx  # rdx = body so far
    sub %rdx, %rax                # rax = still wanted
    cmp $0, %rax
    jge .Lcb_done
    xor %rax, %rax
    jmp .Lcb_done
.Lcb_none:
    xor %rax, %rax
.Lcb_done:
    ret

# cli_read_response: read the answer into cli_buf.
# Out: rax = 0 when a response is there, 1 when it did not arrive
# by the deadline, 2 when it is over the request-size cap, 3 when
# the read itself failed. The read waits at most five seconds at a
# time, or the time left to the deadline when that is shorter, so
# a tight request-time limit really cuts the fetch off in time.
cli_read_response:
    push %rbx
    push %r12
    push %r13
    movq $0, cli_len(%rip)
    movq $0, cli_head_len(%rip)
.Lcr_loop:
    mov cli_len(%rip), %rax
    cmp lim_req_size(%rip), %rax
    jae .Lcr_buf_full             # full: over the cap, or exactly at it
    call now_sec
    cmp cli_deadline(%rip), %rax
    jae .Lcr_timeout
    mov cli_deadline(%rip), %rbx
    call now_sec
    sub %rax, %rbx                # rbx = seconds left
    imul $1000, %rbx
    cmp $5000, %rbx
    jbe .Lcr_poll_set
    mov $5000, %rbx
.Lcr_poll_set:
    lea cli_poll(%rip), %rax
    mov cli_sock(%rip), %rcx
    mov %ecx, (%rax)
    movw $POLLIN, 4(%rax)
    movw $0, 6(%rax)
    lea cli_poll(%rip), %rdi
    mov $1, %rsi
    mov %rbx, %rdx
    mov $SYS_POLL, %rax
    syscall
    cmp $0, %rax
    jg .Lcr_do_read                # bytes waiting: read them
    # The poll timed out, or errored: past the deadline the answer
    # was too slow; otherwise keep waiting for it.
    call now_sec
    cmp cli_deadline(%rip), %rax
    jae .Lcr_timeout
    jmp .Lcr_loop
.Lcr_do_read:
    mov cli_sock(%rip), %rdi
    lea cli_buf(%rip), %rax
    add cli_len(%rip), %rax
    mov %rax, %rsi
    mov lim_req_size(%rip), %rdx
    sub cli_len(%rip), %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    je .Lcr_have_response         # closed: take what arrived
    jl .Lcr_read_fail             # error: the answer broke
    add %rax, cli_len(%rip)
    call cli_headers_complete
    test %rax, %rax
    je .Lcr_loop                  # headers not yet complete
    call cli_body_needed
    test %rax, %rax
    je .Lcr_have_response
    jmp .Lcr_loop
.Lcr_buf_full:
    # The buffer is full, so the answer is at least the cap.
    # Headers alone filling it, or a body promise not all arrived,
    # means it is over the cap.
    call cli_headers_complete
    test %rax, %rax
    je .Lcr_too_big
    call cli_body_needed
    test %rax, %rax
    jne .Lcr_too_big
    # No Content-Length, or the promised body is all here: the
    # answer may be exactly at the cap. Poll briefly: a byte already
    # waiting means more answer than the cap allows.
    lea cli_poll(%rip), %rax
    mov cli_sock(%rip), %rcx
    mov %ecx, (%rax)
    movw $POLLIN, 4(%rax)
    movw $0, 6(%rax)
    lea cli_poll(%rip), %rdi
    mov $1, %rsi
    mov $100, %rdx
    mov $SYS_POLL, %rax
    syscall
    cmp $0, %rax
    jle .Lcr_have_response        # quiet: exactly at the cap
    mov cli_sock(%rip), %rdi
    lea cli_probe(%rip), %rsi
    mov $1, %rdx
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    jle .Lcr_have_response        # closed: exactly at the cap
    jmp .Lcr_too_big
.Lcr_too_big:
    mov $2, %rax
    jmp .Lcr_done
.Lcr_read_fail:
    mov $3, %rax
    jmp .Lcr_done
.Lcr_have_response:
    xor %rax, %rax
    jmp .Lcr_done
.Lcr_timeout:
    mov $1, %rax
.Lcr_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# cli_parse_status: the status code of the answer.
# Out: rax = the status (e.g. 200), or -1 when the answer has no
# status line. The status is the number after the first space of
# the first line.
cli_parse_status:
    push %rbx
    push %r12
    lea cli_buf(%rip), %rdi
    mov cli_head_len(%rip), %rsi
    lea .Lcs_space(%rip), %rdx
    mov $1, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lcs_bad
    mov %rax, %rbx                # rbx = position of the space
    xor %rax, %rax                # rax = the status so far
    xor %rcx, %rcx                # rcx = digits read
.Lcs_digit:
    mov %rbx, %rdx
    inc %rdx
    add %rcx, %rdx                # rdx = position of this byte
    cmp cli_head_len(%rip), %rdx
    jae .Lcs_have
    lea cli_buf(%rip), %rsi
    movzbq (%rsi,%rdx,1), %rsi
    cmp $'0', %rsi
    jb .Lcs_have
    cmp $'9', %rsi
    ja .Lcs_have
    imul $10, %rax
    sub $'0', %rsi
    add %rsi, %rax
    inc %rcx
    jmp .Lcs_digit
.Lcs_have:
    test %rcx, %rcx
    je .Lcs_bad
    jmp .Lcs_done
.Lcs_bad:
    mov $-1, %rax
.Lcs_done:
    pop %r12
    pop %rbx
    ret
    .section .rodata
.Lcs_space:
    .ascii " "
    .section .text

# http_fetch: fetch a URL. In: rdi = 1 when POST, 0 when GET;
# rsi = URL pointer, rdx = URL length. The Post body is in
# cli_body_buf/cli_body_len. Out: rax = 0 when the answer became
# the working list, 1 when it failed (neither is set and the
# message is printed, and the working list is unchanged).
http_fetch:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = 1 when POST
    mov %rsi, %r13                # r13 = URL pointer
    mov %rdx, %r14                # r14 = URL length
    mov %r12, %r15                # r15 = 1 when POST (kept across calls)
    movq $-1, cli_sock(%rip)      # no connection yet
    # Parse the URL.
    mov %r13, %rdi
    mov %r14, %rsi
    call cli_parse_url
    cmp $2, %rax
    je .Lhf_https
    cmp $1, %rax
    je .Lhf_bad_url
    # Resolve the host: a name that is not an IP or localhost is
    # unknown here (the seed has no DNS resolver).
    call cli_resolve_host
    test %rax, %rax
    jne .Lhf_no_host
    # The whole fetch gets the request-time limit.
    call now_sec
    add lim_req_time(%rip), %rax
    mov %rax, cli_deadline(%rip)
    # Connect.
    call cli_connect
    cmp $2, %rax
    je .Lhf_timeout
    cmp $1, %rax
    je .Lhf_reach
    # Send the request.
    mov %r15, %rdi
    call cli_send_request
    test %rax, %rax
    jne .Lhf_reach_close
    # Read the answer.
    call cli_read_response
    cmp $1, %rax
    je .Lhf_timeout_close
    cmp $2, %rax
    je .Lhf_too_big_close
    cmp $3, %rax
    je .Lhf_reach_close
    # The status must be 200.
    call cli_parse_status
    cmp $-1, %rax
    je .Lhf_no_answer_close
    mov %rax, %rbx                # rbx = status
    cmp $200, %rax
    jne .Lhf_not_200_close
    # The body is the bytes past the headers, cut short at the
    # length the headers promise when one is promised.
    mov cli_len(%rip), %rax
    sub cli_head_len(%rip), %rax  # rax = body bytes arrived
    mov %rax, %r12                # r12 = body length
    call cli_content_length
    cmp $0, %rax
    jl .Lhf_have_body
    cmp %r12, %rax
    jae .Lhf_have_body
    mov %rax, %r12                # cut short at the promised length
.Lhf_have_body:
    mov cli_sock(%rip), %rdi
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, cli_sock(%rip)
    # The answer must be valid UTF-8 text: a bad byte fails
    # cleanly (neither AND the message), the list unchanged.
    lea cli_buf(%rip), %rdi
    add cli_head_len(%rip), %rdi
    mov %r12, %rsi
    call valid_utf8
    test %rax, %rax
    jne .Lhf_body_ok
    call set_last_answer_neither
    lea msg_answer_not_text(%rip), %rsi
    call print_cstr
    call print_newline
    mov $1, %rax
    jmp .Lhf_done
.Lhf_body_ok:
    lea cli_buf(%rip), %rdi
    add cli_head_len(%rip), %rdi
    mov %r12, %rsi
    call open_text_lines
    xor %rax, %rax
    jmp .Lhf_done
.Lhf_bad_url:
    call set_last_answer_neither
    test %r15, %r15
    je .Lhf_bad_fetch
    lea msg_no_understand_post(%rip), %rsi
    call print_cstr
    jmp .Lhf_bad_rest
.Lhf_bad_fetch:
    lea msg_no_understand_fetch(%rip), %rsi
    call print_cstr
.Lhf_bad_rest:
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
    mov $1, %rax
    jmp .Lhf_done
.Lhf_https:
    call set_last_answer_neither
    test %r15, %r15
    je .Lhf_https_fetch
    lea msg_no_post_https(%rip), %rsi
    jmp .Lhf_https_url
.Lhf_https_fetch:
    lea msg_no_fetch_https(%rip), %rsi
.Lhf_https_url:
    call print_cstr
    mov %r13, %rsi
    mov %r14, %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Lhf_done
.Lhf_no_host:
    call set_last_answer_neither
    lea msg_no_host(%rip), %rsi
    call print_cstr
    lea cli_host(%rip), %rsi
    mov cli_host_len(%rip), %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Lhf_done
.Lhf_reach:
    call set_last_answer_neither
    lea msg_no_reach(%rip), %rsi
    call print_cstr
    lea cli_host(%rip), %rsi
    mov cli_host_len(%rip), %rdx
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Lhf_done
.Lhf_reach_close:
    mov cli_sock(%rip), %rdi
    cmp $-1, %rdi
    je .Lhf_reach
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, cli_sock(%rip)
    jmp .Lhf_reach
.Lhf_timeout_close:
    mov cli_sock(%rip), %rdi
    cmp $-1, %rdi
    je .Lhf_timeout
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, cli_sock(%rip)
.Lhf_timeout:
    call set_last_answer_neither
    lea msg_slow_answer(%rip), %rsi
    call print_cstr
    call print_newline
    mov $1, %rax
    jmp .Lhf_done
.Lhf_too_big_close:
    mov cli_sock(%rip), %rdi
    cmp $-1, %rdi
    je .Lhf_too_big
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, cli_sock(%rip)
.Lhf_too_big:
    call set_last_answer_neither
    lea msg_answer_too_big(%rip), %rsi
    call print_cstr
    call print_newline
    mov $1, %rax
    jmp .Lhf_done
.Lhf_no_answer_close:
    mov cli_sock(%rip), %rdi
    cmp $-1, %rdi
    je .Lhf_no_answer
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, cli_sock(%rip)
.Lhf_no_answer:
    call set_last_answer_neither
    lea msg_no_client_answer(%rip), %rsi
    call print_cstr
    call print_newline
    mov $1, %rax
    jmp .Lhf_done
.Lhf_not_200_close:
    mov cli_sock(%rip), %rdi
    cmp $-1, %rdi
    je .Lhf_not_200
    mov $SYS_CLOSE, %rax
    syscall
    movq $-1, cli_sock(%rip)
.Lhf_not_200:
    call set_last_answer_neither
    lea msg_answer_not_200(%rip), %rsi
    call print_cstr
    mov %rbx, %rdi
    lea num_buf(%rip), %rsi
    call int_to_str               # rax = pointer, rdx = length
    mov %rax, %rsi
    call print_str
    call print_newline
    mov $1, %rax
    jmp .Lhf_done
.Lhf_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

cmd_fetch_fn:
    # Fetch a page: GET the URL, and its body becomes the working
    # list, one line per item, like Open on a text file. The URL is
    # the first rest word, and must start with http://: plain HTTP
    # only, HTTPS comes later with TLS. No URL is a failure.
    cmpq $0, d_nwords(%rip)
    je .Lfetch_no_url
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rsi                # rsi = URL pointer
    lea d_words_len(%rip), %rax
    mov (%rax), %rdx                # rdx = URL length
    xor %rdi, %rdi                  # rdi = 0: GET
    call http_fetch
    ret
.Lfetch_no_url:
    call set_last_answer_neither
    lea msg_no_understand_fetch(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
    ret

cmd_post_fn:
    # Post to a URL with a body: the word "with" marks the form, as
    # with Join. The body is the words after "with", joined with
    # single spaces; a quoted body sends the text inside the quotes.
    # No "with", or "with" last, sends an empty body. The answer
    # becomes the working list the same way as Fetch.
    cmpq $0, d_nwords(%rip)
    je .Lpost_no_url
    push %rbx
    push %r12
    push %r13
    # Find "with" among the rest words, ignoring case.
    xor %rbx, %rbx                  # rbx = word index
.Lpost_find_with:
    cmp d_nwords(%rip), %rbx
    jae .Lpost_no_with
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea str_with(%rip), %rdx
    mov $4, %rcx
    call memeq_ci
    test %rax, %rax
    jne .Lpost_found_with
    inc %rbx
    jmp .Lpost_find_with
.Lpost_found_with:
    mov %rbx, %r12                  # r12 = index of "with"
    # Join the words after "with" with single spaces, into
    # cli_body_buf. "with" last means an empty body.
    mov d_nwords(%rip), %rax
    dec %rax
    cmp %r12, %rax
    je .Lpost_empty_body
    lea cli_body_buf(%rip), %r13    # r13 = write cursor
    mov %r12, %rbx
    inc %rbx                        # rbx = first body word
.Lpost_join:
    cmp d_nwords(%rip), %rbx
    jae .Lpost_body_joined
    # A space before every word but the first.
    mov %r12, %rax
    inc %rax
    cmp %rbx, %rax
    je .Lpost_no_space
    movb $' ', (%r13)
    inc %r13
.Lpost_no_space:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rsi        # rsi = word pointer
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rdx        # rdx = word length
    mov %r13, %rdi                 # rdi = destination
    push %rbx
    push %r12
    push %r13
    call memcpy
    pop %r13
    pop %r12
    pop %rbx
    add %rdx, %r13
    inc %rbx
    jmp .Lpost_join
.Lpost_body_joined:
    # The body length is the cursor minus the buffer start.
    lea cli_body_buf(%rip), %rax
    mov %r13, %rdx
    sub %rax, %rdx
    mov %rdx, cli_body_len(%rip)
    # A quoted body sends the text inside the quotes.
    cmp $2, %rdx
    jb .Lpost_unquote_done
    lea cli_body_buf(%rip), %rax
    cmpb $'"', (%rax)
    jne .Lpost_unquote_done
    lea cli_body_buf(%rip), %rax
    mov %rdx, %rcx
    dec %rcx
    cmpb $'"', (%rax,%rcx,1)
    jne .Lpost_unquote_done
    # Strip the quotes: move the inside left by one, drop the last.
    lea cli_body_buf(%rip), %rdi
    lea 1(%rdi), %rsi
    mov %rcx, %rdx
    dec %rdx
    call memcpy
    mov %rdx, cli_body_len(%rip)
.Lpost_unquote_done:
    jmp .Lpost_call
.Lpost_no_with:
.Lpost_empty_body:
    movq $0, cli_body_len(%rip)
.Lpost_call:
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rsi                # rsi = URL pointer
    lea d_words_len(%rip), %rax
    mov (%rax), %rdx                # rdx = URL length
    mov $1, %rdi                    # rdi = 1: POST
    call http_fetch
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lpost_no_url:
    call set_last_answer_neither
    lea msg_no_understand_post(%rip), %rsi
    call print_cstr
    lea d_rest(%rip), %rsi
    call print_cstr
    call print_newline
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
    # Save the name as opened (with ".t") for a failure message:
    # the read below reuses r12 for the byte count.
    push %r12
    push %r13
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
    # The file must be valid UTF-8 text: a bad byte fails cleanly
    # (neither AND the message), and nothing runs.
    mov %rbx, %rdi
    mov %r12, %rsi
    call valid_utf8
    test %rax, %rax
    jne .Lrt_utf8_ok
    call set_last_answer_neither
    lea msg_no_understand_file(%rip), %rsi
    call print_cstr
    mov 8(%rsp), %rsi            # the saved name pointer
    mov (%rsp), %rdx             # the saved name length
    call print_str
    call print_newline
    jmp .Lrt_done
.Lrt_utf8_ok:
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
    pop %r13                      # the saved name length
    pop %r12                      # the saved name pointer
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
    lea cmd_buf(%rip), %rdi
    lea str_is(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lask_is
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
    mov cur_items(%rip), %rax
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
    # The last answer becomes the date text, so Take answer takes
    # the date, not whatever the last answer was before. Build
    # "YYYY-MM-DD" in scratch1 (value_new_word copies the text).
    lea scratch1(%rip), %r8        # r8 = date text buffer
    mov date_year(%rip), %rax
    xor %rdx, %rdx
    mov $1000, %rcx
    div %rcx                      # rax = thousands, rdx = rest
    add $'0', %rax
    movb %al, (%r8)
    mov %rdx, %rax
    xor %rdx, %rdx
    mov $100, %rcx
    div %rcx                      # rax = hundreds, rdx = rest
    add $'0', %rax
    movb %al, 1(%r8)
    mov %rdx, %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx                      # rax = tens, rdx = ones
    add $'0', %rax
    movb %al, 2(%r8)
    add $'0', %rdx
    movb %dl, 3(%r8)
    movb $'-', 4(%r8)
    mov date_month(%rip), %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    add $'0', %rax
    movb %al, 5(%r8)
    add $'0', %rdx
    movb %dl, 6(%r8)
    movb $'-', 7(%r8)
    mov date_day(%rip), %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    add $'0', %rax
    movb %al, 8(%r8)
    add $'0', %rdx
    movb %dl, 9(%r8)
    lea scratch1(%rip), %rdi
    mov $10, %rsi
    lea hist_word(%rip), %rdx
    call set_last_answer_text
    jmp .Lask_done
.Lask_year:
    call ask_date
    test %rax, %rax
    je .Lask_neither
    mov date_year(%rip), %rdi
    call print_int
    call print_newline
    mov date_year(%rip), %rdi
    call set_last_answer_int
    jmp .Lask_done
.Lask_month:
    call ask_date
    test %rax, %rax
    je .Lask_neither
    mov date_month(%rip), %rdi
    call print_int
    call print_newline
    mov date_month(%rip), %rdi
    call set_last_answer_int
    jmp .Lask_done
.Lask_day:
    call ask_date
    test %rax, %rax
    je .Lask_neither
    mov date_day(%rip), %rdi
    call print_int
    call print_newline
    mov date_day(%rip), %rdi
    call set_last_answer_int
    jmp .Lask_done
.Lask_neither:
    call set_last_answer_neither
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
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

# ask_show_matches_plain: print the items that contain any found
# word, on plain forms, as a list. Only Find uses this, so what
# Find shows agrees with what it kept.
ask_show_matches_plain:
    push %rbx
    push %r14
    mov $'[', %rdi
    call print_char
    mov cur_count(%rip), %rbx
    xor %r14, %r14                # r14 = index
    xor %rcx, %rcx                # rcx = printed so far (for separators)
.Lasmp_loop:
    cmp %rbx, %r14
    jae .Lasmp_close
    mov cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    push %rbx
    push %rcx
    push %r14
    call ask_item_matches_plain
    pop %r14
    pop %rcx
    pop %rbx
    test %rax, %rax
    je .Lasmp_next
    test %rcx, %rcx
    je .Lasmp_no_sep
    mov $',', %rdi
    call print_char
    mov $' ', %rdi
    call print_char
.Lasmp_no_sep:
    mov cur_items(%rip), %rax
    mov (%rax,%r14,8), %rdi
    call show_value
    inc %rcx
.Lasmp_next:
    inc %r14
    jmp .Lasmp_loop
.Lasmp_close:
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

# ask_item_matches_plain: does this value contain any found word,
# on plain forms? Only Find uses this.
# In: rdi = value. Out: rax = 1/0.
ask_item_matches_plain:
    push %rbx
    push %r12
    mov %rdi, %r12
    mov d_nfound(%rip), %rbx
    xor %rcx, %rcx
.Laimp_loop:
    cmp %rbx, %rcx
    jae .Laimp_no
    lea d_found_ptr(%rip), %rax
    mov (%rax,%rcx,8), %rsi
    lea d_found_len(%rip), %rax
    mov (%rax,%rcx,8), %rdx
    mov %r12, %rdi
    push %rbx
    push %rcx
    push %r12
    call value_has_word_plain
    pop %r12
    pop %rcx
    pop %rbx
    test %rax, %rax
    jne .Laimp_yes
    inc %rcx
    jmp .Laimp_loop
.Laimp_no:
    xor %rax, %rax
    pop %r12
    pop %rbx
    ret
.Laimp_yes:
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
    mov (%rax), %rax
    mov V_MADE(%rax), %rdi
    # Local time: shift the made time by the timezone offset from
    # /etc/localtime, so the date is the local date, not UTC.
    # This matches the Python interpreter, which dates a value
    # with datetime.now() (the system local time).
    push %rdi
    call local_offset
    pop %rdi
    add %rax, %rdi
    # A made time before the epoch with a negative offset would go
    # below zero; clamp it, since civil_from_days needs a
    # non-negative day count.
    test %rdi, %rdi
    jns .Lad_nonneg
    xor %rdi, %rdi
.Lad_nonneg:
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
    # A comparison question has a comparison character (>, <, =, !).
    # An arithmetic question has an arithmetic operator (+,-,*,/,%)
    # between two decimal numbers. Either way, the work is done by
    # the decimal routines in the Decimals section above: exact
    # decimal arithmetic, 17 significant digits, round-half-even.
    mov %rdi, %r12
    mov %rsi, %r13
    xor %rbx, %rbx
.LZam_scan_cmp:
    cmp %r13, %rbx
    jae .LZam_cmp_done
    movzbq (%r12,%rbx,1), %rax
    cmp $'>', %rax
    je .LZam_found_cmp
    cmp $'<', %rax
    je .LZam_found_cmp
    cmp $'=', %rax
    je .LZam_found_cmp
    cmp $'!', %rax
    je .LZam_found_cmp
    inc %rbx
    jmp .LZam_scan_cmp
.LZam_found_cmp:
    movzbq (%r12,%rbx,1), %rax
    mov %rbx, %r14                # r14 = comparison position
    cmp $'>', %rax
    je .LZam_cmp_gt
    cmp $'<', %rax
    je .LZam_cmp_lt
    cmp $'=', %rax
    je .LZam_cmp_eq
    # '!' is only a comparison as "!=", never alone.
    movzbq 1(%r12,%rbx,1), %rax
    cmp $'=', %rax
    jne .LZam_no_understand
    mov $10, %r15                 # r15 = the comparison code (!=)
    jmp .LZam_cmp_have_op
.LZam_cmp_gt:
    movzbq 1(%r12,%rbx,1), %rax
    cmp $'=', %rax
    je .LZam_cmp_ge
    mov $5, %r15                  # >
    jmp .LZam_cmp_have_op
.LZam_cmp_lt:
    movzbq 1(%r12,%rbx,1), %rax
    cmp $'=', %rax
    je .LZam_cmp_le
    mov $6, %r15                  # <
    jmp .LZam_cmp_have_op
.LZam_cmp_eq:
    movzbq 1(%r12,%rbx,1), %rax
    cmp $'=', %rax
    je .LZam_cmp_eq2
    mov $9, %r15                  # = (a single = compares)
    jmp .LZam_cmp_have_op
.LZam_cmp_eq2:
    mov $9, %r15                  # ==
    jmp .LZam_cmp_have_op
.LZam_cmp_ge:
    mov $7, %r15                  # >=
    jmp .LZam_cmp_have_op
.LZam_cmp_le:
    mov $8, %r15                  # <=
.LZam_cmp_have_op:
    # Compare codes: 5 >, 6 <, 7 >=, 8 <=, 9 ==/=, 10 !=.
    # Left: text[0..r14), right: text[r14+1..end) or [r14+2..end)
    # for a two-character operator. Each side is a number, or one
    # arithmetic step, evaluated by dec_eval_side.
.LZam_cmp_right:
    cmp $5, %r15
    je .LZam_cmp_right1
    cmp $6, %r15
    je .LZam_cmp_right1
    cmp $9, %r15
    je .LZam_cmp_right1
    mov $2, %rcx
    jmp .LZam_cmp_right2
.LZam_cmp_right1:
    mov $1, %rcx
.LZam_cmp_right2:
    mov %r12, %rdi
    mov %r14, %rsi
    push %rcx
    push %r15
    call trim
    mov %rax, %rdi
    mov %rdx, %rsi
    call dec_eval_side
    pop %r15
    pop %rcx
    test %rax, %rax
    je .LZam_no_understand
    mov dec_r_dig(%rip), %rax
    mov %rax, dec_a_dig(%rip)
    mov dec_r_exp(%rip), %rax
    mov %rax, dec_a_exp(%rip)
    mov dec_r_sign(%rip), %rax
    mov %rax, dec_a_sign(%rip)
    # Save the left result: evaluating the right side below
    # overwrites dec_a_* and dec_b_* with its own operands.
    mov dec_r_dig(%rip), %rax
    mov %rax, dec_s_dig(%rip)
    mov dec_r_exp(%rip), %rax
    mov %rax, dec_s_exp(%rip)
    mov dec_r_sign(%rip), %rax
    mov %rax, dec_s_sign(%rip)
    lea (%r12,%r14,1), %rax
    add %rcx, %rax
    mov %rax, %rdi
    mov %r13, %rsi
    sub %r14, %rsi
    sub %rcx, %rsi
    push %rcx
    push %r15
    call trim
    mov %rax, %rdi
    mov %rdx, %rsi
    call dec_eval_side
    pop %r15
    pop %rcx
    test %rax, %rax
    je .LZam_no_understand
    mov dec_r_dig(%rip), %rax
    mov %rax, dec_b_dig(%rip)
    mov dec_r_exp(%rip), %rax
    mov %rax, dec_b_exp(%rip)
    mov dec_r_sign(%rip), %rax
    mov %rax, dec_b_sign(%rip)
    # Restore the left side, saved before the right evaluation.
    mov dec_s_dig(%rip), %rax
    mov %rax, dec_a_dig(%rip)
    mov dec_s_exp(%rip), %rax
    mov %rax, dec_a_exp(%rip)
    mov dec_s_sign(%rip), %rax
    mov %rax, dec_a_sign(%rip)
    call dec_cmp
    # rax = 1 (A > B), -1 (A < B), or 0 (equal).
    cmp $5, %r15
    je .LZam_print_cmp_gt
    cmp $6, %r15
    je .LZam_print_cmp_lt
    cmp $7, %r15
    je .LZam_print_cmp_ge
    cmp $8, %r15
    je .LZam_print_cmp_le
    cmp $9, %r15
    je .LZam_print_cmp_eq
    # !=
    test %rax, %rax
    jne .LZam_print_true
    jmp .LZam_print_false
.LZam_print_cmp_gt:
    cmp $0, %rax
    jg .LZam_print_true
    jmp .LZam_print_false
.LZam_print_cmp_lt:
    cmp $0, %rax
    jl .LZam_print_true
    jmp .LZam_print_false
.LZam_print_cmp_ge:
    cmp $0, %rax
    jge .LZam_print_true
    jmp .LZam_print_false
.LZam_print_cmp_le:
    cmp $0, %rax
    jle .LZam_print_true
    jmp .LZam_print_false
.LZam_print_cmp_eq:
    test %rax, %rax
    je .LZam_print_true
    jmp .LZam_print_false
.LZam_cmp_done:
    # No comparison character: an arithmetic question.
    # dec_eval_side handles a number, or one arithmetic step.
    mov %r12, %rdi
    mov %r13, %rsi
    call trim
    mov %rax, %rdi
    mov %rdx, %rsi
    call dec_eval_side
    test %rax, %rax
    je .LZam_no_understand
    # A plain number is not a question: "5=?" needs an operator.
    # dec_eval_side cannot tell the two apart, so scan again for
    # an arithmetic operator anywhere in the text.
    xor %rbx, %rbx
.LZam_arith_scan:
    cmp %r13, %rbx
    jae .LZam_no_understand
    movzbq (%r12,%rbx,1), %rax
    cmp $'+', %rax
    je .LZam_have_arith
    cmp $'-', %rax
    je .LZam_have_arith
    cmp $'*', %rax
    je .LZam_have_arith
    cmp $'/', %rax
    je .LZam_have_arith
    cmp $'%', %rax
    je .LZam_have_arith
    inc %rbx
    jmp .LZam_arith_scan
.LZam_have_arith:
    call dec_format
    mov %rax, %rsi
    mov %rdx, %r14
    push %r14
    call print_str
    call print_newline
    pop %r14
    # The last answer: a whole number that fits becomes an integer;
    # otherwise the answer is kept as its printed text.
    call dec_whole_to_int
    test %rdx, %rdx
    je .LZam_text_answer
    mov %rax, %rdi
    call set_last_answer_int
    jmp .LZam_done
.LZam_text_answer:
    lea dec_fmt_buf(%rip), %rdi
    mov %r14, %rsi
    lea hist_number(%rip), %rdx
    call set_last_answer_text
.LZam_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.LZam_no_understand:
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
    jmp .LZam_done
.LZam_print_true:
    lea str_true(%rip), %rsi
    call print_cstr
    call print_newline
    # The answer is also the last answer, so Take answer can use it.
    lea str_true(%rip), %rdi
    mov $4, %rsi
    lea hist_logic(%rip), %rdx
    call value_new_word
    mov %rax, last_ans(%rip)
    jmp .LZam_done
.LZam_print_false:
    lea str_false(%rip), %rsi
    call print_cstr
    call print_newline
    lea str_false(%rip), %rdi
    mov $5, %rsi
    lea hist_logic(%rip), %rdx
    call value_new_word
    mov %rax, last_ans(%rip)
    jmp .LZam_done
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

# Decimals — exact decimal arithmetic (Dec 9, 2026).
#
# PRECISION MODEL: every arithmetic or comparison question works in
# exact decimal arithmetic, 17 significant digits, round-half-even.
# A literal is rounded to 17 significant digits when it is read;
# each operation rounds its result to 17 significant digits. A
# value that comes out whole prints as an integer; a terminating
# decimal prints exactly, with no trailing zeros; a value that
# cannot be written exactly prints its correctly rounded 17-digit
# form, so 10/3 is 3.3333333333333333 and 1/7 is
# 0.14285714285714286. The Python interpreter does the same
# arithmetic with its decimal module, so both answer byte-for-byte
# the same. Division or modulo by zero gives 0, as before. Modulo
# is the exact truncated remainder (the dividend's sign).
#
# A decimal value is three globals: dig (the significand, an
# unsigned 64-bit integer, 0..10^17-1), exp (the base-10 exponent,
# so the value is sign * dig * 10^exp), and sign (0 positive, 1
# negative). Normal form: dig == 0 means the value is zero (exp 0,
# sign 0); otherwise dig < 10^17 and dig % 10 != 0. Operands live
# in dec_a_* and dec_b_*, results in dec_r_*. The 128-bit window
# (dec_w1_*, dec_w2_*) holds up to 34 decimal digits for adding,
# subtracting, multiplying, and dividing; dec_ew is the window's
# exponent, dec_sticky says digits were dropped below it.
# Exponents stay within about +/-17000 (a program line holds at
# most 8192 bytes), so a printed number is at most about 16400
# characters, inside the 32768-byte format buffer.
#
# Register rule for these routines: they use only caller-saved
# registers (rax, rcx, rdx, rsi, rdi, r8-r11) themselves, and
# preserve the callee-saved ones (rbx, r12-r15) by pushing them.
# A routine that calls another decimal routine may therefore keep
# values in rbx and r12-r15 across the call.

    .section .bss
    .align 8
dec_a_dig:
    .skip 8
dec_a_exp:
    .skip 8
dec_a_sign:
    .skip 8
dec_b_dig:
    .skip 8
dec_b_exp:
    .skip 8
dec_b_sign:
    .skip 8
# dec_s_*: the saved left side of a comparison. dec_eval_side uses
# dec_a_* and dec_b_* as its own working storage, so evaluating the
# right side would overwrite the left side's operands; the left
# result waits here until both sides are evaluated.
dec_s_dig:
    .skip 8
dec_s_exp:
    .skip 8
dec_s_sign:
    .skip 8
dec_r_dig:
    .skip 8
dec_r_exp:
    .skip 8
dec_r_sign:
    .skip 8
dec_w1_lo:
    .skip 8
dec_w1_hi:
    .skip 8
dec_w2_lo:
    .skip 8
dec_w2_hi:
    .skip 8
dec_wt_lo:
    .skip 8
dec_wt_hi:
    .skip 8
dec_ew:
    .skip 8
dec_sticky:
    .skip 8
dec_dig_buf:
    .skip 32
dec_fmt_buf:
    .skip 32768
    .section .rodata
    .align 8
dec_c_1e16:
    .quad 10000000000000000
dec_c_1e17:
    .quad 100000000000000000
    .section .text

# dec_digits64: how many decimal digits does a number have?
# In: rax = the number (0..2^64-1). Out: rax = the digit count (1 for 0).
dec_digits64:
    xor %rcx, %rcx
.LZdd_loop:
    inc %rcx
    cmp $10, %rax
    jb .LZdd_done
    xor %rdx, %rdx
    mov $10, %r8
    div %r8
    jmp .LZdd_loop
.LZdd_done:
    mov %rcx, %rax
    ret

# dec_pow10_64: 10 to a power. In: rax = k (0..19). Out: rax = 10^k.
dec_pow10_64:
    mov $1, %rcx
    test %rax, %rax
    je .LZdp10_done
.LZdp10_loop:
    imul $10, %rcx
    dec %rax
    jne .LZdp10_loop
.LZdp10_done:
    mov %rcx, %rax
    ret

# dec_parse_num: parse a decimal literal.
# In: rdi = pointer, rsi = length.
# Out: rax = the significand (0..10^17-1), rdx = the exponent,
# rcx = 0 when it parsed, -1 when it did not. A literal with more
# than 17 significant digits is rounded to 17, half-even, the way
# the Python interpreter rounds it when it reads it. "1." and
# ".5" do not parse, matching Python: a number needs digits on
# both sides of the point, or no point at all.
dec_parse_num:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = text
    mov %rsi, %r13                # r13 = length
    test %r13, %r13
    je .LZdpn_bad
    cmpb $'.', (%r12)
    je .LZdpn_bad                  # a leading point: ".5" is not a number
    xor %rbx, %rbx                # rbx = position
    xor %r14, %r14                # r14 = has a point? 0/1
    xor %r15, %r15                # r15 = digits after the point
    xor %r8, %r8                  # r8 = significant digit count
    xor %r9, %r9                  # r9 = significand
    mov $-1, %r10                 # r10 = 18th digit (-1 = none yet)
    xor %r11, %r11                # r11 = sticky (a later digit nonzero)
.LZdpn_loop:
    cmp %r13, %rbx
    jae .LZdpn_end
    movzbq (%r12,%rbx,1), %rax
    cmp $'.', %rax
    je .LZdpn_dot
    cmp $'0', %rax
    jb .LZdpn_bad
    cmp $'9', %rax
    ja .LZdpn_bad
    # A digit. Count it when it is after the point.
    test %r14, %r14
    je .LZdpn_int_digit
    inc %r15
.LZdpn_int_digit:
    sub $'0', %rax
    # A leading zero is not significant.
    test %r8, %r8
    jne .LZdpn_sig
    test %rax, %rax
    je .LZdpn_next
.LZdpn_sig:
    inc %r8
    cmp $17, %r8
    ja .LZdpn_beyond
    # One of the first 17 significant digits.
    imul $10, %r9
    add %rax, %r9
    jmp .LZdpn_next
.LZdpn_beyond:
    cmp $18, %r8
    jne .LZdpn_sticky
    mov %rax, %r10               # the 18th digit
    jmp .LZdpn_next
.LZdpn_sticky:
    test %rax, %rax
    je .LZdpn_next
    mov $1, %r11
.LZdpn_next:
    inc %rbx
    jmp .LZdpn_loop
.LZdpn_dot:
    test %r14, %r14
    jne .LZdpn_bad                # a second point
    mov $1, %r14
    inc %rbx
    jmp .LZdpn_loop
.LZdpn_end:
    # A point needs digits after it: "1." is not a number.
    test %r14, %r14
    je .LZdpn_no_frac
    test %r15, %r15
    je .LZdpn_bad
.LZdpn_no_frac:
    # No significant digits: the value is zero.
    test %r8, %r8
    je .LZdpn_zero
    # The exponent: -frac, plus the digits rounded away.
    mov %r15, %rdx
    neg %rdx                     # rdx = -frac
    cmp $17, %r8
    jbe .LZdpn_exp_done
    mov %r8, %rax
    sub $17, %rax
    add %rax, %rdx               # rdx = -frac + (sig - 17)
    # Round the significand: up when the 18th digit is over 5,
    # or 5 with something after it, or 5 with an odd significand.
    cmp $5, %r10
    ja .LZdpn_up
    jb .LZdpn_exp_done
    test %r11, %r11
    jne .LZdpn_up
    test $1, %r9
    je .LZdpn_exp_done
.LZdpn_up:
    inc %r9
    cmp dec_c_1e17(%rip), %r9
    jne .LZdpn_exp_done
    mov dec_c_1e16(%rip), %r9
    inc %rdx
.LZdpn_exp_done:
    mov %r9, %rax                # rax = the significand
    call dec_strip_zeros         # rax, rdx in/out
    xor %rcx, %rcx               # parsed
    jmp .LZdpn_ret
.LZdpn_zero:
    xor %rax, %rax
    xor %rdx, %rdx
    xor %rcx, %rcx
    jmp .LZdpn_ret
.LZdpn_bad:
    mov $-1, %rcx
    xor %rax, %rax
    xor %rdx, %rdx
.LZdpn_ret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# dec_strip_zeros: drop trailing zeros from a significand.
# In: rax = the significand, rdx = the exponent.
# Out: rax, rdx, the same value with no trailing zero (0 gives 0, 0).
dec_strip_zeros:
    test %rax, %rax
    je .LZdsz_zero
    mov %rdx, %r8
.LZdsz_loop:
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx                     # rax = D/10, rdx = D%10
    test %rdx, %rdx
    jne .LZdsz_done
    inc %r8
    jmp .LZdsz_loop
.LZdsz_done:
    imul $10, %rax
    add %rdx, %rax
    mov %r8, %rdx
    ret
.LZdsz_zero:
    xor %rdx, %rdx
    ret

# dec_round17: round a significand to 17 digits, half-even.
# In: rax = the significand (under 10^19), rdx = the exponent,
# rcx = sticky (1 when digits below the kept ones are nonzero).
# Out: rax, rdx, the rounded value, trailing zeros stripped.
dec_round17:
    push %rbx
    push %r12
    push %r13
    mov %rcx, %r12                # r12 = sticky
    mov %rdx, %r13                # r13 = exponent
.LZdr_loop:
    push %rax
    call dec_digits64
    mov %rax, %rcx
    pop %rax
    cmp $18, %rcx
    jbe .LZdr_round18
    # Over 18 digits: drop the last one, folding it into sticky.
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    test %rdx, %rdx
    je .LZdr_nostick
    mov $1, %r12
.LZdr_nostick:
    inc %r13
    jmp .LZdr_loop
.LZdr_round18:
    cmp $17, %rcx
    jbe .LZdr_finish
    # 18 digits: the last digit is the guard.
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx                      # rax = 17 digits, rdx = guard
    cmp $5, %rdx
    ja .LZdr_up
    jb .LZdr_keep
    test %r12, %r12
    jne .LZdr_up
    test $1, %rax
    jne .LZdr_up
    jmp .LZdr_keep
.LZdr_up:
    inc %rax
    cmp dec_c_1e17(%rip), %rax
    jne .LZdr_keep
    mov dec_c_1e16(%rip), %rax
    inc %r13
.LZdr_keep:
    inc %r13
.LZdr_finish:
    mov %r13, %rdx
    call dec_strip_zeros
    pop %r13
    pop %r12
    pop %rbx
    ret

# dec_w_set64: set a 128-bit window to a 64-bit value.
# In: rdi = the window's low half, rsi = the value.
dec_w_set64:
    mov %rsi, (%rdi)
    movq $0, 8(%rdi)
    ret

# dec_w_mul10: multiply a 128-bit window by 10. In: rdi = the window.
dec_w_mul10:
    mov (%rdi), %rax
    mov $10, %rcx
    mul %rcx                      # rdx:rax = lo * 10
    mov %rax, (%rdi)
    mov %rdx, %rcx
    mov 8(%rdi), %rax
    imul $10, %rax
    add %rcx, %rax
    mov %rax, 8(%rdi)
    ret

# dec_w_div10: divide a 128-bit window by 10. In: rdi = the window.
# Out: rax = the remainder (0-9).
dec_w_div10:
    mov 8(%rdi), %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx                      # rax = hi/10, rdx = hi%10
    mov %rax, 8(%rdi)
    mov %rdx, %r8
    mov (%rdi), %rax
    mov %r8, %rdx
    div %rcx                      # rax = quotient, rdx = remainder
    mov %rax, (%rdi)
    mov %rdx, %rax
    ret

# dec_w_div_pow10: divide a 128-bit window by 10^k.
# In: rdi = the window, rsi = k. Any dropped nonzero digit sets
# dec_sticky (the caller clears it first).
dec_w_div_pow10:
    push %rbx
    push %r12
    mov %rdi, %r12
    mov %rsi, %rbx
.LZdwp_loop:
    test %rbx, %rbx
    je .LZdwp_done
    push %rbx
    mov %r12, %rdi
    call dec_w_div10
    pop %rbx
    test %rax, %rax
    je .LZdwp_nostick
    movq $1, dec_sticky(%rip)
.LZdwp_nostick:
    dec %rbx
    jmp .LZdwp_loop
.LZdwp_done:
    pop %r12
    pop %rbx
    ret

# dec_w_digits: how many decimal digits does a 128-bit window hold?
# In: rdi = the window. Out: rax = the digit count (0 for zero).
# The window is unchanged (the counting runs on a scratch copy).
dec_w_digits:
    push %rbx
    push %r12
    mov %rdi, %r12
    mov (%r12), %rax
    mov %rax, dec_wt_lo(%rip)
    mov 8(%r12), %rax
    mov %rax, dec_wt_hi(%rip)
    xor %rbx, %rbx
.LZdwd_loop:
    cmpq $0, dec_wt_hi(%rip)
    jne .LZdwd_div
    cmpq $0, dec_wt_lo(%rip)
    je .LZdwd_done
.LZdwd_div:
    inc %rbx
    lea dec_wt_lo(%rip), %rdi
    call dec_w_div10
    jmp .LZdwd_loop
.LZdwd_done:
    mov %rbx, %rax
    pop %r12
    pop %rbx
    ret

# dec_w1_add_w2: the first window plus the second (128-bit add).
dec_w1_add_w2:
    mov dec_w2_lo(%rip), %rax
    add %rax, dec_w1_lo(%rip)
    mov dec_w2_hi(%rip), %rax
    adc %rax, dec_w1_hi(%rip)
    ret

# dec_w1_sub_w2: the first window minus the second (w1 >= w2).
dec_w1_sub_w2:
    mov dec_w2_lo(%rip), %rax
    sub %rax, dec_w1_lo(%rip)
    mov dec_w2_hi(%rip), %rax
    sbb %rax, dec_w1_hi(%rip)
    ret

# dec_w1_cmp_w2: compare the two windows.
# Out: rax = 1 when w1 > w2, -1 when w1 < w2, 0 when equal.
dec_w1_cmp_w2:
    mov dec_w1_hi(%rip), %rax
    cmp dec_w2_hi(%rip), %rax
    ja .LZdwc_gt
    jb .LZdwc_lt
    mov dec_w1_lo(%rip), %rax
    cmp dec_w2_lo(%rip), %rax
    ja .LZdwc_gt
    jb .LZdwc_lt
    xor %rax, %rax
    ret
.LZdwc_gt:
    mov $1, %rax
    ret
.LZdwc_lt:
    mov $-1, %rax
    ret

# dec_mag_cmp: compare the magnitudes of the two operands.
# Out: rax = 1 when |A| > |B|, -1 when |A| < |B|, 0 when equal.
dec_mag_cmp:
    mov dec_a_dig(%rip), %rax
    test %rax, %rax
    jne .LZdmc_a_nonzero
    mov dec_b_dig(%rip), %rax
    test %rax, %rax
    jne .LZdmc_lt
    xor %rax, %rax
    ret
.LZdmc_a_nonzero:
    mov dec_b_dig(%rip), %rax
    test %rax, %rax
    je .LZdmc_gt
    push %rbx
    push %r12
    mov dec_a_dig(%rip), %rax
    call dec_digits64
    mov %rax, %rbx                # rbx = digits of A
    mov dec_b_dig(%rip), %rax
    call dec_digits64
    mov %rax, %r12                # r12 = digits of B
    mov dec_a_exp(%rip), %rax
    add %rbx, %rax
    dec %rax                      # rax = adjA
    mov dec_b_exp(%rip), %rcx
    add %r12, %rcx
    dec %rcx                      # rcx = adjB
    cmp %rcx, %rax
    jg .LZdmc_gt2
    jl .LZdmc_lt2
    # Same leading position: align both to the smaller exponent.
    mov dec_a_exp(%rip), %rax
    cmp dec_b_exp(%rip), %rax
    jle .LZdmc_a_low
    # E = expB: A shifts up by expA - expB (1..16).
    mov dec_a_exp(%rip), %rax
    sub dec_b_exp(%rip), %rax
    mov %rax, %rbx                # rbx = shift
    lea dec_w1_lo(%rip), %rdi
    mov dec_a_dig(%rip), %rsi
    call dec_w_set64
    lea dec_w2_lo(%rip), %rdi
    mov dec_b_dig(%rip), %rsi
    call dec_w_set64
.LZdmc_shA:
    test %rbx, %rbx
    je .LZdmc_cmp
    lea dec_w1_lo(%rip), %rdi
    call dec_w_mul10
    dec %rbx
    jmp .LZdmc_shA
.LZdmc_a_low:
    # E = expA: B shifts up by expB - expA.
    mov dec_b_exp(%rip), %rax
    sub dec_a_exp(%rip), %rax
    mov %rax, %rbx
    lea dec_w1_lo(%rip), %rdi
    mov dec_a_dig(%rip), %rsi
    call dec_w_set64
    lea dec_w2_lo(%rip), %rdi
    mov dec_b_dig(%rip), %rsi
    call dec_w_set64
.LZdmc_shB:
    test %rbx, %rbx
    je .LZdmc_cmp
    lea dec_w2_lo(%rip), %rdi
    call dec_w_mul10
    dec %rbx
    jmp .LZdmc_shB
.LZdmc_cmp:
    call dec_w1_cmp_w2
    pop %r12
    pop %rbx
    ret
.LZdmc_gt2:
    mov $1, %rax
    pop %r12
    pop %rbx
    ret
.LZdmc_lt2:
    mov $-1, %rax
    pop %r12
    pop %rbx
    ret
.LZdmc_gt:
    mov $1, %rax
    ret
.LZdmc_lt:
    mov $-1, %rax
    ret

# dec_scale_window: line the two magnitudes up in the 128-bit window.
# The window holds 34 digit positions, from the larger operand's
# leading digit down. w1 is the larger magnitude scaled to the
# window, w2 the smaller one; dec_ew is the window's exponent,
# dec_sticky says the smaller one lost digits below the window.
# Out: rax = 1 when |A| > |B|, -1 when |A| < |B|, 0 when equal.
dec_scale_window:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call dec_mag_cmp
    push %rax                     # the comparison, for the caller
    cmp $0, %rax
    jge .LZdsw_a_big
    mov dec_b_dig(%rip), %r12     # r12 = D_M
    mov dec_b_exp(%rip), %r13     # r13 = E_M
    mov dec_a_dig(%rip), %r14     # r14 = D_m
    mov dec_a_exp(%rip), %r15     # r15 = E_m
    jmp .LZdsw_have
.LZdsw_a_big:
    mov dec_a_dig(%rip), %r12
    mov dec_a_exp(%rip), %r13
    mov dec_b_dig(%rip), %r14
    mov dec_b_exp(%rip), %r15
.LZdsw_have:
    # The window bottom: Ew = E_M + digits(D_M) - 34.
    mov %r12, %rax
    call dec_digits64             # rax = digits of M
    add %r13, %rax
    sub $34, %rax
    mov %rax, dec_ew(%rip)
    movq $0, dec_sticky(%rip)
    # w1 = D_M * 10^(E_M - Ew).
    lea dec_w1_lo(%rip), %rdi
    mov %r12, %rsi
    call dec_w_set64
    mov %r13, %rax
    sub dec_ew(%rip), %rax        # rax = E_M - Ew (17..33)
    mov %rax, %rbx
.LZdsw_sM:
    test %rbx, %rbx
    je .LZdsw_sM_done
    lea dec_w1_lo(%rip), %rdi
    call dec_w_mul10
    dec %rbx
    jmp .LZdsw_sM
.LZdsw_sM_done:
    # w2 = D_m scaled to Ew.
    lea dec_w2_lo(%rip), %rdi
    mov %r14, %rsi
    call dec_w_set64
    mov %r15, %rax
    cmp dec_ew(%rip), %rax
    jge .LZdsw_m_up
    # E_m < Ew: divide by 10^(Ew - E_m).
    mov dec_ew(%rip), %rax
    sub %r15, %rax
    cmp $40, %rax
    jbe .LZdsw_m_div
    movq $0, dec_w2_lo(%rip)
    movq $0, dec_w2_hi(%rip)
    movq $1, dec_sticky(%rip)
    jmp .LZdsw_done
.LZdsw_m_div:
    lea dec_w2_lo(%rip), %rdi
    mov %rax, %rsi
    call dec_w_div_pow10
    jmp .LZdsw_done
.LZdsw_m_up:
    sub dec_ew(%rip), %rax        # rax = E_m - Ew (0..33)
    mov %rax, %rbx
.LZdsw_m_loop:
    test %rbx, %rbx
    je .LZdsw_done
    lea dec_w2_lo(%rip), %rdi
    call dec_w_mul10
    dec %rbx
    jmp .LZdsw_m_loop
.LZdsw_done:
    pop %rax                      # the comparison
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# dec_round_w1: round the window to 17 digits, into the result.
# The window holds a value at exponent dec_ew, dec_sticky says
# digits were dropped below it. Sets dec_r_dig and dec_r_exp.
dec_round_w1:
    push %rbx
    lea dec_w1_lo(%rip), %rdi
    call dec_w_digits
    cmp $17, %rax
    jbe .LZdrw_exact
    mov %rax, %rbx
    sub $18, %rbx                 # rbx = digits to drop
    lea dec_w1_lo(%rip), %rdi
    mov %rbx, %rsi
    call dec_w_div_pow10
    mov dec_w1_lo(%rip), %rax
    mov dec_ew(%rip), %rdx
    add %rbx, %rdx
    mov dec_sticky(%rip), %rcx
    call dec_round17
    mov %rax, dec_r_dig(%rip)
    mov %rdx, dec_r_exp(%rip)
    pop %rbx
    ret
.LZdrw_exact:
    mov dec_w1_lo(%rip), %rax
    mov dec_ew(%rip), %rdx
    call dec_strip_zeros
    mov %rax, dec_r_dig(%rip)
    mov %rdx, dec_r_exp(%rip)
    pop %rbx
    ret

# dec_add_mag: the sum of the two magnitudes. Sets dec_r_dig,
# dec_r_exp, and dec_r_sign = 0 (the sign is the caller's).
# Either operand may be zero.
dec_add_mag:
    mov dec_a_dig(%rip), %rax
    test %rax, %rax
    je .LZdam_b
    mov dec_b_dig(%rip), %rax
    test %rax, %rax
    je .LZdam_a
    call dec_scale_window
    call dec_w1_add_w2
    call dec_round_w1
    movq $0, dec_r_sign(%rip)
    ret
.LZdam_a:
    mov dec_a_dig(%rip), %rax
    mov %rax, dec_r_dig(%rip)
    mov dec_a_exp(%rip), %rax
    mov %rax, dec_r_exp(%rip)
    movq $0, dec_r_sign(%rip)
    ret
.LZdam_b:
    mov dec_b_dig(%rip), %rax
    mov %rax, dec_r_dig(%rip)
    mov dec_b_exp(%rip), %rax
    mov %rax, dec_r_exp(%rip)
    movq $0, dec_r_sign(%rip)
    ret

# dec_sub_mag: the difference of the two magnitudes, larger minus
# smaller. Sets dec_r_dig, dec_r_exp, and dec_r_sign = 0.
# Either operand may be zero.
dec_sub_mag:
    mov dec_a_dig(%rip), %rax
    test %rax, %rax
    je .LZdsm_b
    mov dec_b_dig(%rip), %rax
    test %rax, %rax
    je .LZdsm_a
    call dec_scale_window
    call dec_w1_sub_w2
    call dec_round_w1
    movq $0, dec_r_sign(%rip)
    ret
.LZdsm_a:
    mov dec_a_dig(%rip), %rax
    mov %rax, dec_r_dig(%rip)
    mov dec_a_exp(%rip), %rax
    mov %rax, dec_r_exp(%rip)
    movq $0, dec_r_sign(%rip)
    ret
.LZdsm_b:
    mov dec_b_dig(%rip), %rax
    mov %rax, dec_r_dig(%rip)
    mov dec_b_exp(%rip), %rax
    mov %rax, dec_r_exp(%rip)
    movq $0, dec_r_sign(%rip)
    ret

# dec_add: the sum of the two signed operands. Sets dec_r_*.
dec_add:
    mov dec_a_sign(%rip), %rax
    cmp dec_b_sign(%rip), %rax
    je .LZda_same
    call dec_sub_mag
    cmpq $0, dec_r_dig(%rip)
    je .LZda_done
    call dec_mag_cmp
    cmp $1, %rax
    je .LZda_sign_a
    mov dec_b_sign(%rip), %rax
    mov %rax, dec_r_sign(%rip)
    jmp .LZda_done
.LZda_sign_a:
    mov dec_a_sign(%rip), %rax
    mov %rax, dec_r_sign(%rip)
    jmp .LZda_done
.LZda_same:
    call dec_add_mag
    mov dec_a_sign(%rip), %rax
    mov %rax, dec_r_sign(%rip)
.LZda_done:
    ret

# dec_sub: the first operand minus the second. Sets dec_r_*.
dec_sub:
    mov dec_a_sign(%rip), %rax
    cmp dec_b_sign(%rip), %rax
    je .LZds_same
    call dec_add_mag
    mov dec_a_sign(%rip), %rax
    mov %rax, dec_r_sign(%rip)
    ret
.LZds_same:
    call dec_sub_mag
    cmpq $0, dec_r_dig(%rip)
    je .LZds_done
    call dec_mag_cmp
    cmp $1, %rax
    je .LZds_sign_a
    mov dec_a_sign(%rip), %rax
    xor $1, %rax
    mov %rax, dec_r_sign(%rip)
    jmp .LZds_done
.LZds_sign_a:
    mov dec_a_sign(%rip), %rax
    mov %rax, dec_r_sign(%rip)
.LZds_done:
    ret

# dec_mul: the product of the two operands. Sets dec_r_*.
dec_mul:
    mov dec_a_dig(%rip), %rax
    test %rax, %rax
    je .LZdm_zero
    mov dec_b_dig(%rip), %rax
    test %rax, %rax
    je .LZdm_zero
    mov dec_a_dig(%rip), %rax
    mulq dec_b_dig(%rip)          # rdx:rax = D_a * D_b
    mov %rax, dec_w1_lo(%rip)
    mov %rdx, dec_w1_hi(%rip)
    mov dec_a_exp(%rip), %rax
    add dec_b_exp(%rip), %rax
    mov %rax, dec_ew(%rip)
    movq $0, dec_sticky(%rip)
    call dec_round_w1
    mov dec_a_sign(%rip), %rax
    xor dec_b_sign(%rip), %rax
    mov %rax, dec_r_sign(%rip)
    ret
.LZdm_zero:
    movq $0, dec_r_dig(%rip)
    movq $0, dec_r_exp(%rip)
    movq $0, dec_r_sign(%rip)
    ret

# dec_div: the first operand divided by the second. Sets dec_r_*.
# Division by zero gives 0, as before.
dec_div:
    mov dec_b_dig(%rip), %rax
    test %rax, %rax
    je .LZdd_zero
    mov dec_a_dig(%rip), %rax
    test %rax, %rax
    je .LZdd_zero
    push %rbx
    push %r12
    push %r13
    push %r14
    mov dec_a_dig(%rip), %rax
    call dec_digits64
    mov %rax, %r12                # r12 = digits of A
    mov dec_b_dig(%rip), %rax
    call dec_digits64
    mov %rax, %r13                # r13 = digits of B
    # k = 17 - (digitsA - digitsB): the quotient gets 17 or 18 digits.
    mov %r12, %rax
    sub %r13, %rax
    mov $17, %rcx
    sub %rax, %rcx                # rcx = k (1..33)
    mov %rcx, %r14                # r14 = k
    # N = D_a * 10^k, in w1.
    lea dec_w1_lo(%rip), %rdi
    mov dec_a_dig(%rip), %rsi
    call dec_w_set64
    mov %r14, %rbx
.LZdd_scale:
    test %rbx, %rbx
    je .LZdd_scaled
    lea dec_w1_lo(%rip), %rdi
    call dec_w_mul10
    dec %rbx
    jmp .LZdd_scale
.LZdd_scaled:
    # Q = N / D_b, in two steps; R is the remainder.
    mov dec_w1_hi(%rip), %rax
    xor %rdx, %rdx
    mov dec_b_dig(%rip), %rcx
    div %rcx                      # rax = high quotient, rdx = high rem
    mov %rax, dec_w2_hi(%rip)
    mov dec_w1_lo(%rip), %rax
    div %rcx                      # rax = low quotient, rdx = R
    mov %rax, dec_w2_lo(%rip)
    mov %rdx, %rbx                # rbx = R
    mov dec_w2_lo(%rip), %rax
    call dec_digits64             # rax = digits of Q (17 or 18)
    cmp $18, %rax
    je .LZdd_18
    # 17 digits: one more digit from the remainder.
    mov %rbx, %rax
    mov $10, %rcx
    mul %rcx                      # rdx:rax = R * 10
    mov dec_b_dig(%rip), %rcx
    div %rcx                      # rax = 18th digit, rdx = R2
    mov %rax, %rcx                # rcx = 18th digit
    mov %rdx, %rbx                # rbx = R2
    mov dec_w2_lo(%rip), %rax
    mov $10, %rdx
    mul %rdx                      # rdx:rax = Q * 10
    add %rcx, %rax                # rax = the 18-digit quotient
    mov dec_a_exp(%rip), %rdx
    sub dec_b_exp(%rip), %rdx
    sub %r14, %rdx
    dec %rdx                      # rdx = E0
    xor %rcx, %rcx
    test %rbx, %rbx
    je .LZdd_round
    mov $1, %rcx
    jmp .LZdd_round
.LZdd_18:
    mov dec_w2_lo(%rip), %rax     # rax = the 18-digit quotient
    mov dec_a_exp(%rip), %rdx
    sub dec_b_exp(%rip), %rdx
    sub %r14, %rdx                # rdx = E0
    xor %rcx, %rcx
    test %rbx, %rbx
    je .LZdd_round
    mov $1, %rcx
.LZdd_round:
    call dec_round17
    mov %rax, dec_r_dig(%rip)
    mov %rdx, dec_r_exp(%rip)
    mov dec_a_sign(%rip), %rax
    xor dec_b_sign(%rip), %rax
    mov %rax, dec_r_sign(%rip)
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.LZdd_zero:
    movq $0, dec_r_dig(%rip)
    movq $0, dec_r_exp(%rip)
    movq $0, dec_r_sign(%rip)
    ret

# dec_mod: the truncated remainder of the two operands.
# The sign follows the dividend; the answer is exact. A zero
# divisor gives 0, as before. Sets dec_r_*.
dec_mod:
    mov dec_b_dig(%rip), %rax
    test %rax, %rax
    je .LZdmod_zero
    mov dec_a_dig(%rip), %rax
    test %rax, %rax
    je .LZdmod_zero
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    call dec_mag_cmp
    cmp $0, %rax
    jl .LZdmod_a
    # The digits of A, most significant first, in dec_dig_buf.
    mov dec_a_dig(%rip), %rax
    call dec_digits64
    mov %rax, %r14                # r14 = digit count of A
    lea dec_dig_buf(%rip), %rbx
    mov dec_a_dig(%rip), %rax
    xor %rcx, %rcx
.LZdmod_ext:
    test %rax, %rax
    je .LZdmod_ext_done
    xor %rdx, %rdx
    mov $10, %r8
    div %r8
    add $'0', %rdx
    movb %dl, (%rbx,%rcx,1)
    inc %rcx
    jmp .LZdmod_ext
.LZdmod_ext_done:
    xor %rcx, %rcx
    mov %r14, %rdx
    dec %rdx
.LZdmod_rev:
    cmp %rdx, %rcx
    jae .LZdmod_rev_done
    movzbq (%rbx,%rcx,1), %rax
    movzbq (%rbx,%rdx,1), %r8
    movb %al, (%rbx,%rdx,1)
    movb %r8b, (%rbx,%rcx,1)
    inc %rcx
    dec %rdx
    jmp .LZdmod_rev
.LZdmod_rev_done:
    lea dec_dig_buf(%rip), %rbx   # rbx = the digits
    mov dec_a_exp(%rip), %r12     # r12 = E_a
    mov dec_b_exp(%rip), %r13     # r13 = E_b
    movq $0, dec_w1_lo(%rip)      # the remainder starts at zero
    movq $0, dec_w1_hi(%rip)
    mov %r12, %rax
    cmp %r13, %rax
    jge .LZdmod_case1
    # E_a < E_b: the divisor is D_b * 10^(E_b - E_a), in w2.
    # (The gap is under 17 here: a gap of 17 or more would make
    # |A| < |B|, already ruled out above.)
    mov %r13, %rax
    sub %r12, %rax                # rax = gap
    lea dec_w2_lo(%rip), %rdi
    mov dec_b_dig(%rip), %rsi
    call dec_w_set64
    mov %rax, %r15
.LZdmod_bscale:
    test %r15, %r15
    je .LZdmod_bscaled
    lea dec_w2_lo(%rip), %rdi
    call dec_w_mul10
    dec %r15
    jmp .LZdmod_bscale
.LZdmod_bscaled:
    # One digit at a time: remainder = remainder * 10 + digit,
    # then take away the divisor while it fits (at most ten times).
.LZdmod_c2:
    test %r14, %r14
    je .LZdmod_c2_done
    movzbq (%rbx), %rax
    sub $'0', %rax
    inc %rbx
    dec %r14
    push %rax
    lea dec_w1_lo(%rip), %rdi
    call dec_w_mul10
    pop %rax
    add %rax, dec_w1_lo(%rip)
    adcq $0, dec_w1_hi(%rip)
    push %rbx
    push %r14
.LZdmod_c2_sub:
    call dec_w1_cmp_w2
    cmp $0, %rax
    jl .LZdmod_c2_sub_done
    call dec_w1_sub_w2
    jmp .LZdmod_c2_sub
.LZdmod_c2_sub_done:
    pop %r14
    pop %rbx
    jmp .LZdmod_c2
.LZdmod_c2_done:
    mov dec_w1_lo(%rip), %rax
    mov %r12, %rdx                # E = E_a
    jmp .LZdmod_finish
.LZdmod_case1:
    # E_a >= E_b: the divisor is D_b; the remainder stays 64-bit.
    # First the digits of A, then (E_a - E_b) zeros.
    mov %r14, %r15                # r15 = digits left
    xor %r14, %r14                # r14 = remainder (64-bit)
.LZdmod_c1:
    test %r15, %r15
    je .LZdmod_c1_zeros
    movzbq (%rbx), %rax
    sub $'0', %rax
    inc %rbx
    dec %r15
    imul $10, %r14
    add %rax, %r14
    mov %r14, %rax
    xor %rdx, %rdx
    divq dec_b_dig(%rip)
    mov %rdx, %r14
    jmp .LZdmod_c1
.LZdmod_c1_zeros:
    mov %r12, %rcx
    sub %r13, %rcx                # rcx = gap
.LZdmod_c1_z:
    test %rcx, %rcx
    je .LZdmod_c1_done
    mov %r14, %rax
    mov $10, %r8
    mul %r8
    divq dec_b_dig(%rip)
    mov %rdx, %r14
    dec %rcx
    jmp .LZdmod_c1_z
.LZdmod_c1_done:
    mov %r14, %rax
    mov %r13, %rdx                # E = E_b
.LZdmod_finish:
    call dec_strip_zeros
    mov %rax, dec_r_dig(%rip)
    mov %rdx, dec_r_exp(%rip)
    mov dec_a_sign(%rip), %rax
    mov %rax, dec_r_sign(%rip)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.LZdmod_a:
    mov dec_a_dig(%rip), %rax
    mov %rax, dec_r_dig(%rip)
    mov dec_a_exp(%rip), %rax
    mov %rax, dec_r_exp(%rip)
    mov dec_a_sign(%rip), %rax
    mov %rax, dec_r_sign(%rip)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.LZdmod_zero:
    movq $0, dec_r_dig(%rip)
    movq $0, dec_r_exp(%rip)
    movq $0, dec_r_sign(%rip)
    ret

# dec_cmp: compare the two signed operands exactly.
# Out: rax = 1 when A > B, -1 when A < B, 0 when equal.
dec_cmp:
    mov dec_a_dig(%rip), %rax
    test %rax, %rax
    je .LZdc_a_zero
    mov dec_b_dig(%rip), %rax
    test %rax, %rax
    je .LZdc_b_zero
    # Both nonzero: the signs decide, else the magnitudes.
    mov dec_a_sign(%rip), %rax
    cmp dec_b_sign(%rip), %rax
    je .LZdc_same_sign
    test %rax, %rax
    jne .LZdc_lt
    mov $1, %rax
    ret
.LZdc_same_sign:
    call dec_mag_cmp
    test %rax, %rax
    je .LZdc_eq
    mov dec_a_sign(%rip), %rcx
    test %rcx, %rcx
    je .LZdc_done
    neg %rax
.LZdc_done:
    ret
.LZdc_a_zero:
    mov dec_b_dig(%rip), %rax
    test %rax, %rax
    je .LZdc_eq
    mov dec_b_sign(%rip), %rax
    test %rax, %rax
    jne .LZdc_gt
    mov $-1, %rax
    ret
.LZdc_b_zero:
    mov dec_a_sign(%rip), %rax
    test %rax, %rax
    jne .LZdc_lt
    mov $1, %rax
    ret
.LZdc_eq:
    xor %rax, %rax
    ret
.LZdc_gt:
    mov $1, %rax
    ret
.LZdc_lt:
    mov $-1, %rax
    ret

# dec_format: write the result as plain decimal text.
# Reads dec_r_*. Out: rax = the text (dec_fmt_buf), rdx = length.
# Whole numbers print with no point; terminating decimals print
# exactly, with no trailing zeros.
dec_format:
    push %rbx
    push %r12
    push %r13
    push %r14
    lea dec_fmt_buf(%rip), %r12   # r12 = output cursor
    mov dec_r_dig(%rip), %rax
    test %rax, %rax
    je .LZdf_zero
    mov dec_r_sign(%rip), %rcx
    test %rcx, %rcx
    je .LZdf_nosign
    movb $'-', (%r12)
    inc %r12
.LZdf_nosign:
    # The digits of D, least significant first, then reversed.
    mov dec_r_dig(%rip), %rax
    lea dec_dig_buf(%rip), %r13
    xor %rbx, %rbx                # rbx = digit count
.LZdf_ext:
    test %rax, %rax
    je .LZdf_ext_done
    xor %rdx, %rdx
    mov $10, %r8
    div %r8
    add $'0', %rdx
    movb %dl, (%r13,%rbx,1)
    inc %rbx
    jmp .LZdf_ext
.LZdf_ext_done:
    xor %rcx, %rcx
    mov %rbx, %rdx
    dec %rdx
.LZdf_rev:
    cmp %rdx, %rcx
    jae .LZdf_rev_done
    movzbq (%r13,%rcx,1), %rax
    movzbq (%r13,%rdx,1), %r8
    movb %al, (%r13,%rdx,1)
    movb %r8b, (%r13,%rcx,1)
    inc %rcx
    dec %rdx
    jmp .LZdf_rev
.LZdf_rev_done:
    # Where the point goes: point_pos = digits + exp.
    mov dec_r_exp(%rip), %rax
    add %rbx, %rax                # rax = point_pos
    cmp $0, %rax
    jg .LZdf_point
    # point_pos <= 0: "0.", then (-point_pos) zeros, then the digits.
    movb $'0', (%r12)
    inc %r12
    movb $'.', (%r12)
    inc %r12
    neg %rax
    mov %rax, %r14
.LZdf_lead_zeros:
    test %r14, %r14
    je .LZdf_digits
    movb $'0', (%r12)
    inc %r12
    dec %r14
    jmp .LZdf_lead_zeros
.LZdf_digits:
    xor %rcx, %rcx
.LZdf_copy:
    cmp %rbx, %rcx
    jae .LZdf_done
    movzbq (%r13,%rcx,1), %rax
    movb %al, (%r12)
    inc %r12
    inc %rcx
    jmp .LZdf_copy
.LZdf_point:
    # point_pos > 0.
    cmp %rbx, %rax
    jae .LZdf_int_zeros
    # 0 < point_pos < digits: some digits, a point, the rest.
    mov %rax, %r14                # r14 = point_pos
    xor %rcx, %rcx
.LZdf_int_part:
    cmp %r14, %rcx
    jae .LZdf_dot
    movzbq (%r13,%rcx,1), %rax
    movb %al, (%r12)
    inc %r12
    inc %rcx
    jmp .LZdf_int_part
.LZdf_dot:
    movb $'.', (%r12)
    inc %r12
.LZdf_frac_part:
    cmp %rbx, %rcx
    jae .LZdf_done
    movzbq (%r13,%rcx,1), %rax
    movb %al, (%r12)
    inc %r12
    inc %rcx
    jmp .LZdf_frac_part
.LZdf_int_zeros:
    # point_pos >= digits: all the digits, then zeros.
    # Save point_pos now: the digit loop below overwrites rax.
    mov %rax, %r14                # r14 = point_pos
    xor %rcx, %rcx
.LZdf_all_digits:
    cmp %rbx, %rcx
    jae .LZdf_trail_zeros
    movzbq (%r13,%rcx,1), %rax
    movb %al, (%r12)
    inc %r12
    inc %rcx
    jmp .LZdf_all_digits
.LZdf_trail_zeros:
    sub %rbx, %r14                # r14 = point_pos - digits
.LZdf_trail_loop:
    test %r14, %r14
    je .LZdf_done
    movb $'0', (%r12)
    inc %r12
    dec %r14
    jmp .LZdf_trail_loop
.LZdf_zero:
    movb $'0', (%r12)
    inc %r12
.LZdf_done:
    lea dec_fmt_buf(%rip), %rax
    mov %r12, %rdx
    sub %rax, %rdx                # rdx = length
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# dec_whole_to_int: is the result a whole number that fits in 64 bits?
# Reads dec_r_*. Out: rax = the number, rdx = 1 when it is whole
# and fits, 0 when it is not whole or too big.
dec_whole_to_int:
    mov dec_r_dig(%rip), %rax
    test %rax, %rax
    je .LZdwti_zero
    mov dec_r_exp(%rip), %rcx
    cmp $0, %rcx
    jl .LZdwti_no
    cmp $18, %rcx
    ja .LZdwti_no
    push %rbx
    mov dec_r_dig(%rip), %rbx     # rbx = D
    mov dec_r_exp(%rip), %rax     # rax = E
    call dec_pow10_64             # rax = 10^E
    mov %rax, %rcx
    mov %rbx, %rax
    mul %rcx                      # rdx:rax = D * 10^E
    test %rdx, %rdx
    jne .LZdwti_no_pop
    cmp $0, %rax
    jl .LZdwti_no_pop
    mov dec_r_sign(%rip), %rcx
    test %rcx, %rcx
    je .LZdwti_yes
    neg %rax
.LZdwti_yes:
    mov $1, %rdx
    pop %rbx
    ret
.LZdwti_no_pop:
    pop %rbx
.LZdwti_no:
    xor %rax, %rax
    xor %rdx, %rdx
    ret
.LZdwti_zero:
    xor %rax, %rax
    mov $1, %rdx
    ret

# dec_eval_side: evaluate one side of a comparison: a number, or one
# arithmetic step (number op number). In: rdi = pointer, rsi = length.
# Out: rax = 1 when it evaluated, 0 when it did not parse; the
# result is in dec_r_*.
dec_eval_side:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12
    mov %rsi, %r13
    call trim
    mov %rax, %r12
    mov %rdx, %r13
    # Scan for an arithmetic operator (+,-,*,/,%) — the first one.
    xor %rbx, %rbx
.LZdes_scan:
    cmp %r13, %rbx
    jae .LZdes_plain
    movzbq (%r12,%rbx,1), %rax
    cmp $'+', %rax
    je .LZdes_found
    cmp $'-', %rax
    je .LZdes_found
    cmp $'*', %rax
    je .LZdes_found
    cmp $'/', %rax
    je .LZdes_found
    cmp $'%', %rax
    je .LZdes_found
    inc %rbx
    jmp .LZdes_scan
.LZdes_plain:
    # No operator: parse the whole side as a number.
    mov %r12, %rdi
    mov %r13, %rsi
    call dec_parse_num
    cmp $-1, %rcx
    je .LZdes_bad
    mov %rax, dec_r_dig(%rip)
    mov %rdx, dec_r_exp(%rip)
    movq $0, dec_r_sign(%rip)
    mov $1, %rax
    jmp .LZdes_done
.LZdes_found:
    # rbx = operator position. The code goes in r15.
    movzbq (%r12,%rbx,1), %rax
    cmp $'+', %rax
    je .LZdes_op_add
    cmp $'-', %rax
    je .LZdes_op_sub
    cmp $'*', %rax
    je .LZdes_op_mul
    cmp $'/', %rax
    je .LZdes_op_div
    mov $4, %r15
    jmp .LZdes_have_op
.LZdes_op_add:
    mov $0, %r15
    jmp .LZdes_have_op
.LZdes_op_sub:
    mov $1, %r15
    jmp .LZdes_have_op
.LZdes_op_mul:
    mov $2, %r15
    jmp .LZdes_have_op
.LZdes_op_div:
    mov $3, %r15
.LZdes_have_op:
    # Left: side[0..rbx), trimmed.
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
    je .LZdes_bad
    push %rbx
    push %r15
    call dec_parse_num
    pop %r15
    pop %rbx
    cmp $-1, %rcx
    je .LZdes_bad
    mov %rax, dec_a_dig(%rip)
    mov %rdx, dec_a_exp(%rip)
    movq $0, dec_a_sign(%rip)
    # Right: side[rbx+1..end), trimmed.
    lea 1(%r12,%rbx,1), %rax
    mov %rax, %rdi
    mov %r13, %rsi
    sub %rbx, %rsi
    dec %rsi
    push %rbx
    push %r15
    call trim
    pop %r15
    pop %rbx
    mov %rax, %rdi
    mov %rdx, %rsi
    test %rsi, %rsi
    je .LZdes_bad
    push %rbx
    push %r15
    call dec_parse_num
    pop %r15
    pop %rbx
    cmp $-1, %rcx
    je .LZdes_bad
    mov %rax, dec_b_dig(%rip)
    mov %rdx, dec_b_exp(%rip)
    movq $0, dec_b_sign(%rip)
    # Dispatch on the operator in r15.
    cmp $0, %r15
    je .LZdes_do_add
    cmp $1, %r15
    je .LZdes_do_sub
    cmp $2, %r15
    je .LZdes_do_mul
    cmp $3, %r15
    je .LZdes_do_div
    call dec_mod
    jmp .LZdes_ok
.LZdes_do_add:
    call dec_add
    jmp .LZdes_ok
.LZdes_do_sub:
    call dec_sub
    jmp .LZdes_ok
.LZdes_do_mul:
    call dec_mul
    jmp .LZdes_ok
.LZdes_do_div:
    call dec_div
.LZdes_ok:
    mov $1, %rax
    jmp .LZdes_done
.LZdes_bad:
    xor %rax, %rax
.LZdes_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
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
    je .Llp_forever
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
    # Find the LAST " is " in scratch2 (like the Python regex,
    # which takes the last one when there are several, so "count
    # is 3 and red is true" splits at the last " is ").
    mov $-1, %rbx                 # rbx = best position
    xor %r8, %r8                  # r8 = search from position 0
.Llp_is_loop:
    lea scratch2(%rip), %rdi
    mov %r14, %rsi
    lea str_is_sp(%rip), %rdx
    mov $4, %rcx
    call find_substr              # rax = position or -1
    cmp $-1, %rax
    je .Llp_is_done
    mov %rax, %rbx                # best = this position
    lea 1(%rax), %r8              # search from just after it
    jmp .Llp_is_loop
.Llp_is_done:
    cmp $-1, %rbx
    je .Llp_until_default
    # rbx = position of the LAST " is ".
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
    jmp .Llp_until_run
.Llp_until_default:
    # No " is " in the rest: the whole rest is the condition, and
    # the value defaults to "true". A condition always carries an
    # implied "is True": whatever its truth value, it needs to be
    # True for the loop to stop.
    mov %r15, %rdi
    mov %r14, %rsi
    call trim
    mov %rax, loop_cond_ptr(%rip)
    mov %rdx, loop_cond_len(%rip)
    lea if_value(%rip), %rdi
    lea str_true(%rip), %rsi
    mov $4, %rdx
    call memcpy
    movq $4, if_value_len(%rip)
    jmp .Llp_until_run
.Llp_until_run:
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
    # Run up to 1000 times, breaking when the condition reaches
    # its value. Check BEFORE each run, like the Python code. A
    # gate expression is compared by its four-value; a single
    # condition by its own value, so "count is 3" still works.
    xor %rbx, %rbx                # rbx = times run
.Llp_until_loop:
    cmp $1000, %rbx
    jae .Llp_teardown
    mov 16(%rsp), %rdi
    mov 24(%rsp), %rsi
    lea 40(%rsp), %rdx
    mov 32(%rsp), %rcx
    call until_holds
    test %rax, %rax
    jne .Llp_teardown             # holds: stop
    mov 0(%rsp), %rdi
    mov 8(%rsp), %rsi
    call run_line
    inc %rbx
    jmp .Llp_until_loop
.Llp_forever:
    # after is empty: a bare Loop(inner) runs forever, with no
    # cap. This is for servers: Loop(Serve) runs forever.
    # Save this Loop's parsed state on the stack, as above: the
    # inner line run inside this one would overwrite loop_inner.
    # The frame is never torn down; the loop never returns.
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
.Llp_forever_loop:
    mov 0(%rsp), %rdi
    mov 8(%rsp), %rsi
    call run_line
    jmp .Llp_forever_loop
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
# The gate words, with spaces, for joining conditions in If and
# Loop-until. The joiner is the gate word that appears first.
str_and_sp:
    .asciz " and "
str_or_sp:
    .asciz " or "
str_nand_sp:
    .asciz " nand "
str_nor_sp:
    .asciz " nor "
str_xor_sp:
    .asciz " xor "
str_xnor_sp:
    .asciz " xnor "
str_not_sp:
    .asciz "not "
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

# logic_not_code: the four-valued NOT of a code.
# In: rax = the code (0 neither, 1 false, 2 true, 3 both).
# Out: rax = NOT(code): 0<->3, 1<->2. That is 3 - code.
logic_not_code:
    mov $3, %rcx
    sub %rax, %rcx
    mov %rcx, %rax
    ret

# eval_cond_text: the four-value of one atomic condition.
# In: rdi = pointer, rsi = length (the condition text).
# Out: rax = the code: 0 neither, 1 false, 2 true, 3 both.
# An optional "not " prefix negates it. The value follows "=" or
# "is"; without either, the condition is bare. A bare condition
# gives its own value when that is a truth value, and false
# otherwise. An explicit value gives true when the condition
# equals it and false otherwise. Empty gives neither.
# Frame: 0 negated, 8 explicit, 16 cond_ptr, 24 cond_len,
# 32 value_len. The value is lowercased into ect_value.
eval_cond_text:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $40, %rsp
    call trim
    mov %rax, %r12                # r12 = text pointer
    mov %rdx, %r13                # r13 = text length
    test %r13, %r13
    je .Lect_empty
    movq $0, 0(%rsp)              # negated = 0
    cmp $4, %r13
    jb .Lect_parse
    movzbq (%r12), %rax
    or $32, %rax
    cmp $'n', %rax
    jne .Lect_parse
    movzbq 1(%r12), %rax
    or $32, %rax
    cmp $'o', %rax
    jne .Lect_parse
    movzbq 2(%r12), %rax
    or $32, %rax
    cmp $'t', %rax
    jne .Lect_parse
    cmpb $' ', 3(%r12)
    jne .Lect_parse
    movq $1, 0(%rsp)              # negated = 1
    add $4, %r12
    sub $4, %r13
    mov %r12, %rdi
    mov %r13, %rsi
    call trim
    mov %rax, %r12
    mov %rdx, %r13
    test %r13, %r13
    je .Lect_empty
.Lect_parse:
    # Find '='.
    mov %r12, %rdi
    mov %r13, %rsi
    mov $'=', %rdx
    xor %rcx, %rcx
    call find_char
    cmp $-1, %rax
    je .Lect_try_is
    mov %rax, %r15                # r15 = position of '='
    # cond = trim(text[0..r15]).
    mov %r12, %rdi
    mov %r15, %rsi
    push %r15
    call trim
    pop %r15
    mov %rax, 16(%rsp)            # cond_ptr
    mov %rdx, 24(%rsp)            # cond_len
    # value = trim(text[r15+1..end]), lowercased into ect_value.
    lea (%r12,%r15,1), %rax
    lea 1(%rax), %rdi
    mov %r13, %rsi
    sub %r15, %rsi
    dec %rsi
    push %r15
    call trim
    pop %r15
    # (rax = value pointer, rdx = value length.)
    mov %rdx, 32(%rsp)            # value_len
    lea ect_value(%rip), %rdi
    mov %rax, %rsi
    mov %rdx, %rcx
    call memcpy
    lea ect_value(%rip), %rdi
    mov 32(%rsp), %rsi
    call str_lower
    movq $1, 8(%rsp)              # explicit = 1
    jmp .Lect_eval
.Lect_try_is:
    # Find " is ".
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_is_sp(%rip), %rdx
    mov $4, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lect_bare
    mov %rax, %r15                # r15 = position of " is "
    # cond = trim(text[0..r15]).
    mov %r12, %rdi
    mov %r15, %rsi
    push %r15
    call trim
    pop %r15
    mov %rax, 16(%rsp)
    mov %rdx, 24(%rsp)
    # value = trim(text[r15+4..end]), lowercased into ect_value.
    lea (%r12,%r15,1), %rax
    lea 4(%rax), %rdi
    mov %r13, %rsi
    sub %r15, %rsi
    sub $4, %rsi
    push %r15
    call trim
    pop %r15
    mov %rdx, 32(%rsp)
    lea ect_value(%rip), %rdi
    mov %rax, %rsi
    mov %rdx, %rcx
    call memcpy
    lea ect_value(%rip), %rdi
    mov 32(%rsp), %rsi
    call str_lower
    movq $1, 8(%rsp)              # explicit = 1
    jmp .Lect_eval
.Lect_bare:
    # No '=' and no " is ": the whole text is the condition.
    mov %r12, 16(%rsp)
    mov %r13, 24(%rsp)
    movq $0, 8(%rsp)              # explicit = 0
.Lect_eval:
    # The condition must not be empty.
    cmpq $0, 24(%rsp)
    je .Lect_empty
    # Get the condition's value. Keep it in rbx (pointer) and r15
    # (length): memeq preserves the callee-saved registers.
    mov 16(%rsp), %rdi
    mov 24(%rsp), %rsi
    call condition_value          # rax = pointer, rdx = length
    mov %rax, %rbx
    mov %rdx, %r15
    cmpq $1, 8(%rsp)
    je .Lect_explicit
    # Bare: the value itself when it is a truth value, else false.
    # Compare with "true", "false", "both", "neither".
    mov %rbx, %rdi
    mov %r15, %rsi
    lea str_true(%rip), %rdx
    mov $4, %rcx
    call memeq
    test %rax, %rax
    jne .Lect_is_true
    mov %rbx, %rdi
    mov %r15, %rsi
    lea str_false(%rip), %rdx
    mov $5, %rcx
    call memeq
    test %rax, %rax
    jne .Lect_is_false
    mov %rbx, %rdi
    mov %r15, %rsi
    lea str_both(%rip), %rdx
    mov $4, %rcx
    call memeq
    test %rax, %rax
    jne .Lect_is_both
    mov %rbx, %rdi
    mov %r15, %rsi
    lea str_neither(%rip), %rdx
    mov $7, %rcx
    call memeq
    test %rax, %rax
    jne .Lect_is_neither
    # Not a truth value (a number, for instance): false.
    mov $1, %rax
    jmp .Lect_maybe_not
.Lect_is_true:
    mov $2, %rax
    jmp .Lect_maybe_not
.Lect_is_false:
    mov $1, %rax
    jmp .Lect_maybe_not
.Lect_is_both:
    mov $3, %rax
    jmp .Lect_maybe_not
.Lect_is_neither:
    xor %rax, %rax
    jmp .Lect_maybe_not
.Lect_explicit:
    # Explicit: true when the condition's value equals the value.
    mov %rbx, %rdi
    mov %r15, %rsi
    lea ect_value(%rip), %rdx
    mov 32(%rsp), %rcx
    call memeq
    test %rax, %rax
    jne .Lect_exp_true
    mov $1, %rax
    jmp .Lect_maybe_not
.Lect_exp_true:
    mov $2, %rax
.Lect_maybe_not:
    cmpq $1, 0(%rsp)
    jne .Lect_done
    call logic_not_code
    jmp .Lect_done
.Lect_empty:
    xor %rax, %rax
.Lect_done:
    add $40, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# gate_combine: combine two four-value codes with a gate.
# In: rax = gate index (0 and, 1 or, 2 nand, 3 nor, 4 xor, 5 xnor),
# rdi = code a, rsi = code b. Out: rax = the result code.
# "and" is true when both are true; "or" when either is true;
# nand, nor, xor, xnor are built from those and NOT. A code of 2
# is true; anything else is not true.
gate_combine:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rax, %r12                # r12 = gate index
    mov %rdi, %rbx                # rbx = a
    mov %rsi, %r13                # r13 = b
    # and_r in r14: 2 if a==2 and b==2, else 1.
    mov $1, %r14
    cmp $2, %rbx
    jne .Lgc_and_ok
    cmp $2, %r13
    jne .Lgc_and_ok
    mov $2, %r14
.Lgc_and_ok:
    # or_r in r15: 2 if a==2 or b==2, else 1.
    mov $1, %r15
    cmp $2, %rbx
    je .Lgc_or_true
    cmp $2, %r13
    je .Lgc_or_true
    jmp .Lgc_or_ok
.Lgc_or_true:
    mov $2, %r15
.Lgc_or_ok:
    # xor_r is 2 when exactly one side is true: or_r is 2 and
    # and_r is 1. Compute it into rax for the xor/xnor cases.
    mov $1, %rax
    cmp $2, %r15
    jne .Lgc_xor_ok
    cmp $1, %r14
    jne .Lgc_xor_ok
    mov $2, %rax
.Lgc_xor_ok:
    # Dispatch on the gate index.
    cmp $0, %r12
    je .Lgc_ret_and
    cmp $1, %r12
    je .Lgc_ret_or
    cmp $2, %r12
    je .Lgc_ret_nand
    cmp $3, %r12
    je .Lgc_ret_nor
    cmp $4, %r12
    je .Lgc_ret_xor
    # xnor (5): NOT(xor).
    mov $3, %rcx
    sub %rax, %rcx
    mov %rcx, %rax
    jmp .Lgc_done
.Lgc_ret_and:
    mov %r14, %rax
    jmp .Lgc_done
.Lgc_ret_or:
    mov %r15, %rax
    jmp .Lgc_done
.Lgc_ret_nand:
    mov $3, %rax
    sub %r14, %rax
    jmp .Lgc_done
.Lgc_ret_nor:
    mov $3, %rax
    sub %r15, %rax
    jmp .Lgc_done
.Lgc_ret_xor:
    # rax already holds xor_r.
    jmp .Lgc_done
.Lgc_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# find_first_gate: the first gate word in a lowercased text.
# In: rdi = pointer, rsi = length (already lowercased).
# Out: rax = gate index (0 and, 1 or, 2 nand, 3 nor, 4 xor, 5 xnor)
# or -1 when there is none; rdx = the position of the word.
find_first_gate:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = text pointer
    mov %rsi, %r13                # r13 = text length
    mov $-1, %rbx                 # rbx = best position
    mov $-1, %r14                 # r14 = best index
    # " and " (index 0).
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_and_sp(%rip), %rdx
    mov $5, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lffg_or
    cmp %rbx, %rax
    jae .Lffg_or
    mov %rax, %rbx
    mov $0, %r14
.Lffg_or:
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_or_sp(%rip), %rdx
    mov $4, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lffg_nand
    cmp %rbx, %rax
    jae .Lffg_nand
    mov %rax, %rbx
    mov $1, %r14
.Lffg_nand:
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_nand_sp(%rip), %rdx
    mov $6, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lffg_nor
    cmp %rbx, %rax
    jae .Lffg_nor
    mov %rax, %rbx
    mov $2, %r14
.Lffg_nor:
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_nor_sp(%rip), %rdx
    mov $5, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lffg_xor
    cmp %rbx, %rax
    jae .Lffg_xor
    mov %rax, %rbx
    mov $3, %r14
.Lffg_xor:
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_xor_sp(%rip), %rdx
    mov $5, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lffg_xnor
    cmp %rbx, %rax
    jae .Lffg_xnor
    mov %rax, %rbx
    mov $4, %r14
.Lffg_xnor:
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_xnor_sp(%rip), %rdx
    mov $6, %rcx
    xor %r8, %r8
    call find_substr
    cmp $-1, %rax
    je .Lffg_done
    cmp %rbx, %rax
    jae .Lffg_done
    mov %rax, %rbx
    mov $5, %r14
.Lffg_done:
    mov %r14, %rax
    mov %rbx, %rdx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# The gate words, by index (0 and, 1 or, 2 nand, 3 nor, 4 xor,
# 5 xnor), and their lengths.
gate_word_ptrs:
    .quad str_and_sp
    .quad str_or_sp
    .quad str_nand_sp
    .quad str_nor_sp
    .quad str_xor_sp
    .quad str_xnor_sp
gate_word_lens:
    .byte 5, 4, 6, 5, 5, 6

# has_gate_word: does the text join conditions with a gate word,
# or start with "not "? In: rdi = pointer, rsi = length.
# Out: rax = 1 when yes, 0 when no. The text is lowercased into
# sep_buf for the search.
has_gate_word:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    lea sep_buf(%rip), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    call memcpy
    lea sep_buf(%rip), %rdi
    mov %r13, %rsi
    call str_lower
    # "not " at the start?
    cmp $4, %r13
    jb .Lhgw_gates
    lea sep_buf(%rip), %rax
    cmpb $'n', (%rax)
    jne .Lhgw_gates
    cmpb $'o', 1(%rax)
    jne .Lhgw_gates
    cmpb $'t', 2(%rax)
    jne .Lhgw_gates
    cmpb $' ', 3(%rax)
    jne .Lhgw_gates
    mov $1, %rax
    jmp .Lhgw_done
.Lhgw_gates:
    lea sep_buf(%rip), %rdi
    mov %r13, %rsi
    call find_first_gate
    cmp $-1, %rax
    je .Lhgw_no
    mov $1, %rax
    jmp .Lhgw_done
.Lhgw_no:
    xor %rax, %rax
.Lhgw_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# eval_gate_expr: evaluate a condition expression to a four-value.
# In: rdi = pointer, rsi = length (the condition expression).
# Out: rax = the code (0 neither, 1 false, 2 true, 3 both), or -1
# when the text is not a gate expression (a split that leaves an
# empty part, as when the word is a value). A single atom is just
# its own four-value. The joiner is the gate word that appears
# first, reading left to right.
# Frame: 0 cur_pos, 8 result, 16 gate_ptr, 24 gate_pos.
eval_gate_expr:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    call trim
    mov %rax, %r12                # r12 = orig_ptr
    mov %rdx, %r13                # r13 = orig_len
    test %r13, %r13
    je .Lege_empty
    # Lowercase into sep_buf for the gate search.
    lea sep_buf(%rip), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    call memcpy
    lea sep_buf(%rip), %rdi
    mov %r13, %rsi
    call str_lower
    # Find the first gate word.
    lea sep_buf(%rip), %rdi
    mov %r13, %rsi
    call find_first_gate          # rax = gate index, rdx = position
    cmp $-1, %rax
    je .Lege_single
    mov %rax, %r14                # r14 = gate index
    mov %rdx, 24(%rsp)            # gate_pos = first gate position
    # Gate word length and pointer from the index.
    lea gate_word_lens(%rip), %rax
    movzbq (%rax,%r14,1), %rax
    mov %rax, %r15                # r15 = gate_len
    lea gate_word_ptrs(%rip), %rax
    mov (%rax,%r14,8), %rax
    mov %rax, 16(%rsp)            # gate_ptr
    # First part: orig[0..gate_pos].
    mov %r12, %rdi
    mov 24(%rsp), %rsi
    call trim
    test %rdx, %rdx
    je .Lege_not_gate
    mov %rax, %rdi
    mov %rdx, %rsi
    call eval_cond_text
    mov %rax, 8(%rsp)             # result = code of part 0
    # cur_pos = gate_pos + gate_len.
    mov 24(%rsp), %rax
    add %r15, %rax
    mov %rax, 0(%rsp)
.Lege_loop:
    # Find the next gate word in sep_buf from cur_pos.
    lea sep_buf(%rip), %rdi
    mov %r13, %rsi
    mov 16(%rsp), %rdx
    mov %r15, %rcx
    mov 0(%rsp), %r8
    call find_substr              # rax = position or -1
    cmp $-1, %rax
    je .Lege_last
    mov %rax, 24(%rsp)            # gate_pos
    # Part = orig[cur_pos..gate_pos].
    mov 0(%rsp), %rax
    lea (%r12,%rax,1), %rdi
    mov 24(%rsp), %rsi
    sub %rax, %rsi
    call trim
    test %rdx, %rdx
    je .Lege_not_gate
    mov %rax, %rdi
    mov %rdx, %rsi
    call eval_cond_text           # rax = part code
    mov %rax, %rsi                # rsi = part code (b)
    mov 8(%rsp), %rdi             # rdi = result so far (a)
    mov %r14, %rax                # rax = gate index
    call gate_combine             # rax = new result
    mov %rax, 8(%rsp)
    # cur_pos = gate_pos + gate_len.
    mov 24(%rsp), %rax
    add %r15, %rax
    mov %rax, 0(%rsp)
    jmp .Lege_loop
.Lege_last:
    # Last part: orig[cur_pos..end].
    mov 0(%rsp), %rax
    lea (%r12,%rax,1), %rdi
    mov %r13, %rsi
    sub %rax, %rsi
    call trim
    test %rdx, %rdx
    je .Lege_not_gate
    mov %rax, %rdi
    mov %rdx, %rsi
    call eval_cond_text           # rax = part code
    mov %rax, %rsi
    mov 8(%rsp), %rdi
    mov %r14, %rax
    call gate_combine
    mov %rax, 8(%rsp)
    mov 8(%rsp), %rax
    jmp .Lege_done
.Lege_single:
    # No gate word: a single atom.
    mov %r12, %rdi
    mov %r13, %rsi
    call eval_cond_text
    jmp .Lege_done
.Lege_empty:
    xor %rax, %rax
    jmp .Lege_done
.Lege_not_gate:
    mov $-1, %rax
.Lege_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# run_if_command: run one If command. A bare .t filename is read
# as a block; anything else (including "Read x.t") runs as a line,
# so Read dispatches to the file.
# In: rdi = pointer, rsi = length.
run_if_command:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    # Ends with ".t"?
    mov %r12, %rdi
    mov %r13, %rsi
    lea str_dot_t(%rip), %rdx
    mov $2, %rcx
    call ends_with
    test %rax, %rax
    je .Lric_line
    # A bare filename has no space in it.
    mov %r12, %rdi
    mov %r13, %rsi
    mov $' ', %rdx
    xor %rcx, %rcx
    call find_char
    cmp $-1, %rax
    jne .Lric_line
    # Read the .t file.
    mov %r12, %rdi
    mov %r13, %rsi
    call read_t_file
    jmp .Lric_done
.Lric_line:
    mov %r12, %rdi
    mov %r13, %rsi
    call run_line
.Lric_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# ect_value: the expected value in eval_cond_text, lowercased.
# A dedicated buffer: condition_value calls word_in_list, which
# calls value_has_word, which writes into scratch1, so the value
# cannot live in scratch1.
    .section .bss
    .align 8
ect_value:
    .skip 8192
# rand_word: four random bytes for the "or" choice.
rand_word:
    .skip 8
    .section .text

# if_value: the expected value in an If line, lowercased, in a buffer.
    .section .bss
    .align 8
if_value:
    .skip 64
if_value_len:
    .skip 8
    .section .text

# until_holds: whether a Loop-until condition has reached its
# target. In: rdi = condition pointer, rsi = condition length,
# rdx = target pointer, rcx = target length. Out: rax = 1 when it
# holds (stop), 0 when not. A gate expression is evaluated to a
# four-value and compared to the target's code; a single condition
# is compared by its own value, so "count is 3" still works.
until_holds:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = cond_ptr
    mov %rsi, %r13                # r13 = cond_len
    mov %rdx, %r14                # r14 = target_ptr
    mov %rcx, %r15                # r15 = target_len
    mov %r12, %rdi
    mov %r13, %rsi
    call has_gate_word
    test %rax, %rax
    je .Luh_single
    # Gate: evaluate to a code, compare to the target's code.
    mov %r12, %rdi
    mov %r13, %rsi
    call eval_gate_expr
    cmp $-1, %rax
    je .Luh_single
    mov %rax, %rbx                # rbx = gate code
    # Map the target string to a code.
    mov %r14, %rdi
    mov %r15, %rsi
    lea str_true(%rip), %rdx
    mov $4, %rcx
    call memeq
    test %rax, %rax
    jne .Luh_t_true
    mov %r14, %rdi
    mov %r15, %rsi
    lea str_false(%rip), %rdx
    mov $5, %rcx
    call memeq
    test %rax, %rax
    jne .Luh_t_false
    mov %r14, %rdi
    mov %r15, %rsi
    lea str_both(%rip), %rdx
    mov $4, %rcx
    call memeq
    test %rax, %rax
    jne .Luh_t_both
    mov %r14, %rdi
    mov %r15, %rsi
    lea str_neither(%rip), %rdx
    mov $7, %rcx
    call memeq
    test %rax, %rax
    jne .Luh_t_neither
    # The target is not a truth value: a gate result (a truth
    # value) cannot equal it, so it does not hold.
    xor %rax, %rax
    jmp .Luh_done
.Luh_t_true:
    cmp $2, %rbx
    sete %al
    movzbq %al, %rax
    jmp .Luh_done
.Luh_t_false:
    cmp $1, %rbx
    sete %al
    movzbq %al, %rax
    jmp .Luh_done
.Luh_t_both:
    cmp $3, %rbx
    sete %al
    movzbq %al, %rax
    jmp .Luh_done
.Luh_t_neither:
    test %rbx, %rbx
    sete %al
    movzbq %al, %rax
    jmp .Luh_done
.Luh_single:
    # Single condition: condition_value(cond) == target.
    mov %r12, %rdi
    mov %r13, %rsi
    call condition_value
    mov %rax, %rdi
    mov %rdx, %rsi
    mov %r14, %rdx
    mov %r15, %rcx
    call memeq
.Luh_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# run_or_choice: commands joined by "or": pick one at random and
# run it. In: rdi = line pointer, rsi = line length (trimmed).
# Out: rax = 1 when the line was a random choice (one part ran),
# 0 when it is a single command. Every part must start with a
# capital letter (a command), so a value like "or" on its own is
# not split. The choice comes from getrandom, so it is not
# predictable.
run_or_choice:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = line ptr
    mov %rsi, %r13                # r13 = line len
    # Lowercase into sep_buf for the " or " search.
    lea sep_buf(%rip), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    call memcpy
    lea sep_buf(%rip), %rdi
    mov %r13, %rsi
    call str_lower
    # Walk the " or " occurrences, counting parts and checking
    # each starts with a capital letter.
    xor %r14, %r14                # r14 = pos (part start)
    mov $1, %r15                  # r15 = part count
.Lroc_validate:
    # Find the next " or " in sep_buf from pos.
    lea sep_buf(%rip), %rdi
    mov %r13, %rsi
    lea str_or_sp(%rip), %rdx
    mov $4, %rcx
    mov %r14, %r8
    call find_substr              # rax = position or -1
    cmp $-1, %rax
    je .Lroc_last_part
    # Part = line[pos..rax]. Validate it.
    mov %rax, %rbx                # rbx = gate position
    mov %r14, %rax
    lea (%r12,%rax,1), %rdi
    mov %rbx, %rsi
    sub %rax, %rsi
    call trim
    # (rax = part ptr, rdx = part len.)
    test %rdx, %rdx
    je .Lroc_no
    movzbq (%rax), %rcx
    cmp $'A', %rcx
    jb .Lroc_no
    cmp $'Z', %rcx
    ja .Lroc_no
    # Valid: count++, pos = gate_pos + 4.
    inc %r15
    lea 4(%rbx), %r14
    jmp .Lroc_validate
.Lroc_last_part:
    # Last part = line[pos..end]. Validate it.
    mov %r14, %rax
    lea (%r12,%rax,1), %rdi
    mov %r13, %rsi
    sub %rax, %rsi
    call trim
    test %rdx, %rdx
    je .Lroc_no
    movzbq (%rax), %rcx
    cmp $'A', %rcx
    jb .Lroc_no
    cmp $'Z', %rcx
    ja .Lroc_no
    # Need at least two parts to be a choice.
    cmp $2, %r15
    jb .Lroc_no
    # Get 4 random bytes into rand_word.
    xor %rbx, %rbx                # rbx = bytes read so far
.Lroc_rand:
    cmp $4, %rbx
    jae .Lroc_pick
    mov $318, %rax                # getrandom
    lea rand_word(%rip), %rdi
    add %rbx, %rdi
    mov $4, %rsi
    sub %rbx, %rsi
    xor %rdx, %rdx
    syscall
    cmp $0, %rax
    jl .Lroc_rand_err
    test %rax, %rax
    je .Lroc_rand
    add %rax, %rbx
    jmp .Lroc_rand
.Lroc_rand_err:
    cmp $-4, %rax                 # EINTR: try again
    je .Lroc_rand
    # getrandom failed: do not choose; treat as a single command.
    jmp .Lroc_no
.Lroc_pick:
    # index = (32-bit rand_word) % count.
    mov rand_word(%rip), %eax
    xor %rdx, %rdx
    div %r15                      # rax = quotient, rdx = remainder
    mov %rdx, %rbx                # rbx = parts to skip
    # Walk to the chosen part: skip rbx parts, then run the part
    # at pos.
    xor %r14, %r14                # r14 = pos
.Lroc_walk:
    test %rbx, %rbx
    je .Lroc_run_part
    # Find the next " or " from pos, and step past it.
    lea sep_buf(%rip), %rdi
    mov %r13, %rsi
    lea str_or_sp(%rip), %rdx
    mov $4, %rcx
    mov %r14, %r8
    call find_substr
    # (It is there: the count was validated.)
    lea 4(%rax), %r14             # pos = gate_pos + 4
    dec %rbx
    jmp .Lroc_walk
.Lroc_run_part:
    # The chosen part is line[pos..next " or " or end].
    lea sep_buf(%rip), %rdi
    mov %r13, %rsi
    lea str_or_sp(%rip), %rdx
    mov $4, %rcx
    mov %r14, %r8
    call find_substr
    cmp $-1, %rax
    je .Lroc_run_last
    # Part = line[pos..rax].
    mov %rax, %rbx
    mov %r14, %rax
    lea (%r12,%rax,1), %rdi
    mov %rbx, %rsi
    sub %rax, %rsi
    call run_line
    mov $1, %rax
    jmp .Lroc_done
.Lroc_run_last:
    # Part = line[pos..end].
    mov %r14, %rax
    lea (%r12,%rax,1), %rdi
    mov %r13, %rsi
    sub %rax, %rsi
    call run_line
    mov $1, %rax
    jmp .Lroc_done
.Lroc_no:
    xor %rax, %rax
.Lroc_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# run_if: an If line: If condition = value, transformation, or
# If condition, transformation (value defaults to true). The value
# follows "=" or "is", and "not" negates a condition. Chained:
# If c1, If c2, ..., cmd1, cmd2, ... — every condition must hold
# for the commands to run, in order. Gates: If c1 and c2, command
# joins conditions with and, or, nand, nor, xor, xnor; the joiner
# is the gate word that appears first. When the condition's
# four-value is true, run the transformation (or read the .t file
# when it is a bare filename).
# In: rdi = line pointer, rsi = line length.
# Frame: 0 if_value_len, 8 if_value bytes (64). Single: 72 cond_ptr,
# 80 cond_len, 88 cmd_ptr, 96 cmd_len. Chained: 72 pos, 80 rest_end,
# 88 cmd_start, 96 seg_ptr, 104 seg_len.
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
    sub $128, %rsp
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
    # Chained If? Find the first ',' in rest. If the segment after
    # it starts with "If ", this is a chained If: If c1, If c2, ...,
    # cmd1, cmd2, ... — every condition must hold for the commands
    # to run, in order.
    mov %r12, %rdi
    mov %r13, %rsi
    mov $',', %rdx
    xor %rcx, %rcx
    call find_char
    cmp $-1, %rax
    je .Lrif_single               # no comma: single form
    mov %rax, %r14                # r14 = position of first ','
    # seg2 = trim(rest[r14+1..end]).
    lea (%r12,%r14,1), %rax
    lea 1(%rax), %rdi
    mov %r13, %rsi
    sub %r14, %rsi
    dec %rsi
    call trim
    # (rax = seg2 pointer, rdx = seg2 length.)
    # Does seg2 start with "If " (either case)?
    cmp $3, %rdx
    jb .Lrif_single
    movzbq (%rax), %rcx
    or $32, %rcx
    cmp $'i', %rcx
    jne .Lrif_single
    movzbq 1(%rax), %rcx
    or $32, %rcx
    cmp $'f', %rcx
    jne .Lrif_single
    cmpb $' ', 2(%rax)
    jne .Lrif_single
    jmp .Lrif_chain
.Lrif_single:
    # Single form: If [condition], [command]. The condition is a
    # gate expression (atoms joined by and, or, nand, nor, xor,
    # xnor) or a single condition; it runs when its four-value is
    # true. Split at the first ','.
    mov %r12, %rdi
    mov %r13, %rsi
    mov $',', %rdx
    xor %rcx, %rcx
    call find_char
    cmp $-1, %rax
    je .Lrif_bad
    mov %rax, %r14                # r14 = position of ','
    # cond_part = trim(rest[0..r14]).
    mov %r12, %rdi
    mov %r14, %rsi
    push %r14
    call trim
    pop %r14
    mov %rax, 72(%rsp)            # cond_ptr
    mov %rdx, 80(%rsp)            # cond_len
    # command = trim(rest[r14+1..end]).
    lea (%r12,%r14,1), %rax
    lea 1(%rax), %rdi
    mov %r13, %rsi
    sub %r14, %rsi
    dec %rsi
    push %r14
    call trim
    pop %r14
    mov %rax, 88(%rsp)            # cmd_ptr
    mov %rdx, 96(%rsp)            # cmd_len
    # Empty condition or empty command is a failure.
    cmpq $0, 80(%rsp)
    je .Lrif_bad
    cmpq $0, 96(%rsp)
    je .Lrif_bad
    # Evaluate the condition expression.
    mov 72(%rsp), %rdi
    mov 80(%rsp), %rsi
    call eval_gate_expr           # rax = code, or -1
    cmp $-1, %rax
    je .Lrif_single_fallback
    cmp $2, %rax                  # run when the code is true (2)
    jne .Lrif_done
    mov 88(%rsp), %rdi
    mov 96(%rsp), %rsi
    call run_if_command
    jmp .Lrif_done
.Lrif_single_fallback:
    # Not a gate expression (a gate word as a value, for instance):
    # a single condition, by its four-value.
    mov 72(%rsp), %rdi
    mov 80(%rsp), %rsi
    call eval_cond_text
    cmp $2, %rax
    jne .Lrif_done
    mov 88(%rsp), %rdi
    mov 96(%rsp), %rsi
    call run_if_command
    jmp .Lrif_done
.Lrif_chain:
    # Chained form: If c1, If c2, ..., cmd1, cmd2, ... Every
    # condition must hold for the commands to run, in order.
    # rest is in (r12, r13). Walk the comma-separated segments.
    # The first segment is a condition; each following segment
    # starting with "If " is a condition; the first segment not
    # starting with "If " begins the commands.
    mov %r13, 80(%rsp)            # rest_end = rest length
    movq $0, 72(%rsp)             # pos = 0
    movq $-1, 88(%rsp)            # cmd_start = none yet
    # First condition: rest[0..first ',').
    mov %r12, %rdi
    mov %r13, %rsi
    mov $',', %rdx
    xor %rcx, %rcx
    call find_char
    # (There is a comma: the chained detection found one.)
    mov %rax, %r14                # r14 = position of first ','
    mov %r12, %rdi
    mov %r14, %rsi
    push %r14
    call trim
    pop %r14
    # (rax = cond ptr, rdx = cond len.)
    test %rdx, %rdx
    je .Lrif_bad
    mov %rax, %rdi
    mov %rdx, %rsi
    push %r14
    call eval_cond_text
    pop %r14
    cmp $2, %rax
    jne .Lrif_done
    # pos = first ',' + 1.
    lea 1(%r14), %rax
    mov %rax, 72(%rsp)
.Lrif_chain_loop:
    # Find the next ',' from pos.
    mov %r12, %rdi
    mov %r13, %rsi
    mov $',', %rdx
    mov 72(%rsp), %rcx
    call find_char
    cmp $-1, %rax
    je .Lrif_chain_last
    mov %rax, %r14                # r14 = position of ','
    # seg = trim(rest[pos..r14]).
    mov 72(%rsp), %rax
    lea (%r12,%rax,1), %rdi
    mov %r14, %rsi
    sub %rax, %rsi
    push %r14
    call trim
    pop %r14
    mov %rax, 96(%rsp)            # seg_ptr
    mov %rdx, 104(%rsp)           # seg_len
    # Does seg start with "If " (either case)?
    cmp $3, %rdx
    jb .Lrif_chain_cmd
    movzbq (%rax), %rcx
    or $32, %rcx
    cmp $'i', %rcx
    jne .Lrif_chain_cmd
    movzbq 1(%rax), %rcx
    or $32, %rcx
    cmp $'f', %rcx
    jne .Lrif_chain_cmd
    cmpb $' ', 2(%rax)
    jne .Lrif_chain_cmd
    # A condition: strip "If " and evaluate it.
    mov 96(%rsp), %rax
    lea 3(%rax), %rdi
    mov 104(%rsp), %rsi
    sub $3, %rsi
    push %r14
    call trim
    pop %r14
    test %rdx, %rdx
    je .Lrif_bad
    mov %rax, %rdi
    mov %rdx, %rsi
    push %r14
    call eval_cond_text
    pop %r14
    cmp $2, %rax
    jne .Lrif_done
    # pos = ',' + 1; continue.
    lea 1(%r14), %rax
    mov %rax, 72(%rsp)
    jmp .Lrif_chain_loop
.Lrif_chain_cmd:
    # This segment is the first command. Record cmd_start = pos.
    mov 72(%rsp), %rax
    mov %rax, 88(%rsp)
    jmp .Lrif_chain_run
.Lrif_chain_last:
    # No more commas: the last segment is rest[pos..end].
    mov 72(%rsp), %rax
    lea (%r12,%rax,1), %rdi
    mov %r13, %rsi
    sub %rax, %rsi
    call trim
    mov %rax, 96(%rsp)
    mov %rdx, 104(%rsp)
    # Does it start with "If "?
    cmp $3, %rdx
    jb .Lrif_chain_last_cmd
    movzbq (%rax), %rcx
    or $32, %rcx
    cmp $'i', %rcx
    jne .Lrif_chain_last_cmd
    movzbq 1(%rax), %rcx
    or $32, %rcx
    cmp $'f', %rcx
    jne .Lrif_chain_last_cmd
    cmpb $' ', 2(%rax)
    jne .Lrif_chain_last_cmd
    # A condition: strip "If " and evaluate it. If it holds, there
    # are no commands, which is a failure.
    mov 96(%rsp), %rax
    lea 3(%rax), %rdi
    mov 104(%rsp), %rsi
    sub $3, %rsi
    call trim
    test %rdx, %rdx
    je .Lrif_bad
    mov %rax, %rdi
    mov %rdx, %rsi
    call eval_cond_text
    cmp $2, %rax
    jne .Lrif_done
    jmp .Lrif_bad
.Lrif_chain_last_cmd:
    # The last segment is a command. Record cmd_start = pos.
    mov 72(%rsp), %rax
    mov %rax, 88(%rsp)
.Lrif_chain_run:
    # Run the commands: split rest[cmd_start..rest_end] on ',',
    # and run each non-empty segment.
    mov 88(%rsp), %rax
    mov %rax, 72(%rsp)            # pos = cmd_start
.Lrif_chain_run_loop:
    # Find the next ',' from pos.
    mov %r12, %rdi
    mov %r13, %rsi
    mov $',', %rdx
    mov 72(%rsp), %rcx
    call find_char
    cmp $-1, %rax
    je .Lrif_chain_run_last
    mov %rax, %r14
    # cmd = trim(rest[pos..r14]).
    mov 72(%rsp), %rax
    lea (%r12,%rax,1), %rdi
    mov %r14, %rsi
    sub %rax, %rsi
    push %r14
    call trim
    pop %r14
    test %rdx, %rdx
    je .Lrif_chain_run_next       # empty: skip it
    mov %rax, %rdi
    mov %rdx, %rsi
    push %r14
    call run_if_command
    pop %r14
.Lrif_chain_run_next:
    lea 1(%r14), %rax
    mov %rax, 72(%rsp)
    jmp .Lrif_chain_run_loop
.Lrif_chain_run_last:
    # Last command: rest[pos..end].
    mov 72(%rsp), %rax
    lea (%r12,%rax,1), %rdi
    mov %r13, %rsi
    sub %rax, %rsi
    call trim
    test %rdx, %rdx
    je .Lrif_done                 # empty: nothing to run
    mov %rax, %rdi
    mov %rdx, %rsi
    call run_if_command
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
    add $128, %rsp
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
# after a space, and end at the end or before a space. The match
# is exact: "-2" is not "2". Match uses the plain form instead
# (see text_has_word_plain).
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

# text_has_word_plain: does a text contain a word, as a whole
# word, on plain forms? The match folds accents to their base
# and drops every other non-letter non-digit, so "fee" matches
# "fée" and "(la" matches "la". Only Match uses this. A word
# that normalizes to nothing is scanned exactly, as before.
# In: rdi = text pointer, rsi = text length, rdx = word pointer,
# rcx = word length. Out: rax = 1 when found, 0 when not.
text_has_word_plain:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = text
    mov %rsi, %r13                # r13 = text length
    mov %rdx, %r14                # r14 = word
    mov %rcx, %r15                # r15 = word length
    test %r15, %r15
    je .Lthwp_no
    # Normalize the word asked for, into norm_word.
    mov %r14, %rdi
    mov %r15, %rsi
    lea norm_word(%rip), %rdx
    xor %rcx, %rcx                # no spaces kept in one word
    call normalize_buf            # rax = plain length
    test %rax, %rax
    je .Lthwp_scan_start          # only punctuation: scan as-is
    mov %rax, %r15                # r15 = plain word length
    lea norm_word(%rip), %r14     # r14 = plain word
    # Normalize the text, keeping its spaces, into norm_text.
    mov %r12, %rdi
    mov %r13, %rsi
    lea norm_text(%rip), %rdx
    mov $1, %rcx
    call normalize_buf            # rax = plain text length
    lea norm_text(%rip), %r12     # r12 = plain text
    mov %rax, %r13                # r13 = plain text length
.Lthwp_scan_start:
    xor %rbx, %rbx                # rbx = position in the text
.Lthwp_scan:
    # Is there room for the word at this position?
    mov %r13, %rax
    sub %rbx, %rax
    cmp %r15, %rax
    jb .Lthwp_no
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
    je .Lthwp_next
    # The word matches. Check the character before it.
    test %rbx, %rbx
    je .Lthwp_after_ok
    movzbq -1(%r12,%rbx,1), %rax
    mov %rax, %rdi
    call is_space
    test %rax, %rax
    je .Lthwp_next
.Lthwp_after_ok:
    # Check the character after it.
    mov %rbx, %rax
    add %r15, %rax
    cmp %r13, %rax
    jae .Lthwp_yes
    movzbq (%r12,%rax,1), %rax
    mov %rax, %rdi
    call is_space
    test %rax, %rax
    je .Lthwp_next
.Lthwp_yes:
    mov $1, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lthwp_next:
    inc %rbx
    jmp .Lthwp_scan
.Lthwp_no:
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
    mov cur_items(%rip), %rax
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

# word_in_list_plain: is a word found anywhere in the working
# list, on plain forms? Only Find and Match use this, so a search
# for "la" finds "(la" and "fee" finds "fée".
# In: rdi = word pointer, rsi = word length. Out: rax = 1/0.
word_in_list_plain:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    mov cur_count(%rip), %rbx
    xor %rcx, %rcx
.Lwilp_loop:
    cmp %rbx, %rcx
    jae .Lwilp_no
    mov cur_items(%rip), %rax
    mov (%rax,%rcx,8), %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    push %rbx
    push %rcx
    push %r12
    push %r13
    call value_has_word_plain
    pop %r13
    pop %r12
    pop %rcx
    pop %rbx
    test %rax, %rax
    jne .Lwilp_yes
    inc %rcx
    jmp .Lwilp_loop
.Lwilp_no:
    xor %rax, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lwilp_yes:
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
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rax
    mov (%rax), %rax
    mov V_ITEMS(%rax), %rax
    test %rax, %rax
    jne .Lsct_list
    # One word value: print its text, then a newline.
    mov cur_items(%rip), %rax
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
    mov cur_items(%rip), %rdi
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
# Dates: turn seconds into a year, month, and day (local time).
# ==================================================================
    .section .bss
    .align 8
date_year:
    .skip 8
date_month:
    .skip 8
date_day:
    .skip 8
# Local time: the timezone file, read whole, and the offset cache.
# The offset is cached until the next transition in the file, so
# a long server run follows daylight saving without re-reading.
tz_buf:
    .skip TZ_BUF_SIZE
tz_cache_ok:
    .skip 8
tz_cache_offset:
    .skip 8
tz_cache_until:
    .skip 8
    .section .text

# tz_be32: read a big-endian 32-bit unsigned value.
# In: rdi = pointer. Out: rax = value.
tz_be32:
    movzbq (%rdi), %rax
    shl $24, %rax
    movzbq 1(%rdi), %rcx
    shl $16, %rcx
    or %rcx, %rax
    movzbq 2(%rdi), %rcx
    shl $8, %rcx
    or %rcx, %rax
    movzbq 3(%rdi), %rcx
    or %rcx, %rax
    ret

# tz_be32s: read a big-endian 32-bit signed value.
# In: rdi = pointer. Out: rax = value, sign-extended.
tz_be32s:
    call tz_be32
    shl $32, %rax
    sar $32, %rax
    ret

# tz_be64: read a big-endian 64-bit signed value.
# In: rdi = pointer. Out: rax = value.
tz_be64:
    mov (%rdi), %rax
    bswap %rax
    ret

# tz_offset_for: the local timezone offset for a timestamp, from
# /etc/localtime (TZif). Reads the file fresh each call; the
# caller (local_offset) caches it.
# The TZif file holds a sorted table of transition times, each
# naming a type, and each type holds its offset from UTC in
# seconds (gmtoff). The offset in effect at a timestamp is the
# type of the last transition at or before it. Version 2 files
# (the usual kind) carry a second block with 8-byte transition
# times; version 1 files have one block with 4-byte times.
# In: rdi = timestamp (seconds since the epoch).
# Out: rax = offset in seconds (signed). rdx = the next transition
# time after the timestamp, or a huge value when there is none.
# On failure (no file, bad magic, too big, truncated): rax = 0,
# rdx = 0, which means "fall back to UTC, do not cache".
tz_offset_for:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r15                # r15 = timestamp T
    # Open /etc/localtime.
    lea str_localtime(%rip), %rdi
    mov $O_RDONLY, %rsi
    xor %rdx, %rdx
    mov $SYS_OPEN, %rax
    syscall
    cmp $0, %rax
    jl .Ltzf_fail
    mov %rax, %r12                # r12 = file handle
    # Read the whole file into tz_buf.
    lea tz_buf(%rip), %rbx        # rbx = where the next chunk goes
    xor %r13, %r13                # r13 = total bytes read
.Ltzf_read:
    mov %r12, %rdi
    mov %rbx, %rsi
    mov $65536, %rdx
    lea tz_buf+TZ_BUF_SIZE(%rip), %rax
    sub %rbx, %rax
    cmp %rdx, %rax
    cmovb %rax, %rdx
    cmp $0, %rdx
    je .Ltzf_eof
    mov $SYS_READ, %rax
    syscall
    cmp $0, %rax
    je .Ltzf_eof
    jl .Ltzf_close_fail
    add %rax, %rbx
    add %rax, %r13
    jmp .Ltzf_read
.Ltzf_close_fail:
    mov %r12, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    jmp .Ltzf_fail
.Ltzf_eof:
    mov %r12, %rdi
    mov $SYS_CLOSE, %rax
    syscall
    # The file must hold at least a 44-byte header.
    cmp $44, %r13
    jb .Ltzf_fail
    # Magic must be "TZif".
    lea tz_buf(%rip), %rdi
    cmpb $'T', (%rdi)
    jne .Ltzf_fail
    cmpb $'Z', 1(%rdi)
    jne .Ltzf_fail
    cmpb $'i', 2(%rdi)
    jne .Ltzf_fail
    cmpb $'f', 3(%rdi)
    jne .Ltzf_fail
    # Version: 0 means v1, '2'/'3'/'4' means a v2 block follows.
    movzbq 4(%rdi), %r14          # r14 = version byte
    # Read the v1 counts. timecnt is at offset 32, typecnt at 36;
    # the rest feed the v1 block size.
    lea tz_buf+32(%rip), %rdi
    call tz_be32
    mov %rax, %r12                # r12 = v1 timecnt
    lea tz_buf+36(%rip), %rdi
    call tz_be32
    mov %rax, %rbx                # rbx = v1 typecnt
    # v1 data size = timecnt*4 + timecnt + typecnt*6 + charcnt
    #   + leapcnt*8 + isstdcnt + isutcnt
    mov %r12, %rdx
    shl $2, %rdx                  # timecnt*4
    add %r12, %rdx                # + timecnt
    mov %rbx, %rax
    imul $6, %rax
    add %rax, %rdx                # + typecnt*6
    lea tz_buf+40(%rip), %rdi
    call tz_be32                  # rax = charcnt
    add %rax, %rdx
    lea tz_buf+28(%rip), %rdi
    call tz_be32                  # rax = leapcnt
    shl $3, %rax                  # leapcnt*8
    add %rax, %rdx
    lea tz_buf+24(%rip), %rdi
    call tz_be32                  # rax = isstdcnt
    add %rax, %rdx
    lea tz_buf+20(%rip), %rdi
    call tz_be32                  # rax = isutcnt
    add %rax, %rdx                # rdx = v1 data size
    # Which block to use. Version 2 and up carry a second block.
    cmp $'2', %r14b
    jb .Ltzf_use_v1
    # v2 header offset = 44 + v1 data size. It needs 44 bytes.
    add $44, %rdx                 # rdx = v2 header offset
    mov %rdx, %rax
    add $44, %rax
    cmp %r13, %rax
    ja .Ltzf_use_v1               # v2 header does not fit: use v1
    # Read the v2 counts: timecnt at v2_hdr+32, typecnt at +36.
    lea tz_buf(%rip), %rdi
    add %rdx, %rdi                # rdi = v2 header
    lea 32(%rdi), %rdi
    call tz_be32
    mov %rax, %r12                # r12 = v2 timecnt
    lea tz_buf(%rip), %rdi
    add %rdx, %rdi
    lea 36(%rdi), %rdi
    call tz_be32
    mov %rax, %rbx                # rbx = v2 typecnt
    # v2 data base = v2 header + 44. Transitions are 8 bytes.
    lea tz_buf(%rip), %r10
    add %rdx, %r10
    add $44, %r10                 # r10 = v2 data base
    mov $8, %r11                  # r11 = transition size
    jmp .Ltzf_have_block
.Ltzf_use_v1:
    # v1 data base = 44. Transitions are 4 bytes.
    lea tz_buf+44(%rip), %r10     # r10 = v1 data base
    mov $4, %r11                  # r11 = transition size
.Ltzf_have_block:
    # r10 = transitions base, r11 = transition size, r12 = timecnt,
    # rbx = typecnt. A zone must have at least one type.
    test %rbx, %rbx
    je .Ltzf_fail
    # Type indices base = transitions + timecnt*size.
    mov %r12, %rax
    imul %r11, %rax
    lea (%r10,%rax,1), %r9        # r9 = type indices base
    # ttinfo base = type indices + timecnt.
    lea (%r9,%r12,1), %r8         # r8 = ttinfo base
    # Bounds: the ttinfo table must fit in the file.
    mov %rbx, %rax
    imul $6, %rax
    lea (%r8,%rax,1), %rax        # rax = ttinfo end
    lea tz_buf(%rip), %rcx
    sub %rcx, %rax                # rax = ttinfo end offset
    cmp %r13, %rax
    ja .Ltzf_fail
    # No transitions: the single type covers all time.
    test %r12, %r12
    je .Ltzf_no_trans
    # Scan for the last transition at or before T. The table is
    # sorted, so stop at the first transition after T.
    xor %ebp, %ebp                # rbp = index i
    mov $-1, %r13                 # r13 = best index (-1 = none yet)
.Ltzf_scan:
    cmp %r12, %rbp
    jae .Ltzf_scanned
    mov %rbp, %rax
    imul %r11, %rax
    lea (%r10,%rax,1), %rdi
    cmp $8, %r11
    je .Ltzf_scan8
    call tz_be32s
    jmp .Ltzf_scan_have
.Ltzf_scan8:
    call tz_be64
.Ltzf_scan_have:
    # rax = trans[i]. Stop when it passes T.
    cmp %r15, %rax
    jg .Ltzf_scanned
    mov %rbp, %r13                # best = i
    inc %rbp
    jmp .Ltzf_scan
.Ltzf_scanned:
    cmp $-1, %r13
    je .Ltzf_before_first
    # The type of the last transition at or before T.
    movzbq (%r9,%r13,1), %rax    # rax = type index
    imul $6, %rax
    lea (%r8,%rax,1), %rdi
    call tz_be32s                 # rax = gmtoff
    mov %rax, %rbx                # rbx = offset
    # Next transition = trans[best+1], when there is one.
    mov %r13, %rax
    inc %rax
    cmp %r12, %rax
    jae .Ltzf_next_forever
    imul %r11, %rax
    lea (%r10,%rax,1), %rdi
    cmp $8, %r11
    je .Ltzf_next8
    call tz_be32s
    jmp .Ltzf_next_have
.Ltzf_next8:
    call tz_be64
.Ltzf_next_have:
    mov %rax, %rdx                # rdx = next transition
    mov %rbx, %rax                # rax = offset
    jmp .Ltzf_done
.Ltzf_next_forever:
    mov $0x7fffffffffffffff, %rdx
    mov %rbx, %rax
    jmp .Ltzf_done
.Ltzf_before_first:
    # Before the first transition: use type 0, valid until it.
    lea (%r8), %rdi
    call tz_be32s                 # rax = gmtoff
    mov %rax, %rbx                # rbx = offset
    lea (%r10), %rdi              # trans[0]
    cmp $8, %r11
    je .Ltzf_bf8
    call tz_be32s
    jmp .Ltzf_bf_have
.Ltzf_bf8:
    call tz_be64
.Ltzf_bf_have:
    mov %rax, %rdx                # rdx = trans[0]
    mov %rbx, %rax                # rax = offset
    jmp .Ltzf_done
.Ltzf_no_trans:
    # No transitions: type 0 covers all time.
    lea (%r8), %rdi
    call tz_be32s                 # rax = gmtoff
    mov $0x7fffffffffffffff, %rdx
    jmp .Ltzf_done
.Ltzf_done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.Ltzf_fail:
    xor %rax, %rax
    xor %rdx, %rdx
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# local_offset: the local timezone offset for a timestamp, from
# /etc/localtime, cached until the next transition so a long
# server run follows daylight saving without re-reading the file.
# In: rdi = timestamp (seconds since the epoch).
# Out: rax = offset in seconds (signed). Falls back to 0 (UTC)
# when the timezone file cannot be read.
local_offset:
    push %r12
    mov %rdi, %r12                # r12 = timestamp
    cmpq $0, tz_cache_ok(%rip)
    je .Llo_miss
    mov tz_cache_until(%rip), %rax
    cmp %rax, %r12
    jge .Llo_miss                 # timestamp reached the next transition
    mov tz_cache_offset(%rip), %rax
    pop %r12
    ret
.Llo_miss:
    mov %r12, %rdi
    call tz_offset_for            # rax = offset, rdx = next transition
    test %rdx, %rdx
    je .Llo_fail                  # parse failed: fall back to UTC
    mov %rax, tz_cache_offset(%rip)
    mov %rdx, tz_cache_until(%rip)
    movq $1, tz_cache_ok(%rip)
    pop %r12
    ret
.Llo_fail:
    xor %rax, %rax
    pop %r12
    ret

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

# ==================================================================
# Dates: adding and subtracting days and years, days between,
# before and after, formatting, weekday. Added Dec 8, 2026.
# A date is written as it is, YYYY-MM-DD, like 2026-12-07: a
# value, not arithmetic. The month and day may be written with
# one digit (2026-2-7); Format pads them to two. Dates run from
# 0001-01-01 to 9999-12-31; anything outside that range, or any
# day that is not on the calendar, is not a date. Leap years
# follow the calendar rule: divisible by 4, unless by 100,
# unless also by 400. A failed date command gives neither AND
# prints its message, and the list is unchanged, like any failed
# command. This section does not touch the server path, the HTTP
# client, the crypto code, the database code, or the fork code.
# ==================================================================
    .section .bss
    .align 8
# date_parse_y/m/d: the last date date_parse read, on success.
date_parse_y:
    .skip 8
date_parse_m:
    .skip 8
date_parse_d:
    .skip 8
# date_ord1/date_ord2: ordinals found while comparing two dates.
date_ord1:
    .skip 8
date_ord2:
    .skip 8
# date_word_buf: one word lowercased, for comparing unit and
# direction words (day, days, year, years, before, after).
date_word_buf:
    .skip 64
    .section .text

# date_is_leap: is this a leap year?
# In: rdi = the year. Out: rax = 1 when leap, 0 when not.
date_is_leap:
    mov %rdi, %rax
    xor %rdx, %rdx
    mov $4, %rcx
    div %rcx
    test %rdx, %rdx
    jne .Ldil_no
    mov %rdi, %rax
    xor %rdx, %rdx
    mov $100, %rcx
    div %rcx
    test %rdx, %rdx
    jne .Ldil_yes
    mov %rdi, %rax
    xor %rdx, %rdx
    mov $400, %rcx
    div %rcx
    test %rdx, %rdx
    jne .Ldil_no
.Ldil_yes:
    mov $1, %rax
    ret
.Ldil_no:
    xor %rax, %rax
    ret

# date_days_in_month: how many days this month has.
# In: rdi = the year, rsi = the month (1-12). Out: rax = the count.
date_days_in_month:
    push %rbx
    cmp $2, %rsi
    je .Ldim_feb
    cmp $4, %rsi
    je .Ldim_30
    cmp $6, %rsi
    je .Ldim_30
    cmp $9, %rsi
    je .Ldim_30
    cmp $11, %rsi
    je .Ldim_30
    mov $31, %rax
    pop %rbx
    ret
.Ldim_30:
    mov $30, %rax
    pop %rbx
    ret
.Ldim_feb:
    mov %rdi, %rbx
    call date_is_leap
    test %rax, %rax
    jne .Ldim_leap
    mov $28, %rax
    pop %rbx
    ret
.Ldim_leap:
    mov $29, %rax
    pop %rbx
    ret

# date_parse: read a date word as year, month, day.
# In: rdi = text pointer, rsi = length.
# Out: rax = 1 when it is a date (date_parse_y/m/d hold it),
# 0 when not: the wrong shape, a year outside 1-9999, a month
# outside 1-12, or a day the month does not have (2026-02-30,
# 1900-02-29). The year is 1-4 digits, the month and day 1-2.
date_parse:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = text
    mov %rsi, %r13                # r13 = length
    xor %r14, %r14                # r14 = position
    xor %r15, %r15                # r15 = value being built
    xor %rbx, %rbx                # rbx = digits in this part
    # The year: digits until '-'.
.Ldp_year:
    cmp %r13, %r14
    jae .Ldp_no
    movzbq (%r12,%r14,1), %rax
    cmp $'-', %rax
    je .Ldp_year_done
    cmp $'0', %rax
    jb .Ldp_no
    cmp $'9', %rax
    ja .Ldp_no
    sub $'0', %rax
    imul $10, %r15
    add %rax, %r15
    inc %rbx
    inc %r14
    jmp .Ldp_year
.Ldp_year_done:
    cmp $1, %rbx
    jb .Ldp_no
    cmp $4, %rbx
    ja .Ldp_no
    cmp $1, %r15
    jb .Ldp_no
    mov %r15, date_parse_y(%rip)
    inc %r14                      # skip '-'
    xor %r15, %r15
    xor %rbx, %rbx
    # The month: digits until '-'.
.Ldp_month:
    cmp %r13, %r14
    jae .Ldp_no
    movzbq (%r12,%r14,1), %rax
    cmp $'-', %rax
    je .Ldp_month_done
    cmp $'0', %rax
    jb .Ldp_no
    cmp $'9', %rax
    ja .Ldp_no
    sub $'0', %rax
    imul $10, %r15
    add %rax, %r15
    inc %rbx
    inc %r14
    jmp .Ldp_month
.Ldp_month_done:
    cmp $1, %rbx
    jb .Ldp_no
    cmp $2, %rbx
    ja .Ldp_no
    cmp $1, %r15
    jb .Ldp_no
    cmp $12, %r15
    ja .Ldp_no
    mov %r15, date_parse_m(%rip)
    inc %r14                      # skip '-'
    xor %r15, %r15
    xor %rbx, %rbx
    # The day: digits until the end.
.Ldp_day:
    cmp %r13, %r14
    jae .Ldp_day_done
    movzbq (%r12,%r14,1), %rax
    cmp $'0', %rax
    jb .Ldp_no
    cmp $'9', %rax
    ja .Ldp_no
    sub $'0', %rax
    imul $10, %r15
    add %rax, %r15
    inc %rbx
    inc %r14
    jmp .Ldp_day
.Ldp_day_done:
    cmp $1, %rbx
    jb .Ldp_no
    cmp $2, %rbx
    ja .Ldp_no
    cmp %r13, %r14
    jne .Ldp_no
    # The day must exist in the month.
    mov date_parse_y(%rip), %rdi
    mov date_parse_m(%rip), %rsi
    push %r15
    call date_days_in_month       # rax = days in the month
    pop %r15
    cmp $1, %r15
    jb .Ldp_no
    cmp %rax, %r15
    ja .Ldp_no
    mov %r15, date_parse_d(%rip)
    mov $1, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.Ldp_no:
    xor %rax, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# date_shape: does this word look like a date (digits, '-', digits,
# '-', digits, nothing else)? A word that looks like a date but is
# not one (2026-02-30) fails with its own message, instead of
# being passed over as if it were filler.
# In: rdi = text pointer, rsi = length. Out: rax = 1 or 0.
date_shape:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    xor %rbx, %rbx                # rbx = dashes seen
    xor %rax, %rax                # rax = position
.Lds_loop:
    cmp %r13, %rax
    jae .Lds_done
    movzbq (%r12,%rax,1), %rcx
    cmp $'-', %rcx
    je .Lds_dash
    cmp $'0', %rcx
    jb .Lds_no
    cmp $'9', %rcx
    ja .Lds_no
    inc %rax
    jmp .Lds_loop
.Lds_dash:
    # A dash must have a digit on both sides.
    test %rax, %rax
    je .Lds_no
    # The previous byte must be a digit.
    mov %rax, %rcx
    dec %rcx
    movzbq (%r12,%rcx,1), %rcx
    cmp $'0', %rcx
    jb .Lds_no
    cmp $'9', %rcx
    ja .Lds_no
    # The next byte must be a digit.
    mov %rax, %rcx
    inc %rcx
    cmp %r13, %rcx
    jae .Lds_no
    movzbq (%r12,%rcx,1), %rcx
    cmp $'0', %rcx
    jb .Lds_no
    cmp $'9', %rcx
    ja .Lds_no
    inc %rbx
    inc %rax
    jmp .Lds_loop
.Lds_done:
    cmp $2, %rbx
    jne .Lds_no
    mov $1, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lds_no:
    xor %rax, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret

# days_from_civil: days since 1970-01-01 for a date (Howard
# Hinnant's civil algorithm, the same one Python's _days_from_civil
# uses, and the inverse of civil_from_days above).
# In: rdi = year, rsi = month, rdx = day. Out: rax = the count.
# It can be negative (0001-01-01 is -719162).
days_from_civil:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdx, %r14                # r14 = the day (div spends rdx)
    # y = year - 1 when month <= 2.
    mov %rdi, %rax
    cmp $2, %rsi
    ja .Ldfc_y
    dec %rax
.Ldfc_y:
    # era = y / 400, yoe = the rest (y is never negative here:
    # year >= 1, and month <= 2 in year 1 gives y = 0).
    xor %rdx, %rdx
    mov $400, %rcx
    div %rcx
    mov %rax, %r12                # r12 = era
    mov %rdx, %r13                # r13 = yoe
    # mp = month - 3 when month > 2, else month + 9.
    cmp $2, %rsi
    ja .Ldfc_mp_after
    mov %rsi, %rax
    add $9, %rax
    jmp .Ldfc_mp
.Ldfc_mp_after:
    mov %rsi, %rax
    sub $3, %rax
.Ldfc_mp:                          # rax = mp
    # doy = (153*mp + 2) / 5 + day - 1.
    imul $153, %rax
    add $2, %rax
    xor %rdx, %rdx
    mov $5, %rcx
    div %rcx
    add %r14, %rax
    dec %rax
    mov %rax, %rbx                # rbx = doy
    # doe = yoe*365 + yoe/4 - yoe/100 + doy.
    mov %r13, %rax
    imul $365, %rax
    add %rbx, %rax
    mov %r13, %rcx
    shr $2, %rcx                  # yoe/4
    add %rcx, %rax
    mov %r13, %rcx
    mov %rax, %rbx                # save the total; div needs rax
    mov %r13, %rax
    xor %rdx, %rdx
    mov $100, %rcx
    div %rcx                      # rax = yoe/100
    mov %rbx, %rcx
    sub %rax, %rcx                # rcx = doe
    # era*146097 + doe - 719468.
    mov %r12, %rax
    imul $146097, %rax
    add %rcx, %rax
    sub $719468, %rax
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# date_format_buf: write a date as YYYY-MM-DD into a buffer.
# In: rdi = year, rsi = month, rdx = day, rcx = buffer (10 bytes).
# Writes exactly 10 bytes, no terminator.
date_format_buf:
    mov %rcx, %r8                 # r8 = buffer
    mov %rdx, %r9                 # r9 = the day (div spends rdx)
    # The year, four digits.
    mov %rdi, %rax
    xor %rdx, %rdx
    mov $1000, %rcx
    div %rcx
    add $'0', %rax
    movb %al, (%r8)
    mov %rdx, %rax
    xor %rdx, %rdx
    mov $100, %rcx
    div %rcx
    add $'0', %rax
    movb %al, 1(%r8)
    mov %rdx, %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    add $'0', %rax
    movb %al, 2(%r8)
    add $'0', %rdx
    movb %dl, 3(%r8)
    movb $'-', 4(%r8)
    # The month, two digits.
    mov %rsi, %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    add $'0', %rax
    movb %al, 5(%r8)
    add $'0', %rdx
    movb %dl, 6(%r8)
    movb $'-', 7(%r8)
    # The day, two digits.
    mov %r9, %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    add $'0', %rax
    movb %al, 8(%r8)
    add $'0', %rdx
    movb %dl, 9(%r8)
    ret

# date_make_value: make a date value from year, month, day.
# In: rdi = year, rsi = month, rdx = day.
# Out: rax = the new value (history "date", text YYYY-MM-DD).
date_make_value:
    push %rbx
    push %r12
    mov %rdi, %r12                # r12 = year (format spends rdi)
    lea scratch1(%rip), %rcx
    call date_format_buf          # rdi/rsi/rdx spent, r12 kept
    lea scratch1(%rip), %rdi
    mov $10, %rsi
    lea hist_date(%rip), %rdx
    call value_new_word
    pop %r12
    pop %rbx
    ret

# date_set_single: the working list becomes one value, and the
# last answer too. In: rdi = the value.
date_set_single:
    mov cur_items(%rip), %rax
    mov %rdi, (%rax)
    movq $1, cur_count(%rip)
    mov %rdi, last_ans(%rip)
    ret

# date_fail_msg: a failed date command with a whole message.
# In: rsi = the message (null-terminated). Sets neither, prints
# the message and a newline. The list is unchanged. The message
# pointer is saved across set_last_answer_neither: that call
# spends rsi (value_new_word takes its text in rsi).
date_fail_msg:
    push %rsi
    call set_last_answer_neither
    pop %rsi
    call print_cstr
    call print_newline
    ret

# date_fail_not: a failed date command with a bad date word.
# In: rdi = the word pointer, rsi = its length. Prints
# "I do not understand the date: <word> is not a date".
date_fail_not:
    push %rbx
    push %r12
    mov %rdi, %r12
    mov %rsi, %rbx
    call set_last_answer_neither
    lea msg_date_not(%rip), %rsi
    call print_cstr
    mov %r12, %rsi
    mov %rbx, %rdx
    call print_str
    lea msg_date_not_date(%rip), %rsi
    call print_cstr
    call print_newline
    pop %r12
    pop %rbx
    ret

# date_from_list: the first date in the working list, if any.
# Out: rax = 1 when found (date_parse_y/m/d hold it), 0 when not.
# An item whose whole text is one date word counts; anything else
# is skipped.
date_from_list:
    push %rbx
    push %r12
    push %r13
    xor %rbx, %rbx                # rbx = item index
.Ldfl_loop:
    cmp cur_count(%rip), %rbx
    jae .Ldfl_no
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %rbx
    call value_text               # rax = text length
    pop %rbx
    mov %rax, %r12                # r12 = length
    lea scratch1(%rip), %rdi
    mov %r12, %rsi
    push %rbx
    call date_parse
    pop %rbx
    test %rax, %rax
    jne .Ldfl_yes
    inc %rbx
    jmp .Ldfl_loop
.Ldfl_yes:
    mov $1, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
.Ldfl_no:
    xor %rax, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret

# date_two_from_list: the first two dates in the working list.
# Out: rax = how many were found (0, 1, or 2); date_ord1 and
# date_ord2 hold their ordinals, in order.
date_two_from_list:
    push %rbx
    push %r12
    push %r13
    push %r14
    xor %rbx, %rbx                # rbx = item index
    xor %r14, %r14                # r14 = dates found so far
.Ldtfl_loop:
    cmp cur_count(%rip), %rbx
    jae .Ldtfl_done
    cmp $2, %r14
    jae .Ldtfl_done
    mov cur_items(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea scratch1(%rip), %rsi
    mov $SCRATCH_SIZE, %rdx
    push %rbx
    push %r14
    call value_text
    pop %r14
    pop %rbx
    mov %rax, %r12
    lea scratch1(%rip), %rdi
    mov %r12, %rsi
    push %rbx
    push %r14
    call date_parse
    pop %r14
    pop %rbx
    test %rax, %rax
    je .Ldtfl_next
    mov date_parse_y(%rip), %rdi
    mov date_parse_m(%rip), %rsi
    mov date_parse_d(%rip), %rdx
    push %rbx
    push %r14
    call days_from_civil
    pop %r14
    pop %rbx
    cmp $0, %r14
    jne .Ldtfl_second
    mov %rax, date_ord1(%rip)
    jmp .Ldtfl_count
.Ldtfl_second:
    mov %rax, date_ord2(%rip)
.Ldtfl_count:
    inc %r14
.Ldtfl_next:
    inc %rbx
    jmp .Ldtfl_loop
.Ldtfl_done:
    mov %r14, %rax
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# date_word_is_unit: is this word day(s) or year(s)?
# In: rdi = word pointer, rsi = length. Out: rax = 0 when neither,
# 1 when day/days, 2 when year/years. The word is lowercased first,
# so "Days" counts the same as "days".
date_word_is_unit:
    push %rbx
    lea date_word_buf(%rip), %rdx
    push %rdx
    call lower_copy
    pop %rbx
    lea date_word_buf(%rip), %rdi
    lea str_day(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Ldwiu_day
    lea date_word_buf(%rip), %rdi
    lea str_days(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Ldwiu_day
    lea date_word_buf(%rip), %rdi
    lea str_year(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Ldwiu_year
    lea date_word_buf(%rip), %rdi
    lea str_years(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Ldwiu_year
    xor %rax, %rax
    pop %rbx
    ret
.Ldwiu_day:
    mov $1, %rax
    pop %rbx
    ret
.Ldwiu_year:
    mov $2, %rax
    pop %rbx
    ret

# date_shift_form: is this Add/Subtract of days or years? The
# first rest word is a whole number and the second is day(s) or
# year(s): "Add 30 days to 2026-12-07". Out: rax = 1 or 0.
date_shift_form:
    push %rbx
    push %r12
    cmpq $2, d_nwords(%rip)
    jb .Ldsf_no
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    call atoi_word                # rax = number, rdx = 1 or 0
    test %rdx, %rdx
    je .Ldsf_no
    lea d_words_ptr(%rip), %rax
    mov 8(%rax), %rdi
    lea d_words_len(%rip), %rax
    mov 8(%rax), %rsi
    call date_word_is_unit
    test %rax, %rax
    je .Ldsf_no
    mov $1, %rax
    pop %r12
    pop %rbx
    ret
.Ldsf_no:
    xor %rax, %rax
    pop %r12
    pop %rbx
    ret

# date_shift: add or subtract days or years. Entered through
# date_add_entry (sign +1) or date_sub_entry (sign -1).
# The rest words are "N days|years [to|from DATE]": the number is
# the first word, the unit the second, the date the first
# date-shaped word after them, or the first date in the list.
# The result replaces the list with the one date, and is the last
# answer too. See the Python _date_shift for the failures.
date_add_entry:
    mov $1, %rdi
    jmp date_shift
date_sub_entry:
    mov $-1, %rdi
    jmp date_shift
date_shift:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rdi, %r12                # r12 = the sign (+1 or -1)
    # The number: the first word, a whole number.
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rsi
    call atoi_word
    test %rdx, %rdx
    je .Lds_nonum
    mov %rax, %r13                # r13 = the count
    # A number with more than nine digits past the sign and the
    # leading zeros is out of range whatever atoi wrapped to.
    lea d_words_ptr(%rip), %rax
    mov (%rax), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax), %rcx
    xor %rdx, %rdx
    movzbq (%rdi), %rax
    cmp $'-', %rax
    je .Lds_sign
    cmp $'+', %rax
    jne .Lds_zeros
.Lds_sign:
    inc %rdx
.Lds_zeros:
    cmp %rcx, %rdx
    jae .Lds_digits_done
    cmpb $'0', (%rdi,%rdx,1)
    jne .Lds_digits_done
    inc %rdx
    jmp .Lds_zeros
.Lds_digits_done:
    mov %rcx, %rax
    sub %rdx, %rax
    cmp $9, %rax
    ja .Lds_range
    # The unit: the second word, day(s) or year(s).
    lea d_words_ptr(%rip), %rax
    mov 8(%rax), %rdi
    lea d_words_len(%rip), %rax
    mov 8(%rax), %rsi
    call date_word_is_unit
    mov %rax, %r14                # r14 = 1 days, 2 years
    # The date: the first date-shaped word from word 2 on. A
    # shaped word that is not a date fails with its own message.
    xor %rbx, %rbx                # rbx = word index, from 2
    mov $2, %rbx
.Lds_scan:
    cmp d_nwords(%rip), %rbx
    jae .Lds_from_list
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    push %rbx
    push %r12
    push %r13
    push %r14
    call date_shape
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    je .Lds_scan_next
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    push %rbx
    push %r12
    push %r13
    push %r14
    call date_parse
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    test %rax, %rax
    je .Lds_bad_date
    jmp .Lds_have_date
.Lds_scan_next:
    inc %rbx
    jmp .Lds_scan
.Lds_bad_date:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    call date_fail_not
    jmp .Lds_ret
.Lds_from_list:
    call date_from_list
    test %rax, %rax
    je .Lds_nodate
.Lds_have_date:
    mov date_parse_y(%rip), %r15  # r15 = year
    mov date_parse_m(%rip), %rbp  # rbp = month (kept across calls)
    # The day goes in a stack slot: date_days_in_month and
    # days_from_civil both spend the registers.
    mov date_parse_d(%rip), %rax
    push %rax
    cmp $1, %r14
    je .Lds_days
    # Years: year += sign * count, clamped to 1..9999; Feb 29
    # becomes Feb 28 when the target year is not a leap year.
    mov %r13, %rax
    imul %r12, %rax
    add %rax, %r15
    cmp $1, %r15
    jb .Lds_range_pop
    cmp $9999, %r15
    ja .Lds_range_pop
    mov %r15, %rdi
    mov %rbp, %rsi
    call date_days_in_month
    mov (%rsp), %rcx
    cmp %rax, %rcx
    jbe .Lds_year_done
    mov %rax, (%rsp)
.Lds_year_done:
    mov %r15, %rdi
    mov %rbp, %rsi
    mov (%rsp), %rdx
    call date_make_value
    add $8, %rsp
    mov %rax, %rdi
    call date_set_single
    jmp .Lds_ret
.Lds_days:
    # Days: ordinal += sign * count, clamped to the range
    # 0001-01-01..9999-12-31, then back through civil_from_days.
    mov %r15, %rdi
    mov %rbp, %rsi
    mov (%rsp), %rdx
    call days_from_civil
    mov %r13, %rcx
    imul %r12, %rcx
    add %rcx, %rax
    cmp $-719162, %rax
    jl .Lds_range_pop
    cmp $2932896, %rax
    jg .Lds_range_pop
    mov %rax, %rdi
    call civil_from_days          # fills date_year/month/day
    add $8, %rsp
    mov date_year(%rip), %rdi
    mov date_month(%rip), %rsi
    mov date_day(%rip), %rdx
    call date_make_value
    mov %rax, %rdi
    call date_set_single
    jmp .Lds_ret
.Lds_range_pop:
    add $8, %rsp
.Lds_range:
    lea msg_date_range(%rip), %rsi
    call date_fail_msg
    jmp .Lds_ret
.Lds_nonum:
    cmp $1, %r12
    je .Lds_nonum_add
    lea msg_sub_needs_number(%rip), %rsi
    call date_fail_msg
    jmp .Lds_ret
.Lds_nonum_add:
    lea msg_add_needs_number(%rip), %rsi
    call date_fail_msg
    jmp .Lds_ret
.Lds_nodate:
    cmp $1, %r12
    je .Lds_nodate_add
    lea msg_sub_needs_date(%rip), %rsi
    call date_fail_msg
    jmp .Lds_ret
.Lds_nodate_add:
    lea msg_add_needs_date(%rip), %rsi
    call date_fail_msg
    jmp .Lds_ret
.Lds_ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cmd_subtract_fn: Subtract N days/years from [date]. Subtract has
# no other form: without a number of days or years it fails.
cmd_subtract_fn:
    push %rbx
    push %r12
    call date_shift_form
    test %rax, %rax
    je .Lsub_bad
    pop %r12
    pop %rbx
    jmp date_sub_entry
.Lsub_bad:
    lea msg_sub_needs_number(%rip), %rsi
    call date_fail_msg
    pop %r12
    pop %rbx
    ret

# cmd_days_fn: Days between two dates, the second minus the first.
# The dates are the first two date-shaped words after Days, or the
# first two dates in the list. The result is the one number, and
# the last answer too.
cmd_days_fn:
    push %rbx
    push %r12
    push %r13
    push %r14
    xor %rbx, %rbx                # rbx = word index
    xor %r14, %r14                # r14 = dates found so far
.Ldays_scan:
    cmp d_nwords(%rip), %rbx
    jae .Ldays_from_list
    cmp $2, %r14
    jae .Ldays_have
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    push %rbx
    push %r14
    call date_shape
    pop %r14
    pop %rbx
    test %rax, %rax
    je .Ldays_next
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    push %rbx
    push %r14
    call date_parse
    pop %r14
    pop %rbx
    test %rax, %rax
    je .Ldays_bad
    mov date_parse_y(%rip), %rdi
    mov date_parse_m(%rip), %rsi
    mov date_parse_d(%rip), %rdx
    push %rbx
    push %r14
    call days_from_civil
    pop %r14
    pop %rbx
    cmp $0, %r14
    jne .Ldays_second
    mov %rax, date_ord1(%rip)
    jmp .Ldays_count
.Ldays_second:
    mov %rax, date_ord2(%rip)
.Ldays_count:
    inc %r14
.Ldays_next:
    inc %rbx
    jmp .Ldays_scan
.Ldays_bad:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    call date_fail_not
    jmp .Ldays_ret
.Ldays_from_list:
    cmp $2, %r14
    jae .Ldays_have
    # Too few dates in the words: the list's dates are used
    # instead, the same as Python (the word dates are dropped).
    call date_two_from_list
    cmp $2, %rax
    jb .Ldays_need
    jmp .Ldays_have
.Ldays_have:
    mov date_ord2(%rip), %rax
    sub date_ord1(%rip), %rax
    mov %rax, %rdi
    call int_value
    mov %rax, %rdi
    call date_set_single
    jmp .Ldays_ret
.Ldays_need:
    lea msg_days_needs(%rip), %rsi
    call date_fail_msg
.Ldays_ret:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# date_one: one date for Format and Weekday: the first date-shaped
# word after the command, or the first date in the list.
# In: rsi = the "needs a date" message (null-terminated).
# Out: rax = 1 with the date in date_parse_y/m/d, or 0 after failing
# (neither AND the message, list unchanged).
date_one:
    push %rbx
    push %r12
    mov %rsi, %r12                # r12 = the needs-a-date message
    xor %rbx, %rbx                # rbx = word index
.Ldone_scan:
    cmp d_nwords(%rip), %rbx
    jae .Ldone_from_list
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    push %rbx
    push %r12
    call date_shape
    pop %r12
    pop %rbx
    test %rax, %rax
    je .Ldone_next
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    push %rbx
    push %r12
    call date_parse
    pop %r12
    pop %rbx
    test %rax, %rax
    je .Ldone_bad
    mov $1, %rax
    pop %r12
    pop %rbx
    ret
.Ldone_next:
    inc %rbx
    jmp .Ldone_scan
.Ldone_bad:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    call date_fail_not
    xor %rax, %rax
    pop %r12
    pop %rbx
    ret
.Ldone_from_list:
    call date_from_list
    test %rax, %rax
    jne .Ldone_yes
    mov %r12, %rsi
    call date_fail_msg
    xor %rax, %rax
    pop %r12
    pop %rbx
    ret
.Ldone_yes:
    mov $1, %rax
    pop %r12
    pop %rbx
    ret

# cmd_format_fn: Format [date] as plain text, YYYY-MM-DD. The date
# is the first date-shaped word, or the first date in the list.
# The result replaces the list with the one date text, and is the
# last answer too.
cmd_format_fn:
    push %rbx
    lea msg_format_needs(%rip), %rsi
    call date_one
    test %rax, %rax
    je .Lfmt_ret
    mov date_parse_y(%rip), %rdi
    mov date_parse_m(%rip), %rsi
    mov date_parse_d(%rip), %rdx
    call date_make_value
    mov %rax, %rdi
    call date_set_single
.Lfmt_ret:
    pop %rbx
    ret

# cmd_weekday_fn: Weekday [date] gives the day of the week. The
# date is the first date-shaped word, or the first date in the
# list. 1970-01-01 was a Thursday, and the ordinal counts from it,
# so (ordinal + 3) % 7 is Monday = 0.
cmd_weekday_fn:
    push %rbx
    push %r12
    lea msg_weekday_needs(%rip), %rsi
    call date_one
    test %rax, %rax
    je .Lwk_ret
    mov date_parse_y(%rip), %rdi
    mov date_parse_m(%rip), %rsi
    mov date_parse_d(%rip), %rdx
    call days_from_civil
    add $3, %rax
    mov $7, %rcx
    cqo
    idiv %rcx                     # rdx = remainder, may be negative
    test %rdx, %rdx
    jns .Lwk_index
    add $7, %rdx
.Lwk_index:
    lea weekday_ptrs(%rip), %rax
    mov (%rax,%rdx,8), %rdi
    lea weekday_lens(%rip), %rax
    mov (%rax,%rdx,8), %rsi
    lea hist_date(%rip), %rdx
    call value_new_word
    mov %rax, %rdi
    call date_set_single
.Lwk_ret:
    pop %r12
    pop %rbx
    ret

# .Lask_is: Is one date before or after another? Entered from ask
# when the first word is "is". The question's words are in
# w_ptr/w_len/w_count; the question text (without '?') is in r12
# (pointer) and r13 (length), saved by ask. "Is DATE before DATE?"
# and "Is DATE after DATE?" use the dates in the question; "Is
# before?" and "Is after?" use the first two dates in the list.
# Anything else is a bare question and shows the list, as before.
# An invalid date, or no dates to compare, fails: neither AND the
# message, and the list is unchanged.
.Lask_is:
    push %r12
    push %r13
    push %r14
    push %r15
    # Find "before" or "after" among the words (word 1 on).
    # r15 = 0 before, 1 after, -1 neither.
    mov $-1, %r15
    mov $1, %rbx
.Lai_dir:
    cmp w_count(%rip), %rbx
    jae .Lai_nodir
    lea w_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea w_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    lea date_word_buf(%rip), %rdx
    call lower_copy
    lea date_word_buf(%rip), %rdi
    lea str_before(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lai_before
    lea date_word_buf(%rip), %rdi
    lea str_after(%rip), %rsi
    call streq
    test %rax, %rax
    jne .Lai_after
    inc %rbx
    jmp .Lai_dir
.Lai_before:
    mov $0, %r15
    jmp .Lai_dates
.Lai_after:
    mov $1, %r15
    jmp .Lai_dates
.Lai_nodir:
    # No before/after: a bare question, show the list.
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    jmp .Lask_show
.Lai_dates:
    # The dates: the date-shaped words in the question (word 1 on).
    xor %r14, %r14                # r14 = dates found so far
    mov $1, %rbx
.Lai_scan:
    cmp w_count(%rip), %rbx
    jae .Lai_from_list
    cmp $2, %r14
    jae .Lai_have
    lea w_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea w_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    push %rbx
    push %r14
    push %r15
    call date_shape
    pop %r15
    pop %r14
    pop %rbx
    test %rax, %rax
    je .Lai_next
    lea w_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea w_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    push %rbx
    push %r14
    push %r15
    call date_parse
    pop %r15
    pop %r14
    pop %rbx
    test %rax, %rax
    je .Lai_bad
    mov date_parse_y(%rip), %rdi
    mov date_parse_m(%rip), %rsi
    mov date_parse_d(%rip), %rdx
    push %rbx
    push %r14
    push %r15
    call days_from_civil
    pop %r15
    pop %r14
    pop %rbx
    cmp $0, %r14
    jne .Lai_second
    mov %rax, date_ord1(%rip)
    jmp .Lai_count
.Lai_second:
    mov %rax, date_ord2(%rip)
.Lai_count:
    inc %r14
.Lai_next:
    inc %rbx
    jmp .Lai_scan
.Lai_bad:
    lea w_ptr(%rip), %rax
    mov (%rax,%rbx,8), %rdi
    lea w_len(%rip), %rax
    mov (%rax,%rbx,8), %rsi
    call date_fail_not
    jmp .Lai_done
.Lai_from_list:
    cmp $2, %r14
    jae .Lai_have
    # Too few dates in the question: the list's dates are used
    # instead, the same as Python.
    call date_two_from_list
    cmp $2, %rax
    jb .Lai_need
    jmp .Lai_have
.Lai_have:
    # before: true when first < second. after: true when first >
    # second. Branch on the direction first, so the compare's
    # flags are still live for the jump.
    cmp $0, %r15
    je .Lai_before_cmp
    mov date_ord1(%rip), %rax
    cmp date_ord2(%rip), %rax
    jg .Lai_true
    jmp .Lai_false
.Lai_before_cmp:
    mov date_ord1(%rip), %rax
    cmp date_ord2(%rip), %rax
    jl .Lai_true
    jmp .Lai_false
.Lai_true:
    lea str_true(%rip), %rsi
    call print_cstr
    call print_newline
    lea str_true(%rip), %rdi
    mov $4, %rsi
    lea hist_logic(%rip), %rdx
    call set_last_answer_text
    jmp .Lai_done
.Lai_false:
    lea str_false(%rip), %rsi
    call print_cstr
    call print_newline
    lea str_false(%rip), %rdi
    mov $5, %rsi
    lea hist_logic(%rip), %rdx
    call set_last_answer_text
    jmp .Lai_done
.Lai_need:
    # No dates to compare: "I do not understand: Is <text>?"
    call set_last_answer_neither
    lea msg_is_prefix(%rip), %rsi
    call print_cstr
    # The pushed registers, from rsp up: r15, r14, r13, r12.
    mov 24(%rsp), %rsi            # r12 = the question text
    mov 16(%rsp), %rdx            # r13 = its length
    call print_str
    mov $'?', %rdi
    call print_char
    call print_newline
.Lai_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    jmp .Lask_done

