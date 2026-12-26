"""Check release artifacts for paths to the build user's profile or private checkout."""

import argparse
import gzip
import io
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from urllib.parse import quote
import zipfile


def search_terms(roots):
    terms = set()
    for root in roots:
        path = str(root.resolve())
        if root.resolve() == Path(root.resolve().anchor):
            raise ValueError(f"Select a directory below the drive root: {root}")
        forward = path.replace("\\", "/")
        variants = {
            path, forward, path.replace("\\", "\\\\"),
            quote(forward, safe="/:"), quote(forward, safe="/"), quote(forward, safe=""),
        }
        for variant in variants:
            for spelling in {variant, variant.lower(), variant.upper()}:
                for encoding in ("utf-8", "utf-16le", "utf-16be"):
                    terms.add(spelling.encode(encoding).lower())
    return terms


def inspect(label, content, terms):
    lower = content.lower()
    if any(term in lower for term in terms):
        raise ValueError(f"Private build path in {label}")
    if label.lower().endswith((".apk", ".zip", ".jar")):
        with zipfile.ZipFile(io.BytesIO(content)) as archive:
            for entry in archive.infolist():
                inspect(f"{label} > entry name", entry.filename.encode(), terms)
                if not entry.is_dir():
                    inspect(f"{label} > {entry.filename}", archive.read(entry), terms)
    elif label.endswith("NOTICES.Z"):
        inspect(f"{label} (uncompressed)", gzip.decompress(content), terms)


def check_file(path, terms):
    inspect(path.name, path.read_bytes(), terms)
    if path.suffix.lower() == ".msi":
        exe = shutil.which("7z") or shutil.which("7zz")
        if not exe:
            candidate = Path(os.environ.get("ProgramFiles", "")) / "7-Zip/7z.exe"
            if not candidate.is_file():
                raise RuntimeError("Install 7-Zip to inspect MSI payloads.")
            exe = str(candidate)
        with tempfile.TemporaryDirectory() as tmp:
            subprocess.run([exe, "x", "-y", f"-o{tmp}", str(path.resolve())],
                           stdout=subprocess.DEVNULL, check=True)
            files = [member for member in Path(tmp).rglob("*") if member.is_file()]
            if not files:
                raise ValueError(f"Empty MSI payload in {path.name}")
            for member in files:
                inspect(f"{path.name} > {member.name}", member.read_bytes(), terms)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", nargs="+", type=Path)
    parser.add_argument("--private-root", action="append", type=Path, default=[],
                        help="Also search for this private directory (repeatable).")
    args = parser.parse_args()
    terms = search_terms([Path.home(), *args.private_root])
    for artifact in args.artifacts:
        files = sorted(p for p in artifact.rglob("*") if p.is_file()) if artifact.is_dir() else [artifact]
        if not files:
            raise ValueError(f"No files in {artifact}")
        for path in files:
            check_file(path, terms)
        print(f"Checked {artifact} ({len(files)} files)")


if __name__ == "__main__":
    main()
