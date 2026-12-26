#!/bin/sh
# Build the Ipsum seed: assemble seed.s and link it into `ipsum`.
# No C library, no C runtime. Just the assembler and the linker.
set -e
cd "$(dirname "$0")"
as --64 -o seed.o seed.s
ld -o ipsum seed.o
rm -f seed.o
echo "built: ./ipsum"
