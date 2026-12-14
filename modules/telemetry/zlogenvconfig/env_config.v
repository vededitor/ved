// SPDX-License-Identifier: Apache-2.0
module zlogenvconfig

import modules.telemetry.zlogfilter

// Use the actual filter's environment contract rather than a duplicate type.
pub fn parse(filter &string) !zlogfilter.EnvFilter {
	mut max_level := ?zlogfilter.LevelFilter(none)
	mut directive_names := []string{}
	mut directive_levels := []zlogfilter.LevelFilter{}
	for directive in filter.split(',') {
		if index := directive.index('=') {
			name := directive[..index].trim_space()
			level := directive[index + 1..].trim_space()
			if level.contains('=') {
				return error('Invalid directive: ${directive}')
			}
			parsed := parse_level(&level)!
			directive_names << normalize_name(&name)
			directive_levels << parsed
		} else {
			name := directive.trim_space()
			parsed := parse_level(&name) or {
				directive_names << normalize_name(&name)
				directive_levels << zlogfilter.LevelFilter.trace // Enable all levels.
				continue
			}
			if max_level != none {
				return error('Cannot set multiple max levels')
			}
			max_level = parsed
		}
	}
	return zlogfilter.EnvFilter{level_global: max_level, directive_names: directive_names, directive_levels: directive_levels}
}

fn normalize_name(name &string) string {
	mut result := name.clone()
	for result.ends_with('.rs') {
		result = result[..result.len - 3].clone()
	}
	return result
}

fn parse_level(level &string) !zlogfilter.LevelFilter {
	return match level.to_upper() {
		'TRACE' { zlogfilter.LevelFilter.trace }
		'DEBUG' { zlogfilter.LevelFilter.debug }
		'INFO' { zlogfilter.LevelFilter.info }
		'WARN' { zlogfilter.LevelFilter.warn }
		'ERROR' { zlogfilter.LevelFilter.error }
		'OFF', 'NONE' { zlogfilter.LevelFilter.off }
		else { return error('Invalid level: ${*level}') }
	}
}
