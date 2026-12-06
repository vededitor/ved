module filterlanguages

import os
import json2
import toml
import encoding.utf8

pub struct LanguageConfig implements IClone {
pub:
	name          string
	path_suffixes []string
}

// The grammar embedding boundary supplies the full pinned config files.
pub struct EmbeddedConfig implements IClone {
pub:
	path    string
	content string
}

pub struct LanguageEntry implements IClone {
pub:
	name string
pub mut:
	extensions []string
}

pub struct FilterLanguagesArgs implements IClone {
pub:
	/// Comma-separated list of languages to include
	languages ?[]string
	/// Comma-separated list of file extensions to include (without leading dot)
	extensions ?[]string
	/// List all available languages and their extensions
	list bool
	/// Show statistics about language distribution in the input
	stats bool
	/// Include examples where language could not be detected
	include_unknown bool
	/// Show top N excluded file extensions after filtering
	show_top_excluded ?u64
}

pub struct CountEntry implements IClone {
pub:
	name  string
	count u64
}

pub struct FilterReport {
pub mut:
	total_count         u64
	included_count      u64
	unknown_count       u64
	excluded_extensions map[string]u64
	warnings            []string
}

pub struct StatsReport {
pub mut:
	total_count        u64
	language_counts    map[string]u64
	unknown_extensions map[string]u64
}

fn parse_language_config(content &string) ?LanguageConfig {
	if !utf8.validate_str(*content) { return none }
	doc := toml.parse_text(*content) or { return none }
	value := doc.value_opt('name') or { return none }
	if value !is string { return none }
	mut suffixes := []string{}
	if suffix_value := doc.value_opt('path_suffixes') {
		if suffix_value !is []toml.Any { return none }
		for suffix in suffix_value.array() {
			if suffix !is string { return none }
			suffixes << suffix.string()
		}
	}
	return LanguageConfig{ name: value.string(), path_suffixes: suffixes }
}

pub fn build_extension_to_language_map(files &[]EmbeddedConfig) map[string]string {
	mut result := map[string]string{}
	for index in 0 .. files.len {
		if !files[index].path.ends_with('config.toml') { continue }
		config := parse_language_config(&files[index].content) or { continue }
		for suffix in config.path_suffixes {
			result[unicode_lowercase(&suffix)] = config.name.clone()
		}
	}
	return result
}

// The development build takes its checkout path at runtime.
pub fn build_extension_to_language_map_dynamic(languages_dir &string) map[string]string {
	mut result := map[string]string{}
	entries := os.ls(*languages_dir) or { return result }
	for entry in entries {
		config_path := os.join_path(*languages_dir, entry, 'config.toml')
		content := os.read_file(config_path) or { continue }
		config := parse_language_config(&content) or { continue }
		for suffix in config.path_suffixes {
			result[unicode_lowercase(&suffix)] = config.name.clone()
		}
	}
	return result
}

pub fn get_all_languages(extension_map &map[string]string) []LanguageEntry {
	mut result := []LanguageEntry{}
	for ext, lang in extension_map {
		mut existing := -1
		for index in 0 .. result.len {
			if result[index].name == *lang {
				existing = index
				break
			}
		}
		if existing < 0 {
			result << LanguageEntry{ name: lang.clone(), extensions: [ext.clone()] }
		} else {
			result[existing].extensions << ext.clone()
		}
	}
	result.sort_with_compare(compare_language_entries)
	for index in 0 .. result.len { result[index].extensions.sort() }
	return result
}

// Rust Path::file_name skips final separators and `.` components and rejects `..`.
fn filename(path &string) ?string {
	mut value := path.trim_right('/')
	$if windows {
		value = value.replace('\\', '/').trim_right('/')
	}
	for value.ends_with('/.') { value = value[..value.len - 2].trim_right('/') }
	if value == '' || value == '.' || value == '..' || value.ends_with('/..') { return none }
	return value.all_after_last('/').clone()
}

fn extension(path &string) ?string {
	name := filename(path) or { return none }
	pos := name.last_index('.') or { return none }
	if pos == 0 { return none }
	return name[pos + 1..]
}

pub fn detect_language(cursor_path &string, extension_map &map[string]string) ?string {
	if ext := extension(cursor_path) {
		if lang := extension_map[unicode_lowercase(&ext)] { return lang.clone() }
	}
	if name := filename(cursor_path) {
		if lang := extension_map[unicode_lowercase(&name)] { return lang.clone() }
	}
	return none
}

pub fn get_extension(cursor_path &string) ?string {
	if ext := extension(cursor_path) { return unicode_lowercase(&ext) }
	if name := filename(cursor_path) { return unicode_lowercase(&name) }
	return none
}

pub fn get_cursor_path(line &string) ?string {
	_ := json_root_span(line) or { return none }
	value := json2.decode_standard[json2.Any](*line, strict: true) or { return none }
	if value is map[string]json2.Any {
		if field := value['cursor_path'] {
			if field is string { return field.clone() }
		}
	}
	return none
}

pub fn (mut report FilterReport) include_line(args &FilterLanguagesArgs, line &string, extension_map &map[string]string, allowed_languages &map[string]bool, allowed_extensions &map[string]bool) bool {
	if blank_line(line) { return false }
	report.total_count++
	path := get_cursor_path(line) or {
		if args.include_unknown {
			report.unknown_count++
			report.included_count++
			return true
		}
		return false
	}
	language := detect_language(&path, extension_map)
	unknown_language := language == none
	ext := get_extension(&path)
	mut matches_language := false
	if lang := language { matches_language = unicode_lowercase(&lang) in allowed_languages }
	mut matches_extension := false
	if detected := ext { matches_extension = detected in allowed_extensions }
	mut include := false
	if matches_language || matches_extension {
		include = true
	} else if unknown_language && args.include_unknown {
		report.unknown_count++
		include = true
	} else if detected := ext {
		report.excluded_extensions[detected]++
	}
	if include { report.included_count++ }
	return include
}

fn allowed_filters(args &FilterLanguagesArgs) !(map[string]bool, map[string]bool) {
	if args.languages == none && args.extensions == none {
		return error('--languages and/or --extensions is required (use --list to see available languages, or --stats to see input distribution)')
	}
	mut languages := map[string]bool{}
	mut extensions := map[string]bool{}
	if values := args.languages {
		for value in values { languages[unicode_lowercase(&value)] = true }
	}
	if values := args.extensions {
		for value in values { extensions[unicode_lowercase_trimmed(&value)] = true }
	}
	return languages, extensions
}

// Returns the same counts as the CLI while still writing the original JSONL lines.
// The provided map is the adapter for grammar configs embedded by Rust's fs_embed!.
pub fn run_filter_languages(args &FilterLanguagesArgs, inputs &[]string, output ?&string, extension_map &map[string]string) !FilterReport {
	if args.list {
		languages := get_all_languages(extension_map)
		println('Available languages (${languages.len}):\n')
		for entry in languages { println('  ${entry.name}: ${entry.extensions.join(', ')}') }
		return FilterReport{}
	}
	input_value := if inputs.len > 0 { inputs[0].clone() } else { '' }
	input_path := if inputs.len > 0 && inputs[0] != '-' {
		?&string(&input_value)
	} else {
		?&string(none)
	}
	if args.stats {
		path := input_path or { return error('input file is required for --stats (cannot use stdin)') }
		_ := run_stats(path, extension_map)!
		return FilterReport{}
	}
	allowed_languages, allowed_extensions := allowed_filters(args)!
	known := get_all_languages(extension_map)
	mut known_names := map[string]bool{}
	for entry in known { known_names[unicode_lowercase(&entry.name)] = true }
	mut report := FilterReport{}
	for lang, _ in &allowed_languages {
		if lang !in known_names {
			warning := "Warning: '${lang}' is not a recognized language name. Use --list to see available languages."
			eprintln(warning.clone())
			report.warnings << warning
		}
	}
	mut lines := read_lines_streaming(input_path)!
	defer { lines.close() }
	mut writer := open_writer(output)!
	defer { writer.close() }
	for {
		item := lines.next() or { return error('failed to read line: ${err}') }
		if !item.has_line { break }
		if report.include_line(args, &item.line, extension_map, &allowed_languages, &allowed_extensions) {
			writer.write_line(&item.line)!
		}
	}
	writer.flush()!
	eprintln('Filtered ${report.total_count} examples to ${report.included_count} (${report.unknown_count} unknown language)')
	if top_n := args.show_top_excluded {
		if report.excluded_extensions.len > 0 {
			sorted := sorted_counts(&report.excluded_extensions)
			count := int(if top_n < u64(sorted.len) { top_n } else { u64(sorted.len) })
			eprintln('\nTop ${count} excluded extensions:')
			for index in 0 .. count {
				eprintln('  ${sorted[index].count:6}  .${sorted[index].name}')
			}
		}
	}
	return report
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

pub fn sorted_counts(counts &map[string]u64) []CountEntry {
	mut result := []CountEntry{}
	for name, count in counts { result << CountEntry{ name: name.clone(), count: count } }
	result.sort(a.count > b.count)
	return result
}

pub fn run_stats(input &string, extension_map &map[string]string) !StatsReport {
	mut lines := read_lines_streaming(input)!
	defer { lines.close() }
	mut report := StatsReport{}
	for {
		item := lines.next() or { return error('failed to read line: ${err}') }
		if !item.has_line { break }
		if blank_line(&item.line) { continue }
		report.total_count++
		path := get_cursor_path(&item.line) or {
			report.language_counts['<no cursor_path>']++
			continue
		}
		if language := detect_language(&path, extension_map) {
			report.language_counts[language]++
		} else {
			ext := extension(&path) or { filename(&path) or { '<no extension>' } }
			report.unknown_extensions[ext]++
			report.language_counts['<unknown>']++
		}
	}
	counts := sorted_counts(&report.language_counts)
	println('Language distribution (${report.total_count} total examples):\n')
	for entry in counts {
		pct := f64(entry.count) / f64(report.total_count) * 100.0
		println('  ${entry.count:6} (${pct:5.1f}%)  ${entry.name}')
	}
	if report.unknown_extensions.len > 0 {
		println('\nUnknown extensions:')
		unknown := sorted_counts(&report.unknown_extensions)
		for index in 0 .. int_min(30, unknown.len) {
			println('  ${unknown[index].count:6}  .${unknown[index].name}')
		}
		if unknown.len > 30 { println('  ... and ${unknown.len - 30} more') }
	}
	return report
}

fn blank_line(line &string) bool {
	for value in line.runes() { if !utf8.is_space(value) { return false } }
	return true
}

fn unicode_lowercase_trimmed(value &string) string {
	trimmed := value.trim_left('.')
	return unicode_lowercase(&trimmed)
}

fn compare_language_entries(a &LanguageEntry, b &LanguageEntry) int {
	left := unicode_lowercase(&a.name)
	right := unicode_lowercase(&b.name)
	if left < right { return -1 }
	if left > right { return 1 }
	return 0
}
