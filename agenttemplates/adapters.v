module agenttemplates

// These types are the typed boundary to Serde JSON, prompt_store, Handlebars,
// and the asset loader. Native callbacks retain their own context explicitly.
pub enum ValueKind {
	null_value
	boolean
	integer
	unsigned_integer
	floating
	text
	array
	object
}

pub struct Value implements IClone {
pub:
	kind ValueKind
	boolean bool
	integer i64
	unsigned_integer u64
	floating f64
	text string
	array []Value
	object map[string]Value
}

pub fn (left &Value) equals(right &Value) bool {
	if left.kind != right.kind { return false }
	match left.kind {
		.null_value { return true }
		.boolean { return left.boolean == right.boolean }
		.integer { return left.integer == right.integer }
		.unsigned_integer { return left.unsigned_integer == right.unsigned_integer }
		.floating { return left.floating == right.floating }
		.text { return left.text == right.text }
		.array {
			if left.array.len != right.array.len { return false }
			for index in 0 .. left.array.len {
				if !left.array[index].equals(&right.array[index]) { return false }
			}
			return true
		}
		.object {
			if left.object.len != right.object.len { return false }
			for key, value in left.object {
				other := right.object[key] or { return false }
				if !value.equals(&other) { return false }
			}
			return true
		}
	}
}

pub struct ProjectContext implements IClone {
pub:
	serialized_fields map[string]Value
}

pub struct Helper implements IClone {
pub:
	parameters []Value
}

pub struct Output {
pub mut:
	text string
	write_error ?string
}

pub fn (mut output Output) write(text &string) ! {
	if failure := output.write_error { return error(failure) }
	output.text += *text
}

pub type ContainsHelper = fn (&Helper, mut Output) !

pub struct Assets {
pub:
	crate_relative string = 'src/templates'
	root_relative string = 'crates/agent/src/templates'
	include []string = ['*.hbs']
}

// id owns one native engine allocation. That allocation must retain all native
// callback context until release(id); callbacks must not retain borrowed V
// locals through the numeric id. The engine moves into Templates, and its one
// Drop call runs only when the last Arc owner is destroyed, including on errors.
// Host is borrowed only during construction and is never kept by Templates.
pub struct Handlebars implements Drop {
pub:
	id u64
	set_strict_mode fn (u64, bool) ! = missing_strict_mode
	register_helper fn (u64, &string, ContainsHelper) ! = missing_helper
	register_embed_templates fn (u64, &Assets) ! = missing_assets
	render fn (u64, &string, &Value) !string = missing_render
	release fn (u64) = missing_release
}

fn (mut engine Handlebars) drop() {
	engine.release(engine.id)
}

pub struct Host {
pub:
	new_handlebars fn () !Handlebars = missing_handlebars
}

fn missing_handlebars() !Handlebars { return error('Handlebars backend is not installed') }
fn missing_strict_mode(_ u64, _ bool) ! { return error('Handlebars strict mode adapter is not installed') }
fn missing_helper(_ u64, _ &string, _ ContainsHelper) ! { return error('Handlebars helper adapter is not installed') }
fn missing_assets(_ u64, _ &Assets) ! { return error('Handlebars asset adapter is not installed') }
fn missing_render(_ u64, _ &string, _ &Value) !string { return error('Handlebars rendering adapter is not installed') }
fn missing_release(id u64) {
	if id != 0 { panic('Handlebars release adapter is not installed') }
}
