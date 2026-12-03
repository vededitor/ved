#!/usr/bin/env python3
"""Audit the exact production sources, comments and mappings for ranks 39/41/43.

Usage: python3 scripts/audit_ranks_39_41_43.py /path/to/pinned/zed [--rank N]
The optional rank selector supports reviewing and committing each independent
translation as it becomes ready. With no selector, all three ports are required.
Declaration coverage is separate from behavioral and ownership validation.
"""
from pathlib import Path
import argparse

import audit_ranks_29_31_33 as common


PORTS = [
    {
        'rank': 39, 'module': 'messageeditor', 'stem': 'message_editor',
        'path': 'crates/agent_ui/src/message_editor.rs',
        'sha256': '7c79ba68fce9ec616d2ff0c07872a97365410cef32aa698f1994ab9fcca1835a',
        'git_blob': '722767b647822849920faf4e77688c943af06785',
        'bytes': 229139, 'lines': 6241, 'last': 2344,
        'bodies': 85, 'interfaces': 0, 'excluded': 2, 'comments': 74,
        'cargo': 'crates/agent_ui/Cargo.toml',
        'cargo_blob': 'e6be8b373d8a3726dc69dcedf5e25be545cc9911',
    },
    {
        'rank': 41, 'module': 'worktreepicker', 'stem': 'worktree_picker',
        'path': 'crates/git_ui_core/src/worktree_picker.rs',
        'sha256': 'd1004256f8731ca08b82ee8abca337ac121fbc534263c856c90e36f4beecf2ee',
        'git_blob': '7328c699f4946b8cd6e1fd5836a255077a4ba8ac',
        'bytes': 225953, 'lines': 5769, 'last': 2820,
        'bodies': 67, 'interfaces': 0, 'excluded': 0, 'comments': 8,
        'cargo': 'crates/git_ui_core/Cargo.toml',
        'cargo_blob': '76815af5f2dc0c875b03cc855ab21059d27b76bb',
    },
    {
        'rank': 43, 'module': 'hoverlinks', 'stem': 'hover_links',
        'path': 'crates/editor/src/hover_links.rs',
        'sha256': '25680cc23535455f7bc194d5f83ae59a24bba569a61512c5582a893dc056f5ca',
        'git_blob': 'e8093153e984fe71dedf161831b69c4cfd4ce750',
        'bytes': 191501, 'lines': 4928, 'last': 1199,
        'bodies': 21, 'interfaces': 0, 'excluded': 0, 'comments': 84,
        'cargo': 'crates/editor/Cargo.toml',
        'cargo_blob': '4aeb91daea2fa983ff38c281d55885e783920ff9',
    },
]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--rank', type=int, choices=[39, 41, 43], action='append')
    args = parser.parse_args()
    common.PORTS = [port for port in PORTS if not args.rank or port['rank'] in args.rank]
    common.audit(args.source_root)


if __name__ == '__main__':
    main()
