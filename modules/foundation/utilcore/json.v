// SPDX-License-Identifier: GPL-3.0-or-later
module utilcore

pub enum JsonKind {
	null
	boolean
	number
	string
	array
	object
}

pub enum JsonNumberKind {
	positive_integer
	negative_integer
	floating_point
}

pub struct JsonNumber implements Copy {
pub:
	kind     JsonNumberKind
	positive u64
	negative i64
	floating f64
}

fn (number &JsonNumber) equals(other &JsonNumber) bool {
	if number.kind != other.kind { return false }
	return match number.kind {
		.positive_integer { number.positive == other.positive }
		.negative_integer { number.negative == other.negative }
		.floating_point { number.floating == other.floating }
	}
}

// Preserve serde_json::Number's unsigned, negative and floating-point variants.
pub struct Json implements IClone {
pub mut:
	kind       JsonKind
	boolean    bool
	number     JsonNumber
	text       string
	items      []Json
	properties map[string]Json
}

fn (value &Json) equals(other &Json) bool {
	if value.kind != other.kind { return false }
	return match value.kind {
		.null { true }
		.boolean { value.boolean == other.boolean }
		.number { value.number.equals(&other.number) }
		.string { value.text == other.text }
		.array {
			mut same := value.items.len == other.items.len
			if same {
				for i in 0 .. value.items.len {
					if !value.items[i].equals(&other.items[i]) {
						same = false
						break
					}
				}
			}
			same
		}
		.object {
			mut same := value.properties.len == other.properties.len
			if same {
				for key, entry in value.properties {
					if counterpart := other.properties[key] {
						if !entry.equals(&counterpart) {
							same = false
							break
						}
					} else {
						same = false
						break
					}
				}
			}
			same
		}
	}
}

pub fn merge_json_lenient_value_into(source Json, mut target Json) {
	if source.kind == .object && target.kind == .object {
		for key, value in source.properties {
			if key in target.properties {
				mut child := target.properties[key].clone()
				merge_json_lenient_value_into(value.clone(), mut child)
				target.properties[key] = child
			} else {
				target.properties[key] = value.clone()
			}
		}
	} else if source.kind == .array && target.kind == .array {
		for value in &source.items { target.items << value.clone() }
	} else {
		target = source.clone()
	}
}

// Merges `source` into `target`: objects are merged recursively, key by key;
// any other colliding value in `target` — including arrays — is replaced by
// `source`'s value wholesale.
pub fn merge_json_value_into(source Json, mut target Json) {
	if source.kind == .object && target.kind == .object {
		for key, value in source.properties {
			if key in target.properties {
				mut child := target.properties[key].clone()
				merge_json_value_into(value.clone(), mut child)
				target.properties[key] = child
			} else {
				target.properties[key] = value.clone()
			}
		}
	} else {
		target = source.clone()
	}
}

pub fn union_json_value_into(source Json, mut target Json) {
	if source.kind == .object && target.kind == .object {
		for key, value in source.properties {
			if key in target.properties {
				mut child := target.properties[key].clone()
				union_json_value_into(value.clone(), mut child)
				target.properties[key] = child
			} else {
				target.properties[key] = value.clone()
			}
		}
	} else if source.kind == .array && target.kind == .array {
		for value in &source.items {
			mut present := false
			for existing in &target.items {
				if existing.equals(value) {
					present = true
					break
				}
			}
			if !present { target.items << value.clone() }
		}
	} else {
		target = source.clone()
	}
}

pub fn merge_non_null_json_value_into(source Json, mut target Json) {
	if source.kind == .object {
		if target.kind != .object { target = Json{ kind: .object } }
		for key, value in source.properties {
			if key in target.properties {
				mut child := target.properties[key].clone()
				merge_non_null_json_value_into(value.clone(), mut child)
				target.properties[key] = child
			} else if value.kind != .null {
				target.properties[key] = value.clone()
			}
		}
	} else if source.kind != .null {
		target = source.clone()
	}
}
