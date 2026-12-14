// SPDX-License-Identifier: GPL-3.0-or-later
module extensionmanifest

import modules.foundation.relpath
import sync.arc

pub struct SchemaVersion implements Copy {
pub:
	value int
}

pub const schema_zero = SchemaVersion{0}
pub const schema_current = SchemaVersion{1}

pub fn (version SchemaVersion) str() string { return version.value.str() }

pub fn (version SchemaVersion) is_v0() bool { return version.value == 0 }

struct TextStorage {
	value string
}

pub struct SharedText implements Owned {
	owner arc.Arc[TextStorage]
}

pub fn shared_text(value string) SharedText { return SharedText{arc.new(TextStorage{value})} }

pub fn (text &SharedText) clone() SharedText { return SharedText{text.owner.clone()} }

pub fn (text &SharedText) text() string { return text.owner.get().value.clone() }

pub struct ExtensionSnippets implements Owned, IClone {
pub:
	single     bool
	paths_list []string
}

pub fn snippets_from_str(value &string) ExtensionSnippets {
	return ExtensionSnippets{true, [value.clone()]}
}

pub fn (snippets &'a ExtensionSnippets) paths['a]() &'a []string { return &snippets.paths_list }

pub enum ExtensionLibraryKind {
	rust
}

pub struct LibManifestEntry implements Owned, IClone {
pub mut:
	kind    ?ExtensionLibraryKind
	version ?string
}

pub struct GrammarManifestEntry implements Owned, IClone {
pub:
	repository string
	rev        string
	path       ?string
}

pub struct LanguageServerManifestEntry implements Owned, IClone {
pub:
	language          ?string
	languages_list    []string
	language_ids      map[string]string
	code_action_kinds ?[]string
	opt_in_values     []string
}

pub fn (entry &LanguageServerManifestEntry) languages() []string {
	if entry.languages_list.len != 0 { return entry.languages_list.clone() }
	if entry.language != none { return [entry.language.clone()] }
	return []string{}
}

pub fn (entry &'a LanguageServerManifestEntry) opt_in_languages['a]() &'a []string {
	return &entry.opt_in_values
}

pub fn (entry &LanguageServerManifestEntry) is_opt_in_for(language &string) bool {
	return *language in entry.opt_in_values
}

pub struct ContextServerManifestEntry implements Copy {}

pub struct SlashCommandManifestEntry implements Owned, IClone {
pub:
	description       string
	requires_argument bool
}

pub struct DebugAdapterManifestEntry implements Owned, IClone {
pub:
	schema_path ?relpath.RelPathBuf
}

pub struct DebugLocatorManifestEntry implements Copy {}

pub struct LanguageModelProviderManifestEntry implements Owned, IClone {
pub:
	name string
	icon ?string
}

// Sibling extension capability matching is injected through this typed contract.
// The manifest never grants permission merely because a command can be parsed.
pub interface ProcessCapability {
	allows(command &string, args &[]string) bool
}

pub struct ProcessExec implements Owned {
pub:
	matcher ProcessCapability
}

pub struct OtherCapability implements Owned {
pub:
	kind          string
	configuration string
}

pub type ExtensionCapability = ProcessExec | OtherCapability

pub struct OldExtensionManifest implements Owned {
pub:
	name        string
	version     SharedText
	description ?string
	repository  ?string
	authors     []string
	themes      map[string]relpath.RelPathBuf
	languages   map[string]relpath.RelPathBuf
	grammars    map[string]relpath.RelPathBuf
}

pub struct ExtensionManifest implements Owned {
pub:
	id                       SharedText
	name                     string
	version                  SharedText
	schema_version           SchemaVersion
	description              ?string
	repository               ?string
	authors                  []string
	language_servers         map[string]LanguageServerManifestEntry
	context_servers          map[string]ContextServerManifestEntry
	slash_commands           map[string]SlashCommandManifestEntry
	capabilities             []ExtensionCapability
	debug_adapters           map[string]DebugAdapterManifestEntry
	debug_locators           map[string]DebugLocatorManifestEntry
	language_model_providers map[string]LanguageModelProviderManifestEntry
pub mut:
	lib         LibManifestEntry
	themes      []relpath.RelPathBuf
	icon_themes []relpath.RelPathBuf
	languages   []relpath.RelPathBuf
	grammars    map[string]GrammarManifestEntry
	snippets    ?ExtensionSnippets
}

pub enum ExtensionProvides {
	languages
	themes
	icon_themes
	grammars
	language_servers
	debug_adapters
	context_servers
	agent_servers
	slash_commands
	indexed_docs_providers
	snippets
}

pub fn (manifest &ExtensionManifest) provides() []ExtensionProvides {
	mut result := []ExtensionProvides{}
	if manifest.themes.len > 0 { result << .themes }
	if manifest.icon_themes.len > 0 { result << .icon_themes }
	if manifest.languages.len > 0 { result << .languages }
	if manifest.grammars.len > 0 { result << .grammars }
	if manifest.language_servers.len > 0 { result << .language_servers }
	if manifest.context_servers.len > 0 { result << .context_servers }
	if manifest.snippets != none { result << .snippets }
	if manifest.debug_adapters.len > 0 { result << .debug_adapters }
	result.sort()
	return result
}

pub fn (manifest &ExtensionManifest) allow_exec(command &string, args &[]string) ! {
	for index in 0 .. manifest.capabilities.len {
		capability := &manifest.capabilities[index]
		if capability is ProcessExec {
			if capability.matcher.allows(command, args) { return }
		}
	}
	return error('capability for process:exec ${*command} ${*args} was not listed in the extension manifest')
}

pub struct RemoteLoad['a] {
	manifest &'a ExtensionManifest
}

pub fn (manifest &ExtensionManifest) allow_remote_load() bool {
	return manifest.language_servers.len > 0 || manifest.debug_adapters.len > 0 || manifest.debug_locators.len > 0
}

pub fn (manifest &'a ExtensionManifest) remote_load['a]() ?RemoteLoad['a] {
	if manifest.allow_remote_load() { return RemoteLoad['a]{manifest} }
	return none
}

pub fn (remote &RemoteLoad['a]) language_dependencies['a]() []string {
	mut result := []string{}
	mut servers := remote.manifest.language_servers.keys()
	servers.sort()
	for name in servers { result << remote.manifest.language_servers[name].languages() }
	return result
}

pub fn build_debug_adapter_schema_path(adapter_name &string, meta &DebugAdapterManifestEntry) !relpath.RelPathBuf {
	if meta.schema_path != none { return meta.schema_path.clone() }
	rooted := adapter_name.starts_with('/')
	mut name := adapter_name.trim_right('/')
	$if windows {
		name = name.trim_right('\\')
	}
	for name.ends_with('/.') {
		name = name[..name.len - 2].trim_right('/')
	}
	$if windows {
		for name.ends_with('\\.') {
			name = name[..name.len - 2].trim_right('/\\')
		}
	}
	mut start := 0
	for index in 0 .. name.len {
		if name[index] == `/` { start = index + 1 }
		$if windows {
			if name[index] == `\\` { start = index + 1 }
		}
	}
	filename := name[start..]
	if filename !in ['', '.', '..'] {
		mut stem_end := name.len
		for index := name.len - 1; index > start; index-- {
			if name[index] == `.` {
				stem_end = index
				break
			}
		}
		name = name[..stem_end] + '.json'
	}
	mut combined := 'debug_adapter_schemas/${name}'
	if rooted { combined = if name.len == 0 { '/'.to_owned() } else { name.clone() } }
	$if windows {
		if name.starts_with('\\') || (name.len > 2 && name[1] == `:`) { combined = name.clone() }
		return relpath.new_path(&combined, .windows)!.into_owned()
	} $else {
		return relpath.new_path(&combined, .unix)!.into_owned()
	}
}

fn sorted_unique_paths(paths &map[string]relpath.RelPathBuf) []relpath.RelPathBuf {
	mut result := []relpath.RelPathBuf{}
	for _, path in paths { result << path.clone() }
	result.sort_with_compare(fn (left &relpath.RelPathBuf, right &relpath.RelPathBuf) int {
		return left.cmp(right)
	})
	mut unique := []relpath.RelPathBuf{}
	for index in 0 .. result.len {
		if index == 0 {
			unique << result[index].clone()
		} else {
			previous := result[index - 1].clone()
			if result[index].cmp(&previous) != 0 { unique << result[index].clone() }
		}
	}
	return unique
}

pub fn manifest_from_old_manifest(old OldExtensionManifest, extension_id &string) ExtensionManifest {
	themes := sorted_unique_paths(&old.themes)
	languages := sorted_unique_paths(&old.languages)
	mut grammars := map[string]GrammarManifestEntry{}
	for key, _ in old.grammars { grammars[key.clone()] = GrammarManifestEntry{} }
	return ExtensionManifest{
		id:             shared_text(extension_id.clone())
		name:           old.name.clone()
		version:        old.version.clone()
		schema_version: schema_zero
		description:    if old.description != none {
			?string(old.description.clone())
		} else {
			none
		}
		repository:     if old.repository != none { ?string(old.repository.clone()) } else { none }
		authors:        old.authors.clone()
		themes:         themes
		languages:      languages
		grammars:       grammars
	}
}
