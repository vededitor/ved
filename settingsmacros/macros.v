// Zed crates/settings_macros/src/settings_macros.rs, rank 1284.
module settingsmacros

pub enum TypeKind {
	named_struct
	tuple_struct
	unit_struct
	enum_type
	union_type
}

pub struct Field {
pub:
	name string
	type_name string
pub mut:
	attributes []string
}

pub struct Variant {
pub mut:
	fields []Field
}

pub struct TypeDescriptor {
pub:
	name string
	kind TypeKind
pub mut:
	fields []Field
	variants []Variant
}

pub enum MergeKind {
	fields
	replace
	nothing
}

pub struct MergePlan {
pub:
	type_name string
	kind MergeKind
	field_names []string
}

// Derives the MergeFrom trait for a struct. The source macro automatically
// calls merge_from on all fields. V uses a field plan consumed by the
// settings merge host instead of emitting Rust procedural-macro tokens.
//
// Example: MySettings has field1 (?string) and field2 (SomeOtherSettings).
// Both field names appear in its merge plan.
pub fn derive_merge_from(input &TypeDescriptor) !MergePlan {
	match input.kind {
		.named_struct, .tuple_struct {
			mut fields := []string{}
			for index, field in input.fields {
				fields << if input.kind == .tuple_struct { index.str() } else { field.name.clone() }
			}
			return MergePlan{type_name: input.name.clone(), kind: .fields, field_names: fields}
		}
		.unit_struct {
			// No fields to merge for unit structs.
			return MergePlan{type_name: input.name.clone(), kind: .nothing}
		}
		.enum_type {
			return MergePlan{type_name: input.name.clone(), kind: .replace}
		}
		.union_type { return error('MergeFrom cannot be derived for unions') }
	}
}

// Placeholder for heterogeneous setting values owned by the settings store.
// The host performs each field's typed merge, or clones the entire enum.
pub interface MergeHost {
mut:
	merge_field(target u64, source u64, field &string) !
	clone_replace(target u64, source u64) !
}

pub fn (plan &MergePlan) apply(target u64, source u64, mut host MergeHost) ! {
	match plan.kind {
		.fields {
			for field in plan.field_names { host.merge_field(target, source, &field)! }
		}
		.replace { host.clone_replace(target, source)! }
		.nothing {}
	}
}

pub struct SettingRegistration {
pub:
	type_name string
	global_value ?u64
	local_values []u64
}

// Registers the setting type with the SettingsStore. In Rust the derive
// requires a GPUI dependency; the V port supplies a typed store adapter.
// The adapter supplies Settings.from_settings and the stable type identity.
pub interface SettingsStoreHost {
mut:
	register(registration SettingRegistration) !
}

pub fn derive_register_setting(input &TypeDescriptor, mut store SettingsStoreHost) ! {
	store.register(SettingRegistration{type_name: input.name.clone()})!
}

// Adds serialization attributes to each optional field: default,
// skip_serializing_if none, and the settings fallible option deserializer.
// The V descriptor represents Option<T> as either ?T or Option<T>.
fn add_if_option(mut field Field) {
	name := field.type_name.trim_space()
	if !(name.starts_with('?') || (name.starts_with('Option<') && name.ends_with('>'))) {
		return
	}
	field.attributes << 'default'
	field.attributes << 'skip_serializing_if_none'
	field.attributes << 'deserialize_with=settings.fallible_options.deserialize'
}

pub fn with_fallible_options(mut input TypeDescriptor) ! {
	match input.kind {
		.named_struct, .tuple_struct {
			for i in 0 .. input.fields.len {
				add_if_option(mut input.fields[i])
			}
		}
		.unit_struct {}
		.enum_type {
			for i in 0 .. input.variants.len {
				for j in 0 .. input.variants[i].fields.len {
					add_if_option(mut input.variants[i].fields[j])
				}
			}
		}
		.union_type {
			return error('with_fallible_options can only be applied to struct or enum definitions.')
		}
	}
}
