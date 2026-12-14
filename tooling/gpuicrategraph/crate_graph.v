// SPDX-License-Identifier: Apache-2.0
// Modified translation of tooling/xtask/src/tasks/gpui/crate_graph.rs.
module gpuicrategraph

import net.urllib

// These owned metadata records are the typed boundary to Guppy/Cargo metadata.
// Dependency links are already merged by package pair, as in Guppy: dev_only is
// false when the pair also has any normal or build dependency, including optional
// and platform-specific dependencies.
pub enum SourceKind {
	workspace
	path
	registry
	git
}

pub struct PackageSource {
pub:
	kind       SourceKind
	repository string
}

pub struct Package {
pub:
	name      string
	workspace bool
	source    PackageSource
}

pub struct Dependency {
pub:
	from     int
	to       int
	dev_only bool
}

@[heap]
pub struct PackageGraph implements Drop {
pub mut:
	packages []Package
	links    []Dependency
}

fn (mut graph PackageGraph) drop() {
	graph.packages.clear()
	graph.links.clear()
	graph.packages = []Package{}
	graph.links = []Dependency{}
}

pub interface MetadataCommand {
	build_graph() !PackageGraph
}

pub struct MissingMetadataCommand {}

pub fn (command &MissingMetadataCommand) build_graph() !PackageGraph {
	return error('Cargo/Guppy metadata adapter is not connected')
}

pub enum DependencyDirection {
	forward
	reverse
}

// Rust PackageSet borrows the graph. Moving/destroying the graph while this set
// remains in use is rejected by V's ownership checker.
pub struct PackageSet['graph] {
	graph &'graph PackageGraph
pub:
	indices []int
}

pub fn (set &PackageSet['graph]) len['graph]() int {
	return set.indices.len
}

pub fn (set &'a PackageSet['graph]) package['a, 'graph](index int) &'graph Package {
	return &set.graph.packages[set.indices[index]]
}

pub fn (set &PackageSet['graph]) names['graph](direction DependencyDirection) []string {
	mut indices := set.indices.clone()
	if direction == .forward {
		indices.reverse_in_place()
	}
	mut names := []string{}
	for index in indices {
		names << set.graph.packages[index].name.clone()
	}
	return names
}

pub fn load_workspace_graph(command &MetadataCommand) !PackageGraph {
	return command.build_graph() or {
		return error('failed to load the workspace crate graph: ${err.msg()}')
	}
}

pub fn is_gpui_root(package &Package) bool {
	return package.workspace && package.name.starts_with('gpui')
}

/// Returns all GPUI crates in the current workspace
pub fn gpui_crates['graph](graph &'graph PackageGraph) !PackageSet['graph] {
	mut roots := []int{}
	for index, package in graph.packages {
		if is_gpui_root(&package) {
			roots << index
		}
	}
	if roots.len == 0 {
		return error('no GPUI crates found in the workspace')
	}
	// we do not need dev dependencies for releases
	dependencies := reach(graph, &roots, .forward)!
	// Keep all workspace crates and Zed forks
	mut selected := []int{}
	for index in dependencies {
		package := &graph.packages[index]
		if package.workspace || is_zed_fork(&package.source) {
			selected << index
		}
	}
	return PackageSet['graph]{ graph: graph, indices: selected }
}

pub fn explain_crate['graph](graph &'graph PackageGraph, name &string) !PackageSet['graph] {
	crates := gpui_crates(graph)!
	mut selected := []int{}
	for index in crates.indices {
		if graph.packages[index].name == *name {
			selected << index
		}
	}
	if selected.len == 0 {
		return error('crate `${*name}` is not in the GPUI publish list')
	}
	dependents := reach(graph, &selected, .reverse)!
	dependencies := reach(graph, &crates.indices, .forward)!
	mut intersection := []int{}
	for index in dependencies {
		if index in dependents {
			intersection << index
		}
	}
	return PackageSet['graph]{ graph: graph, indices: intersection }
}

pub fn is_zed_fork(source &PackageSource) bool {
	if source.kind != .git {
		return false
	}
	normalized := normalize_special_url(&source.repository)
	url := urllib.parse(normalized) or { return false }
	if url.hostname().to_lower() != 'github.com' {
		return false
	}
	if url.port().len > 0 && url.port().u64() > 65535 {
		return false
	}
	path := url.escaped_path()
	segments := normalized_path_segments(&path)
	return segments.len >= 2 && segments[0].to_lower() == 'zed-industries' && segments[1].len > 0
}

// Rust url::Url applies WHATWG special-scheme separators and removes both
// literal and percent-encoded dot segments. Preserve escaped path segments:
// percent-encoded owner characters and slashes are not decoded by path_segments.
fn normalize_special_url(repository &string) string {
	clean := repository.replace('\t', '').replace('\r', '').replace('\n', '')
	mut first := 0
	mut last := clean.len
	for first < last && clean[first] <= 32 { first++ }
	for last > first && clean[last - 1] <= 32 { last-- }
	trimmed := clean[first..last]
	colon := trimmed.index(':') or { return trimmed.clone() }
	scheme := trimmed[..colon].to_lower()
	if scheme !in ['http', 'https', 'ws', 'wss', 'ftp', 'file'] { return trimmed.clone() }
	rest := trimmed[colon + 1..].replace('\\', '/')
	if scheme == 'file' { return '${scheme}:${rest}' }
	return '${scheme}://${rest.trim_left('/')}'
}

fn normalized_path_segments(path &string) []string {
	if !path.starts_with('/') { return []string{} }
	parts := path.split('/')
	mut segments := []string{}
	for index := 1; index < parts.len; index++ {
		part := &parts[index]
		lower := part.to_lower()
		if lower in ['..', '.%2e', '%2e.', '%2e%2e'] {
			if segments.len > 0 { _ = segments.pop() }
			if index + 1 == parts.len { segments << ''.to_owned() }
		} else if lower in ['.', '%2e'] {
			if index + 1 == parts.len { segments << ''.to_owned() }
		} else {
			segments << part.clone()
		}
	}
	return segments
}

// Guppy's query boundary expressed over typed package IDs. A DFS retains paths
// through excluded registry crates, so a kept fork remains before its dependent.
fn reach(graph &PackageGraph, roots &[]int, direction DependencyDirection) ![]int {
	mut states := []u8{len: graph.packages.len}
	mut ordered := []int{}
	for root in roots {
		visit(graph, root, direction, mut states, mut ordered)!
	}
	return ordered
}

fn visit(graph &PackageGraph, index int, direction DependencyDirection, mut states []u8, mut ordered []int) ! {
	if index < 0 || index >= graph.packages.len {
		return error('unknown package ID ${index}')
	}
	if states[index] == 2 {
		return
	}
	if states[index] == 1 {
		// Guppy permits dependency cycles (notably dev edges). Development-only
		// edges have already been removed; a repeated node needs no second visit.
		return
	}
	states[index] = 1
	for link in graph.links {
		if link.dev_only {
			continue
		}
		if direction == .forward && link.from == index {
			visit(graph, link.to, direction, mut states, mut ordered)!
		} else if direction == .reverse && link.to == index {
			visit(graph, link.from, direction, mut states, mut ordered)!
		}
	}
	states[index] = 2
	ordered << index
}
