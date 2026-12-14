// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerdocker

pub fn deserialize_string_or_int(value &Value) !string {
	if value.kind == .string_ { return value.text.clone() }
	if value.kind == .number && value.text.len > 0 {
		mut number := u64(0)
		for byte in value.text {
			if byte < `0` || byte > `9` { return error('expected a string or u32') }
			number = number * 10 + u64(byte - `0`)
			if number > 4294967295 { return error('expected a string or u32') }
		}
		return number.str()
	}
	return error('expected a string or u32')
}

pub fn deserialize_environment(value &Value, mut codec JsonCodec) !Optional[map[string]string] {
	if value.kind == .null_ { return Optional[map[string]string]{} }
	mut result := map[string]string{}
	match value.kind {
		.object {
			for key, entry in &value.object {
				if entry.kind == .null_ { continue }
				result[key.clone()] = if entry.kind == .string_ { entry.text.clone() } else { codec.serialize_json(entry) }
			}
		}
		.array {
			for entry in &value.array {
				if entry.kind != .string_ { continue }
				if index := entry.text.index('=') {
					result[entry.text[..index].to_owned()] = entry.text[index + 1..].to_owned()
				} else { result[entry.text.clone()] = ''.to_owned() }
			}
		}
		else { return Optional[map[string]string]{} }
	}
	return Optional[map[string]string]{value: result}
}

pub struct LabelsVisitor {}

pub fn (_ LabelsVisitor) expecting() string {
	return 'a sequence of strings or a map of string key-value pairs'
}

pub fn (_ LabelsVisitor) visit_seq(values &[]Value) !Optional[map[string]string] {
	mut result := map[string]string{}
	for value in values {
		if value.kind != .string_ { return error('expected a string label') }
		if index := value.text.index('=') {
			result[value.text[..index].to_owned()] = value.text[index + 1..].to_owned()
		}
	}
	return Optional[map[string]string]{value: result}
}

pub fn (_ LabelsVisitor) visit_map(values &map[string]Value) !Optional[map[string]string] {
	mut result := map[string]string{}
	for key, value in values {
		if value.kind != .string_ { return error('expected a string label') }
		result[key.clone()] = value.text.clone()
	}
	return Optional[map[string]string]{value: result}
}

pub fn (_ LabelsVisitor) visit_none() Optional[map[string]string] { return Optional[map[string]string]{} }
pub fn (_ LabelsVisitor) visit_unit() Optional[map[string]string] { return Optional[map[string]string]{} }

pub fn deserialize_labels(value &Value) !Optional[map[string]string] {
	visitor := LabelsVisitor{}
	return match value.kind {
		.null_ { visitor.visit_unit() }
		.array { visitor.visit_seq(&value.array)! }
		.object { visitor.visit_map(&value.object)! }
		else { return error(visitor.expecting()) }
	}
}

pub fn deserialize_compose_volumes(value &Value) ![]MountDefinition {
	if value.kind != .array { return error('expected a sequence of mounts') }
	mut result := []MountDefinition{}
	for entry in &value.array {
		match entry.kind {
			.object { result << mount_from_value(entry)! }
			.string_ {
				result << parse_compose_volume_string(&entry.text) or {
					return error('invalid volume string: ${entry.text}')
				}
			}
			else { return error('expected an object mount or a string') }
		}
	}
	return result
}

/// Parses Docker Compose short volume syntax: `[SOURCE:]TARGET[:MODE]`.
/// A leading drive letter (e.g. `C:`) on the source is treated as part of the
/// path rather than as a source/target separator.
pub fn parse_compose_volume_string(text &string) ?MountDefinition {
	// Find the colon that separates source from target, skipping a possible
	// Windows drive-letter prefix (single ASCII letter followed by `:`).
	start := if text.len >= 3 && ascii_letter((*text)[0]) && (*text)[1] == `:` && (*text)[2] in [`/`, `\\`] {
		// Skip past the drive letter prefix (e.g. "C:\")
		3
	} else { 0 }
	if relative := text[start..].index(':') {
		colon := start + relative
		rest := &(*text)[colon + 1..]
		// `rest` may itself start with a Windows drive letter, so skip past
		// that before looking for a second colon that would delimit the mode.
		mode_start := if rest.len >= 2 && ascii_letter((*rest)[0]) && (*rest)[1] == `:` { 2 } else { 0 }
		end := if index := rest[mode_start..].index(':') { mode_start + index } else { rest.len }
		if end == 0 { return none }
		return MountDefinition{source: text[..colon].to_owned(), target: rest[..end].to_owned()}
	}
	// No colon at all — anonymous volume with only a target path
	if text.len == 0 { return none }
	return MountDefinition{target: text.clone()}
}

fn ascii_letter(byte u8) bool { return (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`) }

pub fn deserialize_compose_top_level_volumes(value &Value) !map[string]DockerComposeVolume {
	if value.kind != .object { return error('expected a map of volumes') }
	mut result := map[string]DockerComposeVolume{}
	for key, entry in &value.object {
		if entry.kind == .null_ { result[key.clone()] = DockerComposeVolume{} }
		else {
			require_object(entry)!
			result[key.clone()] = DockerComposeVolume{name: (optional_string_field(entry, 'name')!).value}
		}
	}
	return result
}

pub fn deserialize_nullable_vec[T](value ?[]T) []T {
	if values := value { return values }
	return []T{}
}

pub fn deserialize_nullable_labels(value &Value, mut codec JsonCodec, mut logger Logger) !DockerConfigLabels {
	if value.kind == .null_ { return DockerConfigLabels{} }
	require_object(value)!
	if metadata := value.object['devcontainer.metadata'] {
		return DockerConfigLabels{metadata: (deserialize_metadata(&metadata, mut codec, mut logger)!).value}
	}
	return DockerConfigLabels{}
}

pub fn deserialize_metadata(value &Value, mut codec JsonCodec, mut logger Logger) !Optional[[]map[string]Value] {
	if value.kind == .null_ { return Optional[[]map[string]Value]{} }
	if value.kind != .string_ { return error('expected a string metadata label') }
	// The devcontainer metadata label can be either a JSON array (e.g. from
	// image-based devcontainers) or a single JSON object (e.g. from
	// docker-compose-based devcontainers created by the devcontainer CLI).
	// Handle both formats.
	parsed := codec.parse_json(&value.text) or {
		logger.log(.error, 'Error deserializing metadata: ${err.msg()}')
		return err
	}
	if parsed.kind == .object { return Optional[[]map[string]Value]{value: [parsed.object.clone()]} }
	if parsed.kind == .array {
		mut result := []map[string]Value{}
		mut valid := true
		for entry in &parsed.array {
			if entry.kind != .object { valid = false; break }
			result << entry.object.clone()
		}
		if valid { return Optional[[]map[string]Value]{value: result} }
	}
	logger.log(.error, 'Error deserializing metadata: expected a metadata object or array of objects')
	return error('expected a metadata object or array of objects')
}

/// Parses output of `docker ps -a --format={{ json . }}`. When a single
/// container matches the label filters, docker emits one JSON object; when
/// multiple match, it emits newline-delimited JSON (one object per line).
///
/// Returns `Ok(None)` for no matches, `Ok(Some(_))` for exactly one match,
/// and `DevContainerError::MultipleMatchingContainers` for ≥2 matches — the
/// spec expects identifying labels to be unique per project, so the caller
/// can't silently pick one.
pub fn parse_find_process_output(raw &string, mut codec JsonCodec) !Optional[DockerPs] {
	if only_rust_whitespace(raw) { return Optional[DockerPs]{} }
	values := codec.parse_json_stream(raw) or {
		return DevContainerError{kind: .command_failed, detail: 'failed to parse docker ps output: ${err.msg()}'}
	}
	mut containers := []DockerPs{}
	for value in &values {
		containers << docker_ps_from_value(value) or {
			return DevContainerError{kind: .command_failed, detail: 'failed to parse docker ps output: ${err.msg()}'}
		}
	}
	if containers.len == 0 { return Optional[DockerPs]{} }
	if containers.len == 1 { return Optional[DockerPs]{value: containers.pop()} }
	mut ids := []string{}
	for containers.len > 0 {
		container := containers.pop_left()
		ids << container.id
	}
	return DevContainerError{kind: .multiple_matching_containers, container_ids: ids}
}

fn only_rust_whitespace(text &string) bool {
	for character in text.runes() {
		if character >= 9 && character <= 13 { continue }
		if character >= 0x2000 && character <= 0x200a { continue }
		if character in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000] { continue }
		return false
	}
	return true
}
