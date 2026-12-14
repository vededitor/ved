// Native tree-sitter node adapter for the June 2025 settings migrations.
module migrator

// All node references are indexes into a retained snapshot. Byte ranges
// reference the separately borrowed source. Native parser handles remain
// owned by the parser host.
pub struct MigrationNode {
pub:
	kind string
	range ByteRange
	children []int
	key ?int
	value ?int
	next_sibling ?int
	prev_sibling ?int
}

pub struct MigrationMatch {
pub:
	nodes []MigrationNode
	capture_nodes map[string]int
}

pub fn (matched &MigrationMatch) capture(name string) ?int {
	return matched.capture_nodes[name] or { none }
}

fn (matched &MigrationMatch) valid_node(id int) bool {
	return id >= 0 && id < matched.nodes.len
}

fn source_range(contents &string, range ByteRange) ?string {
	if range.start < 0 || range.end < range.start || range.end > contents.len { return none }
	return (*contents)[range.start..range.end].clone()
}

fn rust_whitespace(r rune) bool {
	return r in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680,
		0x2028, 0x2029, 0x202f, 0x205f, 0x3000] || (r >= 0x2000 && r <= 0x200a)
}
