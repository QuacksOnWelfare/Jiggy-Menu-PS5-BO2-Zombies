#!/usr/bin/env bash
set -euo pipefail

PAYLOAD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$PAYLOAD_DIR/.." && pwd)"

abs_path() {
    case "$1" in
        /*) printf '%s\n' "$1" ;;
        *)  printf '%s/%s\n' "$PWD" "$1" ;;
    esac
}

if [ -n "${ZIG:-}" ] && [[ "$ZIG" == */* ]]; then
    ZIG="$(abs_path "$ZIG")"
else
    ZIG="${ZIG:-zig}"
fi

PS5_PAYLOAD_SDK="$(abs_path "${PS5_PAYLOAD_SDK:-../ps5-payload-sdk}")"
OUT_DIR="$(abs_path "${OUT_DIR:-$ROOT/build}")"
GSC_FILE="$(abs_path "${GSC_FILE:-$ROOT/gsc/jiggy_menu_ps5.gsc}")"

if ! command -v "$ZIG" >/dev/null 2>&1; then
    echo "Zig not found. Add Zig 0.13 to PATH or set ZIG." >&2
    exit 1
fi
for required in "$PS5_PAYLOAD_SDK/target/include" "$PS5_PAYLOAD_SDK/target/lib/crt1.o" "$PS5_PAYLOAD_SDK/ldscripts/elf_x86_64.x" "$GSC_FILE"; do
    if [ ! -e "$required" ]; then
        echo "Missing: $required" >&2
        exit 1
    fi
done

mkdir -p "$OUT_DIR"
cp "$GSC_FILE" "$OUT_DIR/menu.gsc"

for f in main pt; do
    "$ZIG" cc -target x86_64-freebsd-none -O2 -Wall -Wextra -fPIE -fno-stack-protector \
        -femulated-tls -fno-builtin-bcmp -nostdinc -isystem "$PS5_PAYLOAD_SDK/target/include" \
        -c "$PAYLOAD_DIR/$f.c" -o "$OUT_DIR/$f.o"
done
"$ZIG" cc -target x86_64-freebsd-none -fPIE -c "$PAYLOAD_DIR/syscall_shim.S" -o "$OUT_DIR/syscall_shim.o"
"$ZIG" cc -target x86_64-freebsd-none -fPIE -I "$OUT_DIR" -c "$PAYLOAD_DIR/menu_data.S" -o "$OUT_DIR/menu_data.o"

"$ZIG" ld.lld -m elf_x86_64 -pie -s --eh-frame-hdr --hash-style=gnu -z max-page-size=0x4000 \
    --wrap=syscall --wrap=__syscall --wrap=ptrace \
    -T "$PS5_PAYLOAD_SDK/ldscripts/elf_x86_64.x" -L "$PS5_PAYLOAD_SDK/target/lib" \
    -o "$OUT_DIR/jiggy-menu.elf" \
    "$PS5_PAYLOAD_SDK/target/lib/crt1.o" "$OUT_DIR/main.o" "$OUT_DIR/pt.o" \
    "$OUT_DIR/syscall_shim.o" "$OUT_DIR/menu_data.o" \
    --start-group "$PS5_PAYLOAD_SDK/target/lib/libc.a" \
    -lkernel_web -lSceSysCore -lSceLibcInternal -lSceNet --end-group

echo "Built $OUT_DIR/jiggy-menu.elf"
