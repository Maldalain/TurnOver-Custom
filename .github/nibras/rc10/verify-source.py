#!/usr/bin/env python3
"""Verify the frozen source input before extracting it into a new build directory."""
import hashlib, json, os, stat, sys, zipfile
from pathlib import Path, PurePosixPath
payload, destination = map(Path, sys.argv[1:])
manifest = json.loads((payload / 'manifest.json').read_text())
archive = payload / 'source.zip'
assert hashlib.sha256(archive.read_bytes()).hexdigest() == manifest['archive_sha256'], 'source archive checksum mismatch'
assert not destination.exists(), 'build destination already exists'
with zipfile.ZipFile(archive) as z:
    names = z.namelist()
    assert len(names) == len(set(names)) and set(names) == set(manifest['files']), 'source membership mismatch'
    assert sum(i.file_size for i in z.infolist()) < 256 * 1024 * 1024, 'oversized source archive'
    for item in z.infolist():
        path = PurePosixPath(item.filename)
        assert not path.is_absolute() and '..' not in path.parts and '\\' not in item.filename, 'unsafe archive path'
        assert stat.S_IFMT(item.external_attr >> 16) == stat.S_IFREG, 'non-regular archive member'
        data = z.read(item)
        assert hashlib.sha256(data).hexdigest() == manifest['files'][item.filename]['sha256'], f'checksum mismatch: {item.filename}'
        out = destination / item.filename
        out.parent.mkdir(parents=True, exist_ok=True); out.write_bytes(data)
        out.chmod(manifest['files'][item.filename]['mode'])
print(f"Verified {len(names)} files for Nibras {manifest['edition']} ({manifest['bundle_version']})")
