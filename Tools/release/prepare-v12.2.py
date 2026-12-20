#!/usr/bin/env python3
"""Reconstruct the verified v12.1 sources, then apply the reviewable v12.2 delta."""
import base64
import gzip
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
os.chdir(root)
release = root / "Tools/release"
manifest = json.loads((release / "v12.2-manifest.json").read_text())
workflow = root / ".github/workflows/editor-tools.yml"
assert hashlib.sha256(workflow.read_bytes()).hexdigest() == manifest["baseline_workflow_sha256"], "baseline workflow changed"
source = workflow.read_text().split("        run: |\n", 1)[1].split("      - name: Report build tool versions", 1)[0]
assert all(not line.strip() or line.startswith("          ") for line in source.splitlines())
script = "\n".join(line[10:] if line.strip() else "" for line in source.splitlines()) + "\n"
subprocess.run(["bash", "-c", script], check=True)
patch = gzip.decompress(base64.b64decode((release / "v12.2-rc1.patch.gz.b64").read_bytes(), validate=False))
assert hashlib.sha256(patch).hexdigest() == manifest["patch_sha256"], "release patch changed"
with tempfile.NamedTemporaryFile(suffix=".patch") as f:
    f.write(patch)
    f.flush()
    subprocess.run(["git", "apply", "--check", f.name], check=True)
    subprocess.run(["git", "apply", f.name], check=True)
for name, expected in manifest["files"].items():
    assert hashlib.sha256((root / name).read_bytes()).hexdigest() == expected, f"source mismatch: {name}"
subprocess.run(["git", "diff", "--check"], check=True)
print(f"Verified v12.2 delta: {len(manifest['files'])} files")
