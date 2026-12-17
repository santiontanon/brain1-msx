"""Shared ZX0 v1 compressor wrapper using the repo's java/zx0 binary."""
import os
import subprocess
import tempfile

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ZX0_BIN = os.path.join(REPO_ROOT, "java", "zx0")


def zx0_compress(data: bytes) -> bytes:
    """Compress raw bytes via java/zx0 (ZX0 v1 format matching asm/common/dzx0.asm)."""
    with tempfile.TemporaryDirectory() as tmpdir:
        in_path = os.path.join(tmpdir, "in.bin")
        out_path = os.path.join(tmpdir, "out.zx0")
        with open(in_path, "wb") as f:
            f.write(data)
        subprocess.run([ZX0_BIN, "-f", in_path, out_path], check=True, stdout=subprocess.DEVNULL)
        with open(out_path, "rb") as f:
            return f.read()
