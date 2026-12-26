# rt-helpers.s: small routines the compiled code calls, which the
# seed interpreter never needed as separate routines because its
# line runner did the work inline. These are kept apart from
# runtime.s so that re-extracting runtime.s from the seed never
# wipes them out. They are assembled and linked together with
# runtime.s by build.sh.
#
# The compiler emits, for each directive line, a call to
# rt_setup_words (to fill in the word tables) and then a call to
# the command routine itself. That is the compiled equivalent of
# what run_line did for a directive: split the line, find which
# rest words are in the list, join the rest words, then dispatch.
# Here the split is done at compile time (the words table is in
# the data section), and only the found-words scan and the join
# run at run time, because the list contents are only known then.

    .section .text

# rt_setup_words: set up a directive's words from a table.
# In: rdi = pointer to the words table, rsi = number of rest words.
# The table holds, for each rest word, its text pointer and its
# length, as two 8-byte values one after the other (interleaved):
#   ptr1, len1, ptr2, len2, ...
# Out: d_words_ptr/len hold the rest words, d_nwords their count,
# d_found_ptr/len hold the rest words that appear in the working
# list, d_nfound their count, d_rest holds the rest words joined
# with single spaces, d_rest_len its length. This matches run_line
# exactly, so every command routine sees the same setup it always
# did. It preserves the caller's registers (it only uses
# caller-saved registers itself, and word_in_list preserves the
# callee-saved ones it needs).
    .globl rt_setup_words
rt_setup_words:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12                # r12 = table pointer
    mov %rsi, %r13                # r13 = number of words
    mov %r13, d_nwords(%rip)
    # Copy the pointers and lengths into d_words_ptr/len.
    xor %r14, %r14                # r14 = index
.Lrsw_copy:
    cmp %r13, %r14
    jae .Lrsw_copied
    mov %r14, %rax
    shl $4, %rax                  # rax = index * 16 (two 8-byte slots)
    mov (%r12,%rax,1), %rbx       # rbx = the word's text pointer
    mov 8(%r12,%rax,1), %rcx      # rcx = the word's length
    lea d_words_ptr(%rip), %rax
    mov %rbx, (%rax,%r14,8)
    lea d_words_len(%rip), %rax
    mov %rcx, (%rax,%r14,8)
    inc %r14
    jmp .Lrsw_copy
.Lrsw_copied:
    # The found words: rest words that appear in the list.
    xor %r15, %r15                # r15 = found count
    xor %r14, %r14                # r14 = index
.Lrsw_find:
    cmp %r13, %r14
    jae .Lrsw_found
    lea d_words_ptr(%rip), %rax
    mov (%rax,%r14,8), %rdi
    lea d_words_len(%rip), %rax
    mov (%rax,%r14,8), %rsi
    push %r13
    push %r14
    push %r15
    call word_in_list
    pop %r15
    pop %r14
    pop %r13
    test %rax, %rax
    je .Lrsw_not_found
    lea d_words_ptr(%rip), %rax
    mov (%rax,%r14,8), %rdi
    lea d_found_ptr(%rip), %rax
    mov %rdi, (%rax,%r15,8)
    lea d_words_len(%rip), %rax
    mov (%rax,%r14,8), %rdi
    lea d_found_len(%rip), %rax
    mov %rdi, (%rax,%r15,8)
    inc %r15
.Lrsw_not_found:
    inc %r14
    jmp .Lrsw_find
.Lrsw_found:
    mov %r15, d_nfound(%rip)
    # Join the rest words with single spaces into d_rest.
    lea d_rest(%rip), %rdi
    xor %r15, %r15                # r15 = length so far
    xor %r14, %r14                # r14 = index
.Lrsw_join:
    cmp %r13, %r14
    jae .Lrsw_joined
    test %r14, %r14
    je .Lrsw_join_word
    movb $' ', (%rdi,%r15,1)
    inc %r15
.Lrsw_join_word:
    lea d_words_ptr(%rip), %rax
    mov (%rax,%r14,8), %rsi
    lea d_words_len(%rip), %rax
    mov (%rax,%r14,8), %rdx
    push %rcx
    push %rdi
    push %r14
    push %r15
    lea (%rdi,%r15,1), %rdi
    call memcpy
    pop %r15
    pop %r14
    pop %rdi
    pop %rcx
    add %rdx, %r15
    inc %r14
    jmp .Lrsw_join
.Lrsw_joined:
    mov %r15, d_rest_len(%rip)
    movb $0, (%rdi,%r15,1)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# rt_set_one: make the working list one value.
# In: rdi = the value. Out: cur_items[0] is the value, cur_count
# is 1. Used for a quoted string line, which is a one-word list.
    .globl rt_set_one
rt_set_one:
    mov cur_items(%rip), %rax
    mov %rdi, (%rax)
    movq $1, cur_count(%rip)
    ret

# cmd_run_fn: Run the next line on the target list.
# This is the seed interpreter's cmd_run_fn, copied verbatim, with
# one change: the seed's run_one_line (the whole line runner, part
# of the driver that extract-runtime.py removes) is replaced by
# rt_run_one_line below, a minimal dispatcher that only handles the
# lines the compiler itself ever Runs: an arithmetic question
# ("A - B =?", used by sub.t; "A + B =?", used by emit-sum.t's
# pos update), an Open directive ("Open <file>", used by
# emit-inline.t's computed open), a Find directive ("Find <word>",
# used by the subroutine registry lookup), and a plain question.
# Any other line prints a message and gives neither, instead of
# running. A compiled program never needs more: the compiler's own
# Run uses are exactly those shapes, and a target program's Run
# of anything else is out of scope for the compiler (Stage 2
# README). The target/rest bookkeeping is the seed's own, so the
# working list after a Run has the shape emit-inline.t expects:
# the new target first as one nested item, then the remaining lines.
#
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
    call rt_run_one_line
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

# rt_run_one_line: run one line, the minimal line runner for Run.
# In: rdi = line pointer, rsi = line length, rbx = comment flag
# (1 while inside a multi-line comment, 0 otherwise), exactly as
# the seed's run_one_line took them. Out: rbx is the updated flag.
# The line is trimmed first. A comment line is skipped and the flag
# updated, as run_one_line did. Otherwise:
#   ends with "=?": ask_math on the line without "=?"
#   ends with "?": ask on the line without "?"
#   starts with "Open ": cmd_open_fn on the filename after "Open "
#   starts with "Find ": cmd_find_fn on the word after "Find "
#   anything else: a message, and the last answer becomes neither.
    .globl rt_run_one_line
rt_run_one_line:
    push %r12
    push %r13
    mov %rdi, %r12
    mov %rsi, %r13
    call trim
    mov %rax, %r12
    mov %rdx, %r13
    test %r13, %r13
    je .Lrr_done
    # Comment handling, as in run_one_line: while in a comment, skip
    # until a line ends with '!'. A lowercase start begins a comment
    # unless the line ends with '?' (a question).
    test %rbx, %rbx
    je .Lrr_not_comment
    movzbq -1(%r12,%r13,1), %rax
    cmp $'!', %rax
    jne .Lrr_done
    xor %rbx, %rbx
    jmp .Lrr_done
.Lrr_not_comment:
    movzbq (%r12), %rax
    mov %rax, %rdi
    call is_lower
    test %rax, %rax
    je .Lrr_dispatch
    movzbq -1(%r12,%r13,1), %rax
    cmp $'?', %rax
    je .Lrr_dispatch
    movzbq -1(%r12,%r13,1), %rax
    cmp $'!', %rax
    je .Lrr_done
    mov $1, %rbx
    jmp .Lrr_done
.Lrr_dispatch:
    # Arithmetic question: ends with "=?". Ask it without the "=?"
    cmp $2, %r13
    jb .Lrr_not_math
    movzbq -1(%r12,%r13,1), %rax
    cmp $'?', %rax
    jne .Lrr_not_math
    movzbq -2(%r12,%r13,1), %rax
    cmp $'=', %rax
    jne .Lrr_question
    mov %r12, %rdi
    mov %r13, %rsi
    sub $2, %rsi
    call ask_math
    jmp .Lrr_done
.Lrr_not_math:
    # Plain question: ends with '?'. Ask it without the '?'.
    movzbq -1(%r12,%r13,1), %rax
    cmp $'?', %rax
    jne .Lrr_open
.Lrr_question:
    mov %r12, %rdi
    mov %r13, %rsi
    dec %rsi
    call ask
    jmp .Lrr_done
.Lrr_open:
    # Open directive: "Open <filename>". The filename is the text
    # after "Open ", with leading spaces skipped. Set it up as the
    # one rest word and call cmd_open_fn.
    cmp $6, %r13
    jb .Lrr_unknown
    # First four bytes must be "open", any case; fifth a space.
    movzbq (%r12), %rax
    mov %rax, %rdi
    call lower_byte
    cmp $'o', %rax
    jne .Lrr_find
    movzbq 1(%r12), %rax
    mov %rax, %rdi
    call lower_byte
    cmp $'p', %rax
    jne .Lrr_unknown
    movzbq 2(%r12), %rax
    mov %rax, %rdi
    call lower_byte
    cmp $'e', %rax
    jne .Lrr_unknown
    movzbq 3(%r12), %rax
    mov %rax, %rdi
    call lower_byte
    cmp $'n', %rax
    jne .Lrr_unknown
    movzbq 4(%r12), %rax
    cmp $' ', %rax
    jne .Lrr_unknown
    # Skip spaces after "Open".
    lea 5(%r12), %rax
    mov %r13, %rdx
    sub $5, %rdx
.Lrr_skip_space:
    test %rdx, %rdx
    je .Lrr_unknown
    movzbq (%rax), %rcx
    cmp $' ', %rcx
    jne .Lrr_have_name
    inc %rax
    dec %rdx
    jmp .Lrr_skip_space
.Lrr_have_name:
    lea rt_run_table(%rip), %rdi
    mov %rax, (%rdi)
    mov %rdx, 8(%rdi)
    mov $1, %rsi
    call rt_setup_words
    call cmd_open_fn
    jmp .Lrr_done
.Lrr_find:
    # Find directive: "Find <word>". The word is the text after
    # "Find ", with leading spaces skipped. Set it up as the one
    # rest word and call cmd_find_fn, which sets the last answer
    # to the matching items (and leaves it alone when there are
    # none, like the interpreter). The compiler's subroutine
    # lookup Runs a Find line to test whether a file is already
    # defined, so Run must handle Find as well as Open and "?".
    cmp $6, %r13
    jb .Lrr_unknown
    # First four bytes must be "find", any case; fifth a space.
    movzbq (%r12), %rax
    mov %rax, %rdi
    call lower_byte
    cmp $'f', %rax
    jne .Lrr_unknown
    movzbq 1(%r12), %rax
    mov %rax, %rdi
    call lower_byte
    cmp $'i', %rax
    jne .Lrr_unknown
    movzbq 2(%r12), %rax
    mov %rax, %rdi
    call lower_byte
    cmp $'n', %rax
    jne .Lrr_unknown
    movzbq 3(%r12), %rax
    mov %rax, %rdi
    call lower_byte
    cmp $'d', %rax
    jne .Lrr_unknown
    movzbq 4(%r12), %rax
    cmp $' ', %rax
    jne .Lrr_unknown
    # Skip spaces after "Find".
    lea 5(%r12), %rax
    mov %r13, %rdx
    sub $5, %rdx
.Lrr_find_skip:
    test %rdx, %rdx
    je .Lrr_unknown
    movzbq (%rax), %rcx
    cmp $' ', %rcx
    jne .Lrr_find_have
    inc %rax
    dec %rdx
    jmp .Lrr_find_skip
.Lrr_find_have:
    lea rt_run_table(%rip), %rdi
    mov %rax, (%rdi)
    mov %rdx, 8(%rdi)
    mov $1, %rsi
    call rt_setup_words
    call cmd_find_fn
    jmp .Lrr_done
.Lrr_unknown:
    lea rt_run_msg(%rip), %rdi
    call print_cstr
    call print_newline
    call set_last_answer_neither
.Lrr_done:
    pop %r13
    pop %r12
    ret

# lower_byte: lowercase one byte. In: rdi = the byte. Out: rax is
# the byte, lowercased when it is an uppercase letter.
    .globl lower_byte
lower_byte:
    mov %rdi, %rax
    cmp $'A', %rax
    jb .Llb_done
    cmp $'Z', %rax
    ja .Llb_done
    add $32, %rax
.Llb_done:
    ret

    .section .rodata
rt_run_msg:
    .asciz "I do not understand the run"
    .section .bss
    .balign 8
rt_run_table:
    .quad 0
    .quad 0
    .section .text
