#!/usr/bin/env python3
"""Fetch the twenty pinned Rust files and verify their recorded Git blobs."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import urllib.request

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('destination', nargs='?', type=Path, default=ROOT / 'build/upstream_top1000_remaining20')
    args = parser.parse_args()
    selection = json.loads((ROOT / 'translations/reports/top1000_remaining20_selection.json').read_text())
    assert selection['requested_source_count'] == selection['selected_source_count'] == len(selection['modules']) == 20

    def fetch(row):
        target = args.destination / row['source_path']
        if target.exists():
            raw = target.read_bytes()
        else:
            url = f"https://raw.githubusercontent.com/zed-industries/zed/{selection['source_revision']}/{row['source_path']}"
            with urllib.request.urlopen(url, timeout=45) as response:
                raw = response.read()
        blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
        assert blob == row['source_blob'], (row['rank'], 'Git blob mismatch')
        assert hashlib.sha256(raw).hexdigest() == row['source_sha256']
        assert len(raw) == row['source_bytes'] and len(raw.splitlines()) == row['source_lines']
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
        return f"{row['rank']}: {row['source_path']} ({blob})"

    with ThreadPoolExecutor(max_workers=6) as pool:
        for result in pool.map(fetch, selection['modules']):
            print(result, flush=True)


if __name__ == '__main__':
    main()
