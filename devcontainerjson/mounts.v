// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerjson

// Parses a docker run --mount value. Owned fields are copied from the borrowed
// input; the caller retains its input buffer.
pub fn MountDefinition.parse(value &string) !MountDefinition {
	mut quoted := false
	mut start := 0
	mut parts := []string{}
	for i, c in *value {
		if c == `"` { quoted = !quoted }
		if c == `,` && !quoted {
			parts << value[start..i].trim_space()
			start = i + 1
		}
	}
	parts << value[start..].trim_space()
	if quoted { return error('mount string has an unbalanced quote: ${*value}') }
	mut mount := MountDefinition{}
	mut target := ?string(none)
	for part in parts {
		if part.len == 0 { continue }
		field := if part.len >= 2 && part.starts_with('"') && part.ends_with('"') {
			part[1..part.len - 1].replace('""', '"')
		} else {
			part.clone()
		}
		ix := field.index('=') or { -1 }
		key := if ix >= 0 { field[..ix].trim_space().to_lower() } else { field.to_lower() }
		val := if ix >= 0 { field[ix + 1..].trim_space() } else { '' }
		if ix >= 0 && key in ['source', 'src'] {
			mount.source = val.clone()
		} else if ix >= 0 && key in ['target', 'dst', 'destination'] {
			target = val.clone()
		} else if ix >= 0 && key == 'type' {
			mount.mount_type = val.clone()
		} else if key in ['readonly', 'ro'] {
			// Go's strconv.ParseBool false values, which Docker accepted before v29.2.1.
			mount.read_only = !(ix >= 0 && val in ['0', 'f', 'F', 'false', 'False', 'FALSE'])
		} else {
			mount.options << part.clone()
		}
	}
	mount.target = target or { return error("mount string missing 'target': ${*value}") }
	return mount
}

pub fn (mount &MountDefinition) str() string {
	mut kind := 'volume'
	if explicit := mount.mount_type {
		kind = explicit.clone()
	} else if source := mount.source {
		if source.starts_with('/') || source.starts_with('\\\\') || (source.len >= 3 && source[1..3] in [
			':\\',
			':/',
		]) {
			kind = 'bind'
		}
	}
	mut out := 'type=${kind}'
	if source := mount.source { out += ',' + quote_mount_field('source=${source}') }
	out += ',' + quote_mount_field('target=${mount.target}')
	if mount.read_only { out += ',readonly' }
	mut consistency := false
	for option in mount.options {
		out += ',${option}'
		field := option.trim('"')
		if at := field.index('=') {
			if field[..at].trim_space().to_lower() == 'consistency' { consistency = true }
		}
	}
	if !consistency { out += ',consistency=cached' }
	return out
}

fn quote_mount_field(field string) string {
	if field.contains_any(',"\n\r') { return '"' + field.replace('"', '""') + '"' }
	return field
}
