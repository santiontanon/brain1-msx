SRC="${1:-asm/main.asm}"
OUT="${2:-brain1.rom}"
if [ "$SRC" = "asm/main.asm" ]; then
    python3 tools/build_overlays.py || exit 1
fi
java -jar java/mdl.jar "$SRC" -bin "$OUT"
