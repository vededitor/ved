// SPDX-License-Identifier: GPL-3.0-or-later
module maplookuplint

// The compiler can infer plain scratch arrays as borrowed after bytestr().
// This owner keeps the source allocation alive until the copied string exists
// and then explicitly releases its buffer.
struct ByteScratch implements Owned, Drop {
mut:
	values []u8
}

fn (mut scratch ByteScratch) drop() {
	unsafe { scratch.values.free() }
}

fn (scratch &ByteScratch) text() string {
	return scratch.values.bytestr()
}

// The Rust fixture creates an insertion closure and immediately discards it.
// Its owned capture has a closed representation here, because the current V
// compiler does not destroy a captured lambda through drop_owned. The caller
// holds the mutable map borrow for the capture's entire scope; it is supplied
// to run only if the deferred operation is invoked.
struct DeferredInsertion implements Owned, Drop {
mut:
	key OwnedString
}

fn (mut insertion DeferredInsertion) drop() {
	insertion.key.drop()
}

fn (insertion DeferredInsertion) run(mut values map[string]u64) {
	defer { drop_owned(insertion) }
	values[insertion.key.value] = 1
}
