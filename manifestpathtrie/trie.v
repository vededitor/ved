// Zed crates/project/src/manifest_tree/path_trie.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module manifestpathtrie

import sync.arc

// RootPathTrie is a workhorse of ManifestTree. It is responsible for determining the closest known entry for a given path.
// It also determines how much of a given path is unexplored, thus letting callers fill in that gap if needed.
// Conceptually, it allows one to annotate Worktree entries with arbitrary extra metadata and run closest-ancestor searches.
//
// A path is unexplored when the closest ancestor of a path is not the path itself; that means that we have not yet ran the scan on that path.
// For example, if there's a project root at path python/project and we query for a path python/project/subdir/another_subdir/file.py, there is
// a known root at python/project and the unexplored part is subdir/another_subdir - we need to run a scan on these 2 directories.
pub struct RootPathTrie {
mut:
	nodes []Node
}
// Label presence is a marker that allows to optimize searches within RootPathTrie; node label can be:
// - Present; we know there's definitely a project root at this node.
// - Known Absent - we know there's definitely no project root at this node and none of it's ancestors are Present (descendants can be present though!).
//   The distinction is there to optimize searching; when we encounter a node with unknown status, we don't need to look at it's full path
//   to the root of the worktree; it's sufficient to explore only the path between last node with a KnownAbsent state and the directory of a path, since we run searches
//   from the leaf up to the root of the worktree.
//
// In practical terms, it means that by storing label presence we don't need to do a project discovery on a given folder more than once
// (unless the node is invalidated, which can happen when FS entries are renamed/removed).
//
// Storing absent nodes allows us to recognize which paths have already been scanned for a project root unsuccessfully. This way we don't need to run
// such scan more than once.
pub enum LabelPresence {
	known_absent
	present
}
struct Node {
	path string
mut:
	labels map[string]LabelPresence
	children map[string]int
}
// Labels use canonical strings supplied by the sibling manifest registry.
// Arena indices avoid dangling references while growing a node array.
pub fn new() RootPathTrie { return RootPathTrie{nodes:[Node{path:''}]} }
// TriePath is a Path preprocessed for amortizing the cost of doing multiple lookups in distinct RootPathTries.
pub struct TriePath {
	components arc.Arc[[]string]
}
pub fn new_path(value &string) TriePath {
	mut components := []string{}
	for component in value.split('/') {
		if component != '' { components << component.clone() }
	}
	return TriePath{components:arc.new(components)}
}
pub fn (path &TriePath) clone() TriePath { return TriePath{components:path.components.clone()} }
// Internal implementation of inner that allows one to visit descendants of insertion point for a node.
fn (mut trie RootPathTrie) insert_inner(path &TriePath,label string,presence LabelPresence) int {
	parts := path.components.get()
	mut current := 0
	for i in 0 .. parts.len {
		key := &(*parts)[i]
		if child := trie.nodes[current].children[*key] {
			current=child
		} else {
			prefix := trie.nodes[current].path.clone()
			full := if prefix=='' {key.clone()} else {'${prefix}/${*key}'}
			index := trie.nodes.len
			trie.nodes << Node{path:full}
			trie.nodes[current].children[key.clone()]=index
			current=index
		}
	}
	assert label !in trie.nodes[current].labels
	trie.nodes[current].labels[label]=presence
	return current
}
pub fn (mut trie RootPathTrie) insert(path &TriePath,label string,presence LabelPresence) {
	trie.insert_inner(path,label,presence)
}
// Callback receives scoped immutable borrows and returns false to stop.
pub fn (trie &RootPathTrie) walk(path &TriePath,callback fn (&string,&map[string]LabelPresence) bool) {
	parts := path.components.get()
	mut current := 0
	for i in 0 .. parts.len {
		if trie.nodes[current].labels.len>0 && !callback(&trie.nodes[current].path,&trie.nodes[current].labels) { return }
		current=trie.nodes[current].children[(*parts)[i]] or { return }
	}
	if trie.nodes[current].labels.len>0 { _=callback(&trie.nodes[current].path,&trie.nodes[current].labels) }
}
pub fn (mut trie RootPathTrie) remove(path &TriePath) {
	parts := path.components.get()
	if parts.len==0 { return }
	mut current := 0
	for i in 0 .. parts.len-1 {
		current=trie.nodes[current].children[(*parts)[i]] or { return }
	}
	key := &(*parts)[parts.len-1]
	removed := trie.nodes[current].children[*key] or { return }
	trie.nodes[current].children.delete(*key)
	// Release the removed subtree's owned labels, paths and child maps now.
	// Its unused arena slots are reclaimed with the trie itself.
	mut pending := [removed]
	for pending.len > 0 {
		index := pending.pop()
		for _, child in trie.nodes[index].children { pending << child }
		trie.nodes[index] = Node{}
	}
}

// A missing mark leaves every component and the worktree root to explore.
// A negative mark excludes the marked directory and all its ancestors.
pub struct Lookup implements Owned {
pub:
	path string
	presence LabelPresence
	depth int
}

pub fn (trie &RootPathTrie) lookup(path &TriePath, label &string) Lookup {
	parts := path.components.get()
	mut current := 0
	mut marked := -1
	mut depth := parts.len + 1
	mut presence := LabelPresence.known_absent
	for i in 0 .. parts.len + 1 {
		if found := trie.nodes[current].labels[*label] {
			assert presence != .present || found == .present, 'label presence decreased along path'
			marked = current
			depth = parts.len - i
			presence = found
		}
		if i == parts.len { break }
		current = trie.nodes[current].children[(*parts)[i]] or { break }
	}
	return Lookup{
		path: if marked >= 0 { trie.nodes[marked].path.clone() } else { '' }
		presence: presence
		depth: depth
	}
}
