#!/usr/bin/env python3
"""Publish only the app that passed build.sh and archive/signature verification."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import urllib.parse
import urllib.request

repo = os.environ["GITHUB_REPOSITORY"]
token = os.environ["GH_TOKEN"]
asset = Path(os.environ["APP_ZIP"])
target = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
tag = "v12.2-rc1"
headers = {"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28"}
notes = Path("docs/releases/v12.2-rc1.md").read_text()
notes += f"\n\nTested source: `{target}`.\n\nApp ZIP SHA-256: `{hashlib.sha256(asset.read_bytes()).hexdigest()}`.\n"
payload = {"tag_name": tag, "target_commitish": target, "name": "TurnOver Custom v12.2 RC1", "body": notes, "draft": True, "prerelease": True}
base = f"https://api.github.com/repos/{repo}/releases"
def request(url, data, method="POST", content_type="application/json"):
    req = urllib.request.Request(url, data=data, method=method, headers={**headers, "Content-Type": content_type})
    with urllib.request.urlopen(req, timeout=180) as response:
        return json.load(response)
release = request(base, json.dumps(payload).encode())
upload = release["upload_url"].split("{", 1)[0] + "?" + urllib.parse.urlencode({"name": asset.name})
request(upload, asset.read_bytes(), content_type="application/zip")
published = request(base + "/" + str(release["id"]), json.dumps({"draft": False}).encode(), method="PATCH")
print(published["html_url"])
