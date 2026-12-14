module clangdadapter

import os
import json2

const rust_whitespace = '\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'

pub struct Asset implements IClone {
pub:
	name   string
	url    string
	digest ?string
}

pub struct Release implements IClone {
pub:
	tag_name string
	assets   []Asset
}

pub struct BinaryVersion {
pub:
	name   string
	url    string
	digest ?string
}

pub struct BinaryMetadata {
pub:
	metadata_version int = 1
	digest           ?string
}

pub struct LanguageServerBinary implements IClone {
pub:
	path      string
	arguments []string
	env       ?map[string]string
}

pub interface InstallDelegate {
mut:
	latest_github_release(repository &string, require_assets bool, pre_release bool) !Release
	which(name &string) ?string
	read_metadata(path &string) ?BinaryMetadata
	try_exec(binary LanguageServerBinary) !
	download_server_binary(url &string, digest ?string, container &string, kind &string) !
	remove_matching(container &string, keep &string)
	write_metadata(metadata &BinaryMetadata, path &string) !
}

pub struct CLspAdapter {
pub:
	platform string = os.user_os()
	arch     string = host_arch()
}

fn host_arch() string {
	$if amd64 {
		return 'x86_64'
	}
	$if arm64 {
		return 'aarch64'
	}
	$if i386 {
		return 'x86'
	}
	return 'unsupported'
}

fn (adapter &CLspAdapter) exe_suffix() string {
	return if adapter.platform == 'windows' { '.exe' } else { '' }
}

pub fn (adapter &CLspAdapter) ensure_arch_compatibility() ! {
	if adapter.platform == 'linux' && adapter.arch !in ['x86_64', 'x86'] {
		return error('Clangd does not provide prebuilt binaries for ${adapter.arch} to fetch from GitHub. Consider installing the binary manually.')
	}
}

pub fn (adapter &CLspAdapter) fetch_latest_server_version(mut delegate InstallDelegate, pre_release bool) !BinaryVersion {
	adapter.ensure_arch_compatibility()!
	repository := 'clangd/clangd'
	release := delegate.latest_github_release(&repository, true, pre_release)!
	suffix := match adapter.platform {
		'macos' { 'mac' }
		'linux' { 'linux' }
		'windows' { 'windows' }
		else { return error('Running on unsupported os: ${adapter.platform}') }
	}
	asset_name := 'clangd-${suffix}-${release.tag_name}.zip'
	for asset in release.assets {
		if asset.name == asset_name {
			return BinaryVersion{ name: release.tag_name.clone(), url: asset.url.clone(), digest: asset.digest }
		}
	}
	return error('no asset found matching "${asset_name}"')
}

pub fn (adapter &CLspAdapter) check_if_user_installed(mut delegate InstallDelegate) ?LanguageServerBinary {
	name := adapter.name()
	path := delegate.which(&name) or { return none }
	return LanguageServerBinary{ path: path }
}

pub fn (adapter &CLspAdapter) fetch_server_binary(version BinaryVersion, container_dir string, mut delegate InstallDelegate) !LanguageServerBinary {
	// This entrypoint runs the Rust async-move body to completion. The version
	// and path are owned; the delegate is exclusively borrowed until completion.
	adapter.ensure_arch_compatibility()!
	version_dir := os.join_path(container_dir, 'clangd_${version.name}')
	binary_path := os.join_path(version_dir, 'bin', 'clangd${adapter.exe_suffix()}')
	binary := LanguageServerBinary{ path: binary_path.clone() }
	metadata_path := os.join_path(version_dir, 'metadata')
	if metadata := delegate.read_metadata(&metadata_path) {
		mut matches := true
		if actual := metadata.digest {
			if expected := version.digest { matches = actual == expected }
		}
		if matches {
			probe := LanguageServerBinary{ path: binary_path.clone(), arguments: ['--version'] }
			if _ := delegate.try_exec(probe) {
				return binary
			} else {
				eprintln('Unable to run ${binary_path} asset, redownloading: ${err}')
			}
		} else {
			eprintln('SHA-256 mismatch for ${binary_path} asset, downloading new asset.')
		}
	}
	kind := 'zip'
	delegate.download_server_binary(&version.url, version.digest, &container_dir, &kind)!
	delegate.remove_matching(&container_dir, &version_dir)
	metadata := BinaryMetadata{ digest: version.digest }
	delegate.write_metadata(&metadata, &metadata_path)!
	return binary
}

pub fn (adapter &CLspAdapter) cached_server_binary(container_dir string) ?LanguageServerBinary {
	return adapter.get_cached_server_binary(container_dir)
}

pub fn (adapter &CLspAdapter) get_cached_server_binary(container_dir string) ?LanguageServerBinary {
	entries := os.ls(container_dir) or { return none }
	mut last := ?string(none)
	for entry in entries {
		path := os.join_path(container_dir, entry)
		if os.is_dir(path) { last = path.clone() }
	}
	directory := last or { return none }
	binary := os.join_path(directory, 'bin', 'clangd${adapter.exe_suffix()}')
	if !os.exists(binary) { return none }
	return LanguageServerBinary{ path: binary }
}

pub fn (adapter &CLspAdapter) name() string { return 'clangd' }

pub struct TextRange {
pub:
	start int
	end   int
}

pub struct HighlightRun {
pub:
	range TextRange
	id    int
}

pub enum CompletionKind {
	unknown
	field
	constant
	variable
	function
	method
	structure
	interface_
	class_
	enum_
	enum_member
	keyword
	value
}

pub struct Completion {
pub:
	label        string
	label_detail ?string
	kind         CompletionKind
	detail       ?string
	filter_text  ?string
}

pub struct CodeLabel {
pub:
	text         string
	filter_range TextRange
	runs         []HighlightRun
}

pub interface Language {
	highlight_text(source &string, range TextRange) []HighlightRun
	highlight_id_for_name(name &string) ?int
}

fn plain_label(label string, filter_text ?string) CodeLabel {
	mut range := TextRange{ end: label.len }
	if filter := filter_text {
		if start := label.index(filter) {
			range = TextRange{ start: start, end: start + filter.len }
		}
	}
	return CodeLabel{ text: label, filter_range: range }
}

fn filter_range(text &string, filter_text ?string, fallback TextRange) TextRange {
	if filter := filter_text {
		if start := text.index(filter) { return TextRange{ start: start, end: start + filter.len } }
	}
	return fallback
}

pub fn (adapter &CLspAdapter) label_for_completion(completion &Completion, language &Language) ?CodeLabel {
	label_detail := if detail := completion.label_detail {
		detail.trim(rust_whitespace)
	} else {
		''
	}
	trimmed_prefix := if completion.label.starts_with('•') {
		completion.label['•'.len..]
	} else {
		completion.label.clone()
	}
	mut label := trimmed_prefix.trim(rust_whitespace)
	if label_detail != '' {
		if completion.kind !in [.function, .method] { label += ' ' }
		label += label_detail
	}
	if detail := completion.detail {
		if completion.kind in [.field, .constant, .variable, .function, .method] {
			text := '${detail} ${label}'
			mut source := text.clone()
			mut range := TextRange{ end: text.len }
			if completion.kind == .field {
				source = 'struct S { ${text} }'
				range = TextRange{ start: 11, end: 11 + text.len }
			}
			runs := language.highlight_text(&source, range)
			mut fallback := TextRange{ start: detail.len + 1, end: text.len }
			if completion.kind in [.function, .method] {
				if end := text.last_index('(') {
					if end > fallback.start {
						fallback = TextRange{ start: fallback.start, end: end }
					}
				}
			}
			return CodeLabel{ text: text.clone(), filter_range: filter_range(&text, completion.filter_text, fallback), runs: runs }
		}
	}
	if completion.kind != .unknown {
		name := match completion.kind {
			.structure, .interface_, .class_, .enum_ { 'type' }
			.enum_member { 'variant' }
			.keyword { 'keyword' }
			.value, .constant { 'constant' }
			else { return plain_label(label, completion.filter_text) }
		}
		if id := language.highlight_id_for_name(&name) {
			plain := plain_label(label, completion.filter_text)
			end := plain.text.last_index('(') or { plain.text.len }
			return CodeLabel{ text: plain.text.clone(), filter_range: plain.filter_range, runs: [HighlightRun{ range: TextRange{ end: end }, id: id }] }
		}
	}
	return plain_label(label, completion.filter_text)
}

pub enum SymbolKind {
	method
	function
	structure
	enum_
	interface_
	class_
	constant
	module_
	type_parameter
	unsupported
}

pub struct Symbol {
pub:
	name string
	kind SymbolKind
}

pub fn (adapter &CLspAdapter) label_for_symbol(symbol &Symbol, language &Language) ?CodeLabel {
	name := &symbol.name
	mut text := ''.to_owned()
	mut filter := TextRange{}
	mut display := TextRange{}
	match symbol.kind {
		.method, .function {
			text = 'void ${*name} () {}'
			filter = TextRange{ end: name.len }
			display = TextRange{ start: 5, end: 5 + name.len }
		}
		.structure {
			text = 'struct ${*name} {}'
			filter = TextRange{ start: 7, end: 7 + name.len }
			display = TextRange{ end: filter.end }
		}
		.enum_ {
			text = 'enum ${*name} {}'
			filter = TextRange{ start: 5, end: 5 + name.len }
			display = TextRange{ end: filter.end }
		}
		.interface_, .class_ {
			text = 'class ${*name} {}'
			filter = TextRange{ start: 6, end: 6 + name.len }
			display = TextRange{ end: filter.end }
		}
		.constant {
			text = 'const int ${*name} = 0;'
			filter = TextRange{ start: 10, end: 10 + name.len }
			display = TextRange{ end: filter.end }
		}
		.module_ {
			text = 'namespace ${*name} {}'
			filter = TextRange{ start: 10, end: 10 + name.len }
			display = TextRange{ end: filter.end }
		}
		.type_parameter {
			text = 'typename ${*name} {};'
			filter = TextRange{ start: 9, end: 9 + name.len }
			display = TextRange{ end: filter.end }
		}
		.unsupported { return none }
	}
	return CodeLabel{ text: text[display.start..display.end], filter_range: filter, runs: language.highlight_text(&text, display) }
}

pub struct InitializeParams {
pub mut:
	experimental ?json2.Any
}

fn deep_clone(value &json2.Any) json2.Any {
	return json2.decode[json2.Any](json2.encode(*value)) or { panic(err) }
}

fn merge_json(source &json2.Any, destination &json2.Any) json2.Any {
	if *source is map[string]json2.Any && *destination is map[string]json2.Any {
		mut result := deep_clone(destination).as_map()
		for key, value in source.as_map() {
			if old := cloned_member(&result, &key) {
				result[key] = merge_json(&value, &old)
			} else {
				result[key] = deep_clone(&value)
			}
		}
		return json2.Any(result)
	}
	return deep_clone(source)
}

pub fn (adapter &CLspAdapter) prepare_initialize_params(original InitializeParams) !InitializeParams {
	mut updated := original
	// enable clangd's dot-to-arrow feature.
	experimental := json2.decode[json2.Any]('{"textDocument":{"completion":{"editsNearCursor":true},"inactiveRegionsCapabilities":{"inactiveRegions":true}}}')!
	if previous := updated.experimental {
		updated.experimental = merge_json(&experimental, &previous)
	} else {
		updated.experimental = experimental
	}
	return updated
}

// clangd_ext is a sibling protocol helper. The tag is supplied by its decoder.
pub struct Diagnostic {
pub:
	inactive_region bool
}

pub fn (adapter &CLspAdapter) retain_old_diagnostic(previous &Diagnostic) bool {
	return previous.inactive_region
}

pub fn (adapter &CLspAdapter) underline_diagnostic(diagnostic &Diagnostic) bool {
	return !diagnostic.inactive_region
}

fn cloned_member(object &map[string]json2.Any, key &string) ?json2.Any {
	value := object[*key] or { return none }
	return deep_clone(&value)
}
