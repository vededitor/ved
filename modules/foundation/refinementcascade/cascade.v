// Port of crates/refineable/src/refineable.rs (Zed rank 1256).
module refinementcascade

// A type that can be refined with another value of its refinement type.
// The Rust derive macro generates a companion refinement type; V expresses
// the same relationship using typed operations and explicit ownership.
pub struct RefineOps[S, R] {
pub:
	default_value fn () S
	default_refinement fn () R
	clone_refinement fn (&R) R
	refine fn (mut S, &R)
	refine_refinement fn (mut R, &R)
	is_empty fn (&R) bool
	is_superset_of fn (&S, &R) bool
	subtract fn (&S, &R) R
}

// A refinement can be tested for whether it changes anything.
pub fn is_empty[R](value &R, test fn (&R) bool) bool {
	return test(value)
}

// Refine the receiver in place, using the provided refinement.
pub fn refine[S, R](mut value S, refinement &R, ops &RefineOps[S, R]) {
	ops.refine(mut value, refinement)
}

// Refine the receiver, returning the refined value.
pub fn refined[S, R](value S, refinement &R, ops &RefineOps[S, R]) S {
	mut owned := value
	ops.refine(mut owned, refinement)
	return owned
}

pub fn is_superset_of[S, R](value &S, refinement &R, ops &RefineOps[S, R]) bool {
	return ops.is_superset_of(value, refinement)
}

pub fn subtract[S, R](value &S, refinement &R, ops &RefineOps[S, R]) R {
	return ops.subtract(value, refinement)
}

// A refinement cascade is an ordered collection of optional refinements.
// The first slot is always present and contains the base refinement.
// Subsequent slots may be reserved before their values are known.
// A slot handle remains valid because reserving slots never shifts indices.
pub struct CascadeSlot[R] {
mut:
	values []R
}

pub struct Cascade[R] {
mut:
	slots []CascadeSlot[R]
}

pub fn new_cascade[R](base R) Cascade[R] {
	return Cascade[R]{slots: [CascadeSlot[R]{values: [base]}]}
}

// Reserve a slot in the cascade for later refinement.
pub fn (mut cascade Cascade[R]) reserve() int {
	cascade.slots << CascadeSlot[R]{}
	return cascade.slots.len - 1
}

// Access the base refinement mutably. A scoped callback prevents the
// reference from escaping or remaining live while the cascade grows.
pub fn (mut cascade Cascade[R]) base(update fn (mut R)) {
	update(mut cascade.slots[0].values[0])
}

// Set a refinement in the given slot. A one-element array owns the
// refinement; an empty array represents the Rust None variant.
pub fn (mut cascade Cascade[R]) set(slot int, value R) {
	assert slot >= 0 && slot < cascade.slots.len
	cascade.slots[slot].values = [value]
}

pub fn (mut cascade Cascade[R]) clear(slot int) {
	assert slot > 0 && slot < cascade.slots.len
	cascade.slots[slot].values = []R{}
}

// Merge all refinements, starting from a clone of the base, in slot order.
pub fn (cascade &Cascade[R]) merged(clone_value fn (&R) R, apply fn (mut R, &R)) R {
	mut result := clone_value(&cascade.slots[0].values[0])
	for i in 1 .. cascade.slots.len {
		slot := &cascade.slots[i]
		if slot.values.len > 0 {
			apply(mut result, &slot.values[0])
		}
	}
	return result
}

// Construct a value from the cascade by refining the default value.
pub fn from_cascade[S, R](cascade &Cascade[R], ops &RefineOps[S, R]) S {
	merged := cascade.merged(ops.clone_refinement, ops.refine_refinement)
	return refined(ops.default_value(), &merged, ops)
}
