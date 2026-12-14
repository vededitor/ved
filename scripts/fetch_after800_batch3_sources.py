#!/usr/bin/env python3
"""Fetch and verify the selected exact upstream blobs for this batch."""
from pathlib import Path
import argparse
import hashlib
import json
import urllib.request

ROOT = Path(__file__).resolve().parents[1]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('destination', nargs='?', type=Path, default=ROOT / 'build/upstream_after800_batch3')
    args = parser.parse_args()
    selection = json.loads((ROOT / 'translations/reports/after800_batch3_selection.json').read_text())
    if selection['requested_source_count'] != 20 or selection['selected_source_count'] != 20 or len(selection['modules']) != 20:
        raise SystemExit('This batch requires exactly twenty selected sources.')
    revision = selection['source_revision']
    for row in selection['modules']:
        path = args.destination / row['source_path']
        if path.exists():
            data = path.read_bytes()
        else:
            url = f"https://raw.githubusercontent.com/zed-industries/zed/{revision}/{row['source_path']}"
            with urllib.request.urlopen(url, timeout=60) as response:
                data = response.read()
        blob = hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()
        if blob != row['source_blob'] or len(data) != row['source_bytes'] or len(data.splitlines()) != row['source_lines']:
            raise SystemExit(f"Pinned source verification failed: {row['source_path']}")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        print(f"{row['rank']}: {row['source_path']} ({blob})")

if __name__ == '__main__':
    main()
