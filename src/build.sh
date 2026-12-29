#!/bin/sh
# Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
# Builds onerom.rom and onerom.ssd in ../release/BBC. Needs beebasm.
# BEEBASM can name the beebasm program.
set -e
cd "$(dirname "$0")/asm"
B=${BEEBASM:-beebasm}
"$B" -i onerom.asm
"$B" -i switch-disc.asm -do ../../release/BBC/onerom.ssd -title ONEROM100
