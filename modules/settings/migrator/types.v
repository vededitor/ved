// SPDX-License-Identifier: GPL-3.0-or-later
module migrator

pub enum MigrationKind {
	tree_sitter
	json
}

pub struct MigrationType implements Owned, IClone {
pub:
	kind        MigrationKind
	module_name string
	member_name string
	query_name  string
}

pub struct MigrationPlan implements Owned, IClone {
pub:
	values []MigrationType
}

pub struct QueryDefinition implements Owned, IClone {
pub:
	name        string
	module_name string
	member_name string
}

pub struct QueryDefinitions implements Owned, IClone {
pub:
	values []QueryDefinition
}

pub struct MigrationPattern implements Owned, IClone {
pub:
	query_source  string
	callback_name string
}

// Rust's &'static pattern slice is retained as owning immutable pattern data.
pub struct MigrationPatterns implements Owned, IClone {
pub:
	values []MigrationPattern
}

pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct Edit implements Owned, IClone {
pub:
	range       ByteRange
	replacement string
}

pub struct EditBatch implements Owned, IClone {
pub mut:
	values []Edit
}

pub struct Capture {
pub:
	index int
	range ByteRange
}

pub struct QueryMatch implements Owned, IClone {
pub:
	pattern_index int
	captures      []Capture
}

pub struct ParsedTree implements Owned, IClone {
pub:
	values []NativeHandle
}

pub struct MatchBatch implements Owned, IClone {
pub:
	cursor NativeHandle
	values []QueryMatch
}

pub struct PreparedTree implements Owned, IClone {
pub:
	descriptor MigrationType
	patterns   MigrationPatterns
	query      NativeHandle
	source     string
}

pub struct PreparedMigration implements Owned, IClone {
pub:
	descriptor MigrationType
	trees      []PreparedTree
}

pub struct PreparedPlan implements Owned, IClone {
pub:
	values []PreparedMigration
}

pub struct Migrator implements Owned {
pub:
	host Host
mut:
	queries []PreparedTree
}

// Explicit owning result for Rust Result<Option<String>>. An unchanged result
// has changed=false; changed text owns independent storage.
pub struct MigrationResult implements Owned, IClone {
pub:
	changed bool
	text    string
}

pub enum JsonKind {
	null_value
	boolean
	number
	string_value
	array
	object
}

// Matches serde_json's positive-integer, negative-integer and float variants.
pub enum JsonNumberKind {
	positive
	negative
	floating
}

pub struct JsonNode implements Owned, IClone {
pub mut:
	kind        JsonKind
	boolean     bool
	number_kind JsonNumberKind
	positive    u64
	negative    i64
	floating    f64
	text        string
	children    []int
	keys        []string
}

// A typed JSON value arena avoids escaping references to parser-owned values.
// Object keys are unique and align with children; child indexes form a tree.
pub struct JsonDocument implements Owned, IClone {
pub mut:
	nodes []JsonNode
	root  int
}

pub struct JsonPathPart implements Owned, IClone {
pub:
	is_index bool
	index    int
	key      string
}

// The formatting adapter may mutate current and path while producing edits.
// The source later applies those edits to the original stage input, in order.
pub struct JsonUpdate implements Owned, IClone {
pub mut:
	current string
	path    []JsonPathPart
	indent  int
	edits   []Edit
}
