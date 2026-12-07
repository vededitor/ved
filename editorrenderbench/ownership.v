// SPDX-License-Identifier: GPL-3.0-or-later
module editorrenderbench

// Joining borrows the array and copies its strings into the returned text.
// The explicit owner prevents the compiler from treating the original lines
// as borrowed scratch storage and omitting their lexical destruction.
struct OwnedLines implements Owned, Drop {
mut:
	values []string
}

fn (mut lines OwnedLines) drop() {
	unsafe { lines.values.free() }
}

fn join_owned_lines(lines []string) string {
	owner := OwnedLines{ values: lines }
	defer { drop_owned(owner) }
	return owner.values.join('\n')
}
