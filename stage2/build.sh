#!/bin/sh
# build.sh: build the runtime blob the compiler copies into every
# compiled program. Run from the stage2 directory.
#
#   ./build.sh
#
# It regenerates runtime.s from the seed, assembles it together
# with rt-helpers.s, links it to its fixed address, and extracts
# the flat bytes as runtime.bin. It prints the layout constants
# the compiler needs (runtime size, data start, code start, the
# end of the .bss for the program header's memory size).
set -e
cd "$(dirname "$0")"

python3 extract-runtime.py
cat runtime.s rt-helpers.s > /tmp/ipsum-runtime-all.s
as -o /tmp/ipsum-runtime-all.o /tmp/ipsum-runtime-all.s
ld -T runtime.ld -o runtime.elf /tmp/ipsum-runtime-all.o
objcopy -O binary runtime.elf runtime.bin
R=$(stat -c %s runtime.bin)
BSS_SIZE=$(size runtime.elf | awk 'NR==2 {print $3}')
BSS_START=$((0x500000))
BSS_END=$((BSS_START + BSS_SIZE))
MEMSZ=$((BSS_END - 0x400000))
DATA_START=$((0x400000 + 120 + R))
CODE_START=$((DATA_START))
echo "runtime size R = $R"
echo "DATA_START = $DATA_START (0x$(printf %x $DATA_START))"
echo "CODE_START = $CODE_START (0x$(printf %x $CODE_START))"
echo "bss size = $BSS_SIZE, bss end = 0x$(printf %x $BSS_END)"
echo "segment memsz = $MEMSZ (0x$(printf %x $MEMSZ))"
# Save the constants for the emitter generator.
cat > runtime-layout.txt <<EOF
R=$R
DATA_START=$DATA_START
CODE_START=$CODE_START
BSS_END=$BSS_END
MEMSZ=$MEMSZ
EOF
echo "wrote runtime.bin and runtime-layout.txt"
