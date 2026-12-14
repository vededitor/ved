module primitivesbench

// The seed iterator's collected array is a local Rust owner. An explicit
// wrapper keeps V from treating this scratch allocation as a borrowed input
// after iteration and omitting its lexical release.
struct OwnedSeeds implements Owned, Drop {
mut:
	values []u64
}

fn (mut seeds OwnedSeeds) drop() {
	unsafe { seeds.values.free() }
}
