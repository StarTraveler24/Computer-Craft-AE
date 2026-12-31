"""Restore the exact exported JSON from repository parts."""
import gzip
import hashlib
import os
import pathlib
import shutil
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent
NAME = "recipes-9cc27ae3-da56-45b9-a3ad-674bb32f62a8.json"
RAW_SHA = "2c6d106f17ee4004531685c625436c92ddb42d0b511d53f4eed98adac0362fe9"
GZIP_SHA = "337db0fca6fedec8d391ff9eb792cfa46a9d03f63927e56d25eaf0c793f0a60f"

def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()

def main():
    expected = [ROOT / "raw" / f"warzone-2026-12-31.json.gz.part-{i:03}" for i in range(1, 23)]
    if sorted((ROOT / "raw").glob("warzone-2026-12-31.json.gz.part-*")) != expected:
        raise SystemExit("Missing or unexpected parts")
    target = ROOT / NAME
    if target.exists():
        if digest(target) == RAW_SHA:
            print(f"Already verified: {target}")
            return
        raise SystemExit(f"Refusing to overwrite nonmatching existing file: {target}")
    with tempfile.TemporaryDirectory(dir=ROOT) as tmp:
        packed = pathlib.Path(tmp) / "data.gz"
        unpacked = pathlib.Path(tmp) / "data.json"
        with packed.open("wb") as out:
            for part in expected:
                with part.open("rb") as inp:
                    shutil.copyfileobj(inp, out)
        if digest(packed) != GZIP_SHA:
            raise SystemExit("Compressed checksum mismatch")
        with gzip.open(packed, "rb") as inp, unpacked.open("wb") as out:
            shutil.copyfileobj(inp, out)
        if unpacked.stat().st_size != 291887917 or digest(unpacked) != RAW_SHA:
            raise SystemExit("Original JSON checksum or size mismatch")
        os.replace(unpacked, target)
    print(f"Verified and restored: {target}")

if __name__ == "__main__":
    main()
