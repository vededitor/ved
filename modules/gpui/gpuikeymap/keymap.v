// SPDX-License-Identifier: Apache-2.0
// Modified translation of Zed crates/gpui/src/keymap.rs.
// Copyright Zed contributors. See LICENSES/Apache-2.0.txt.
module gpuikeymap

/// An opaque identifier of which version of the keymap is currently active.
/// The keymap's version is changed whenever bindings are added or removed.
pub struct KeymapVersion {
pub:
	value u64
}

/// Index of a binding within a keymap.
pub struct BindingIndex {
pub:
	value int
}

/// A collection of key bindings for the user's application.
pub struct Keymap implements Drop {
	adapters KeymapAdapters
mut:
	entries          []KeyBinding
	action_indices   map[u64][]int
	disabled_indices []int
	current_version  KeymapVersion
}

// Explicit destruction makes the storage owner's lifetime visible for every
// returned binding reference. Entries are dropped before their index tables.
fn (mut keymap Keymap) drop() {
	keymap.entries.clear()
	keymap.action_indices.clear()
	keymap.disabled_indices.clear()
	keymap.entries = []KeyBinding{}
	keymap.action_indices = map[u64][]int{}
	keymap.disabled_indices = []int{}
}

pub struct BindingMatches['a] {
	keymap &'a Keymap
pub:
	indices []BindingIndex
}

pub fn (matches &BindingMatches['a]) len['a]() int {
	return matches.indices.len
}

pub fn (matches &BindingMatches['a]) binding['a](index int) &'a KeyBinding {
	return &matches.keymap.entries[matches.indices[index].value]
}

struct RankedBinding {
	depth int
	index int
}

fn ranked_precedence(a &RankedBinding, b &RankedBinding) int {
	if a.depth != b.depth {
		return if a.depth > b.depth { -1 } else { 1 }
	}
	return if a.index > b.index {
		-1
	} else if a.index < b.index {
		1
	} else {
		0
	}
}

struct Resolution {
	indices []BindingIndex
	pending bool
}

struct BindingBatch {
mut:
	values []KeyBinding
}

// Owned query results retain the Rust Vec's destruction boundary explicitly.
// Each view borrows this collection; cloned predicates and action inputs are
// released when the collection leaves scope, independently of the keymap.
pub struct OwnedBindings implements Owned, Drop {
pub:
	len int
mut:
	entries []KeyBinding
}

fn owned_bindings(entries []KeyBinding) OwnedBindings {
	return OwnedBindings{ len: entries.len, entries: entries }
}

fn (mut bindings OwnedBindings) drop() {
	bindings.entries.clear()
	bindings.entries = []KeyBinding{}
}

pub fn (bindings &'a OwnedBindings) binding['a](index int) &'a KeyBinding {
	return &bindings.entries[index]
}

fn disabled_binding_matches_context(disabled &KeyBinding, binding &KeyBinding, adapters &KeymapAdapters) bool {
	if disabled.context_predicate != none {
		if binding.context_predicate != none {
			return adapters.predicate_superset(disabled.context_predicate.get(), binding.context_predicate.get())
		}
		return false
	}
	return true
}

fn binding_is_unbound(disabled &KeyBinding, binding &KeyBinding) bool {
	return disabled.keystrokes == binding.keystrokes && disabled.action.kind == .unbind
		&& disabled.action.unbind_target == binding.action.name
}

/// Create a new keymap with the given bindings.
pub fn new_keymap(bindings []KeyBinding, adapters KeymapAdapters) Keymap {
	mut keymap := Keymap{ adapters: adapters, entries: bindings, current_version: KeymapVersion{ value: 1 } }
	keymap.index_new_entries(0)
	return keymap
}

/// Get the current version of the keymap.
pub fn (keymap &Keymap) version() KeymapVersion {
	return keymap.current_version
}

fn (mut keymap Keymap) index_new_entries(first int) {
	for index in first .. keymap.entries.len {
		kind := keymap.entries[index].action.kind
		action_id := keymap.entries[index].action.type_id
		if kind == .no_action || kind == .unbind {
			keymap.disabled_indices << index
		} else {
			keymap.action_indices[action_id] << index
		}
	}
}

/// Add more bindings to the keymap.
// Transfer the owning batch, then inspect it through its new owner's storage.
pub fn (mut keymap Keymap) add_bindings(bindings []KeyBinding) {
	first := keymap.entries.len
	mut incoming := BindingBatch{ values: bindings }
	incoming.values.reverse_in_place()
	for incoming.values.len > 0 {
		keymap.entries << incoming.values.pop()
	}
	keymap.index_new_entries(first)
	keymap.current_version = KeymapVersion{ value: keymap.current_version.value + 1 }
}

/// Reset this keymap to its initial state.
pub fn (mut keymap Keymap) clear() {
	keymap.entries.clear()
	keymap.action_indices.clear()
	keymap.disabled_indices.clear()
	keymap.current_version = KeymapVersion{ value: keymap.current_version.value + 1 }
}

/// Iterate over all bindings, in the order they were added.
// Forward/reverse iteration borrows the same immutable keymap storage.
pub fn (keymap &'a Keymap) bindings['a]() &'a []KeyBinding {
	return &keymap.entries
}

/// Iterate over all bindings for the given action, in the order they were added. For display,
/// the last binding should take precedence.
// The indices are materialized in insertion order; the bindings remain borrowed.
pub fn (keymap &'a Keymap) bindings_for_action['a](action &Action) BindingMatches['a] {
	mut found := []BindingIndex{}
	if indices := keymap.action_indices[action.type_id] {
		for index in indices {
			binding := &keymap.entries[index]
			if !keymap.adapters.action_equal(&binding.action, action) {
				continue
			}
			mut disabled := false
			for disabled_index in keymap.disabled_indices {
				if disabled_index <= index {
					continue
				}
				disabled_binding := &keymap.entries[disabled_index]
				if disabled_binding.keystrokes != binding.keystrokes {
					continue
				}
				if disabled_binding.action.kind == .no_action {
					if disabled_binding_matches_context(disabled_binding, binding, &keymap.adapters) {
						disabled = true
						break
					}
				} else if disabled_binding.action.kind == .unbind
					&& disabled_binding_matches_context(disabled_binding, binding, &keymap.adapters)
					&& binding_is_unbound(disabled_binding, binding) {
					disabled = true
					break
				}
			}
			if !disabled {
				found << BindingIndex{ value: index }
			}
		}
	}
	return BindingMatches['a]{ keymap: keymap, indices: found }
}

/// Returns all bindings that might match the input without checking context. The bindings
/// returned in precedence order (reverse of the order they were added to the keymap).
pub fn (keymap &Keymap) all_bindings_for_input(input &[]Keystroke) OwnedBindings {
	typed := borrow_input(input)
	mut result := []KeyBinding{}
	for i := keymap.entries.len - 1; i >= 0; i-- {
		if pending := match_keystrokes(&keymap.entries[i], &typed, &keymap.adapters) {
			if !pending {
				result << keymap.entries[i].clone()
			}
		}
	}
	return owned_bindings(result)
}

/// Returns a list of bindings that match the given input, and a boolean indicating whether or
/// not more bindings might match if the input was longer. Bindings are returned in precedence
/// order (higher precedence first, reverse of the order they were added to the keymap).
///
/// Precedence is defined by the depth in the tree (matches on the Editor take precedence over
/// matches on the Pane, then the Workspace, etc.). Bindings with no context are treated as the
/// same as the deepest context.
///
/// In the case of multiple bindings at the same depth, the ones added to the keymap later take
/// precedence. User bindings are added after built-in bindings so that they take precedence.
///
/// If a binding has been disabled with `"x": null` it will not be returned. Disabled bindings
/// are evaluated with the same precedence rules so you can disable a rule in a given context
/// only. A disabled binding only suppresses bindings from sources with equal or weaker
/// precedence: a base keymap null hides default bindings, but user bindings still apply.
pub fn (keymap &Keymap) bindings_for_input(input &[]Keystroke, contexts &[]KeyContext) (OwnedBindings, bool) {
	typed := borrow_input(input)
	mut indices := []int{cap: keymap.entries.len}
	for i := keymap.entries.len - 1; i >= 0; i-- {
		indices << i
	}
	resolution := keymap.resolve_bindings_for_input(&typed, contexts, &indices)
	mut result := []KeyBinding{cap: resolution.indices.len}
	for index in resolution.indices {
		result << keymap.entries[index.value].clone()
	}
	return owned_bindings(result), resolution.pending
}

/// Same as `bindings_for_input`, but only looks at `keymap_bindings` instead of the whole
/// keymap, and returns each binding with its keymap index.
///
/// `keymap_bindings` must be in reverse keymap order and include every binding that could
/// match `input`. For example, leaving out a `null` binding would make the binding it disables
/// look like it wins. `bindings_for_input` passes the whole keymap, which always meets this but
/// goes through every binding on every call. Passing a pre-filtered list is cheaper when
/// resolving many inputs against it.
// Indices are reverse keymap order and include all matching null/Unbind entries.
fn (keymap &Keymap) resolve_bindings_for_input(input &[]&Keystroke, contexts &[]KeyContext, indices &[]int) Resolution {
	mut matched := []RankedBinding{}
	mut pending_indices := []int{}
	for pos in 0 .. indices.len {
		index := indices[pos]
		binding := &keymap.entries[index]
		pending := match_keystrokes(binding, input, &keymap.adapters) or { continue }
		depth := keymap.binding_enabled(binding, contexts) or { continue }
		if pending {
			pending_indices << index
		} else {
			matched << RankedBinding{ depth: depth, index: index }
		}
	}
	matched.sort_with_compare(ranked_precedence)
	mut result := []BindingIndex{}
	mut first_index := -1
	mut unbound := []int{}
	mut has_no_action := false
	mut no_action_meta := u32(0)
	// A `NoAction` binding suppresses out-ranked bindings from sources with
	// equal or weaker precedence, while bindings from stronger sources (a
	// smaller meta, e.g. a user binding vs a base keymap null) still apply.
	// Bindings without a meta are treated as user bindings.
	// Null suppresses weaker/equal sources. Missing metadata is user level 0.
	for ranked in matched {
		binding := &keymap.entries[ranked.index]
		meta := binding.meta or { u32(0) }
		if binding.action.kind == .no_action {
			if !has_no_action || meta < no_action_meta {
				no_action_meta = meta
			}
			has_no_action = true
			continue
		}
		if has_no_action && meta >= no_action_meta {
			continue
		}
		if binding.action.kind == .unbind {
			unbound << ranked.index
			continue
		}
		mut is_unbound := false
		for index in unbound {
			if binding_is_unbound(&keymap.entries[index], binding) {
				is_unbound = true
				break
			}
		}
		if is_unbound {
			continue
		}
		result << BindingIndex{ value: ranked.index }
		if first_index < 0 {
			first_index = ranked.index
		}
	}
	mut pending_keys := map[string]bool{}
	for pos := pending_indices.len - 1; pos >= 0; pos-- {
		index := pending_indices[pos]
		if first_index > index {
			continue
		}
		binding := &keymap.entries[index]
		key := sequence_key(&binding.keystrokes)
		if binding.action.kind == .no_action || binding.action.kind == .unbind {
			pending_keys.delete(key)
		} else {
			pending_keys[key] = true
		}
	}
	return Resolution{ indices: result, pending: pending_keys.len > 0 }
}

/// Check if the given binding is enabled, given a certain key context.
/// Returns the deepest depth at which the binding matches, or None if it doesn't match.
fn (keymap &Keymap) binding_enabled(binding &KeyBinding, contexts &[]KeyContext) ?int {
	if binding.context_predicate != none {
		return keymap.adapters.predicate_depth(binding.context_predicate.get(), contexts)
	}
	return contexts.len
}

/// Find the bindings that can follow the current input sequence, in precedence order. Only
/// includes bindings that dispatch would run for their full keystrokes, so bindings disabled
/// with `null` or `Unbind` are left out.
pub fn (keymap &Keymap) possible_next_bindings_for_input(input &[]Keystroke, contexts &[]KeyContext) OwnedBindings {
	typed := borrow_input(input)
	// Keeps `null` and `Unbind` bindings, which can disable candidates.
	mut extending := []int{}
	for index := keymap.entries.len - 1; index >= 0; index-- {
		if pending := match_keystrokes(&keymap.entries[index], &typed, &keymap.adapters) {
			if pending {
				extending << index
			}
		}
	}
	mut candidates := []RankedBinding{}
	for index in extending {
		binding := &keymap.entries[index]
		if binding.action.kind == .no_action || binding.action.kind == .unbind {
			continue
		}
		depth := keymap.binding_enabled(binding, contexts) or { continue }
		// Use the typed input rather than the binding's own keystrokes. A typed keystroke
		// can match through its physical key, like `alt-s`, or the character it produced,
		// like `ß`.
		// Keep the user's typed keystrokes, including produced characters.
		// Only the unmatched suffix is borrowed from the binding itself.
		mut full_input := borrow_input(input)
		for pos in input.len .. binding.keystrokes.len {
			full_input << &binding.keystrokes[pos]
		}
		dispatched := keymap.resolve_bindings_for_input(&full_input, contexts, &extending)
		for dispatched_index in dispatched.indices {
			if dispatched_index.value == index {
				candidates << RankedBinding{ depth: depth, index: index }
				break
			}
		}
	}
	candidates.sort_with_compare(ranked_precedence)
	mut result := []KeyBinding{cap: candidates.len}
	for candidate in candidates {
		result << keymap.entries[candidate.index].clone()
	}
	return owned_bindings(result)
}
