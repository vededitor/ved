// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

// The explicit owner field keeps this loan live across moves and mutations.
// The public view exposes an owned copy instead of a raw payload pointer.
pub struct CompletionDefaultsView['a] {
	owner &'a SharedCompletionDefaults
}

pub fn (defaults &'a SharedCompletionDefaults) view['a]() CompletionDefaultsView['a] {
	return CompletionDefaultsView['a]{owner: defaults}
}

pub fn (view &CompletionDefaultsView) to_owned() CompletionDefaults {
	return view.owner.get().clone()
}
