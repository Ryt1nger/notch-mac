#!/usr/bin/env python3
"""Verify a downloaded browser runtime against the official SHA-256 manifest."""
import hashlib
from pathlib import Path
import re
import sys
import tempfile


def expected_hash(manifest, filename):
    matches = []
    for line in manifest.splitlines():
        fields = line.split(maxsplit=1)
        if len(fields) != 2:
            continue
        digest, name = fields
        if name.lstrip("*") == filename:
            if not re.fullmatch(r"[a-fA-F0-9]{64}", digest):
                raise ValueError("Malformed SHA-256 record for " + filename)
            matches.append(digest.lower())
    if len(matches) != 1:
        raise ValueError("Missing or ambiguous SHA-256 for " + filename)
    return matches[0]


def verify(manifest, archive):
    expected = expected_hash(manifest.read_text(), archive.name)
    digest = hashlib.sha256()
    with archive.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    if digest.hexdigest() != expected:
        raise ValueError("SHA-256 mismatch for " + archive.name)
    print("Verified Chromium archive SHA-256:", expected)


def self_test():
    with tempfile.TemporaryDirectory() as d:
        archive = Path(d) / "runtime.zip"
        archive.write_bytes(b"test runtime")
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        manifest = Path(d) / "SHASUMS256.txt"
        for sep in ("  ", " *", " ", "\t"):
            manifest.write_bytes((digest + sep + archive.name + "\r\n").encode())
            verify(manifest, archive)
        archive.write_bytes(b"corrupt")
        try:
            verify(manifest, archive)
        except ValueError:
            pass
        else:
            raise AssertionError("Corrupt archive accepted")
    print("Checksum parser self-test passed")


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["--self-test"]:
            self_test()
        elif len(sys.argv) == 3:
            verify(Path(sys.argv[1]), Path(sys.argv[2]))
        else:
            raise ValueError("Usage: verify-browser-archive.py MANIFEST ARCHIVE")
    except (ValueError, OSError) as exc:
        sys.exit(str(exc))
