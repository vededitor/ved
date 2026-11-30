// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

pub fn normalized_ctx_eq(a &Predicate, b &Predicate) bool {
	return compare_predicates(a, a.root, b, b.root)
}

fn valid_node(p &Predicate, index int) bool { return index >= 0 && index < p.nodes.len }

fn compare_predicates(a &Predicate, ai int, b &Predicate, bi int) bool {
	if !valid_node(a, ai) || !valid_node(b, bi) { return false }
	an := &a.nodes[ai]
	bn := &b.nodes[bi]
	if an.kind == .identifier && bn.kind == .identifier { return an.name == bn.name }
	if (an.kind == .equal && bn.kind == .equal) || (an.kind == .not_equal && bn.kind == .not_equal) {
		return (an.name == bn.name && an.other == bn.other) || (an.name == bn.other && an.other == bn.name)
	}
	if an.kind == .descendant && bn.kind == .descendant {
		return compare_predicates(a, an.left, b, bn.left) && compare_predicates(a, an.right, b, bn.right)
	}
	if an.kind == .negate && bn.kind == .negate {
		return compare_predicates(a, an.left, b, bn.left)
	}
	// Match ordering preserves the source's double-negation handling.
	if an.kind == .negate && valid_node(a, an.left) && a.nodes[an.left].kind == .negate {
		return compare_predicates(b, bi, a, a.nodes[an.left].left)
	}
	if bn.kind == .negate && valid_node(b, bn.left) && b.nodes[bn.left].kind == .negate {
		return compare_predicates(a, ai, b, b.nodes[bn.left].left)
	}
	if an.kind == bn.kind && an.kind in [.conjunction, .disjunction] {
		mut aa := []int{}
		mut bb := []int{}
		flatten_predicate(a, ai, an.kind, mut aa)
		flatten_predicate(b, bi, bn.kind, mut bb)
		return compare_operand_sets(a, &aa, b, &bb)
	}
	return false
}

fn flatten_predicate(p &Predicate, node int, kind PredicateKind, mut operands []int) {
	if !valid_node(p, node) { return }
	if p.nodes[node].kind == kind {
		flatten_predicate(p, p.nodes[node].left, kind, mut operands)
		flatten_predicate(p, p.nodes[node].right, kind, mut operands)
	} else {
		operands << node
	}
}

pub fn flatten_and(p &Predicate, node int) []int {
	mut result := []int{}
	flatten_predicate(p, node, .conjunction, mut result)
	return result
}

pub fn flatten_or(p &Predicate, node int) []int {
	mut result := []int{}
	flatten_predicate(p, node, .disjunction, mut result)
	return result
}

pub fn compare_operand_sets(a &Predicate, aa &[]int, b &Predicate, bb &[]int) bool {
	if aa.len != bb.len { return false }
	mut matched := []bool{len: bb.len}
	for ai in aa {
		mut found := false
		for index, bi in bb {
			if !matched[index] && compare_predicates(a, ai, b, bi) {
				matched[index] = true
				found = true
				break
			}
		}
		if !found { return false }
	}
	return true
}

fn parsed_context(text &string, present bool, host &Host) ParsedContext {
	if !present { return ParsedContext{} }
	p := host.parse_predicate(text) or { return ParsedContext{} }
	return ParsedContext{ present: true, predicate: p }
}

fn same_context(a &ParsedContext, b &ParsedContext) bool {
	if !a.present && !b.present { return true }
	return a.present && b.present && normalized_ctx_eq(&a.predicate, &b.predicate)
}

pub fn collect_contexts_from_assets(host &Host) ![]string {
	paths := host.keymap_asset_paths()
	mut assets := [paths.defaults.clone(), paths.vim.clone()]
	assets << paths.bases.clone()
	mut values := []string{}
	for path in assets {
		contents := host.load_asset(&path)!
		sections := host.parse_keymap_contexts(&contents) or { continue }
		for text in sections {
			p := host.parse_predicate(&text) or { continue }
			mut queue := [p.root]
			for queue.len > 0 {
				index := queue.pop()
				if !valid_node(&p, index) { continue }
				n := &p.nodes[index]
				match n.kind {
					.identifier {
						if n.name !in values { values << n.name.clone() }
					}
					.equal, .not_equal {
						if n.name !in values { values << n.name.clone() }
						if n.other !in values { values << n.other.clone() }
					}
					.negate { queue << n.left }
					.descendant, .conjunction, .disjunction {
						queue << n.left
						queue << n.right
					}
				}
			}
		}
	}
	values.sort()
	return values
}

pub fn completions(contexts &[]string, text &string, position int) CompletionResponse {
	end := int_min(int_max(position, 0), text.len)
	mut start := end
	for start > 0 {
		ch := (*text)[start - 1]
		if !(ch.is_alnum() || ch == `_`) { break }
		start--
	}
	mut values := []Completion{}
	for context in contexts {
		values << Completion{ start: start, end: end, label: context.clone(), text: context.clone() }
	}
	return CompletionResponse{ completions: values }
}

pub fn is_completion_trigger(text &string) bool {
	if text.len == 0 { return false }
	ch := (*text)[text.len - 1]
	return ch.is_alnum() || ch == `_`
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }
