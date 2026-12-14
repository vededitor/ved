module extensioncli

import net.urllib
import os
import sync.arc
import json2

pub enum FeatureErrorKind { no_features themes_mixed icon_themes_mixed slash_commands_deprecated }
pub struct FeatureError {
pub:
	kind FeatureErrorKind
	sole_feature bool
}
pub fn (e FeatureError) code() int { return int(e.kind) }
pub fn (e FeatureError) msg() string {
	return match e.kind {
		.no_features { 'extension does not provide any features' }
		.themes_mixed { 'extension must not provide other features along with themes' }
		.icon_themes_mixed { 'extension must not provide other features along with icon themes' }
		.slash_commands_deprecated { 'Slash commands have been deprecated and the slash command API will be removed in a future release. '+if e.sole_feature { 'Slash command extensions will no longer be accepted at this time.' } else { 'Please remove any slash-command related code from your extension.' } }
	}
}

pub fn validate_extension_features(provides &[]Feature) ! {
	mut unique := map[Feature]bool{}
	for feature in provides { unique[*feature] = true }
	if unique.len == 0 { return FeatureError{kind:.no_features} }
	single := unique.len == 1
	if Feature.themes in unique && !single { return FeatureError{kind:.themes_mixed} }
	if Feature.icon_themes in unique && !single { return FeatureError{kind:.icon_themes_mixed} }
	if Feature.slash_commands in unique { return FeatureError{kind:.slash_commands_deprecated,sole_feature:single} }
}

fn whitespace(ch rune) bool { return (ch>=9 && ch<=13) || ch in [rune(0x20),0x85,0xa0,0x1680,0x2028,0x2029,0x202f,0x205f,0x3000] || (ch>=0x2000 && ch<=0x200a) }
fn trim(text &string) string {
	chars := text.runes()
	mut first:=0; mut last:=chars.len
	for first<last && whitespace(chars[first]) { first++ }
	for last>first && whitespace(chars[last-1]) { last-- }
	return chars[first..last].string()
}

pub fn validate_extension_manifest(manifest &Manifest) ! {
	name := trim(&manifest.name)
	if name.len == 0 { return error('extension manifest must specify a name') }
	description := if value:=manifest.description { trim(&value) } else { '' }
	if description.len == 0 { return error('extension manifest must specify a description') }
	if description.runes().len <= name.runes().len { return error('extension manifest description must be more expressive than the name') }
	mut nonblank := false
	for author in manifest.authors { if trim(&author).len > 0 { nonblank=true;break } }
	if !nonblank { return error('extension manifest must specify at least one author') }
	repository := if value:=manifest.repository { trim(&value) } else { '' }
	if repository.len == 0 { return error('extension manifest must specify a repository') }
	url := urllib.parse(repository.clone()) or { return error('extension manifest repository is not a valid URL: ${repository}') }
	if url.scheme.len == 0 || url.hostname().len == 0 { return error('extension manifest repository is not a valid URL: ${repository}') }
	if manifest.language_model_providers.len > 0 { return error('extension manifest must not provide language model providers, as these are currently unsupported') }
	mut names := manifest.language_servers.keys()
	names.sort()
	for server in names {
		entry := manifest.language_servers[server].clone()
		mut opt_in := entry.opt_in_languages.clone()
		opt_in.sort()
		for language in opt_in {
			if language !in entry.languages { return error('language server `${server}` lists `${language}` in `opt_in_languages`, but `${language}` is not listed in its `languages`') }
		}
	}
}

pub fn new_testing_context(manifest &Manifest, extension_path &string) TestingContext {
	mut resources := map[string]bool{}
	for path in manifest.snippets { resources[os.join_path(extension_path.clone(),path)] = true }
	return TestingContext{known_resources:resources}
}
pub fn (context &TestingContext) is_known_resource(path &string) bool { return *path in context.known_resources }

pub fn test_grammars(manifest &Manifest, extension_path &string, shared &arc.Arc[Host]) !map[string]Language {
	host:=shared.get()
	mut grammars:=map[string]Language{}
	for name in manifest.grammars {
		path:=os.join_path(extension_path.clone(),'grammars',name+'.wasm')
		bytes:=host.load_bytes(&path)!
		language:=host.load_grammar(&name,&bytes)!
		message:='loaded grammar ${name}';host.log(&message)
		grammars[name.clone()]=language
	}
	return grammars
}

fn validate_language_query(config &LanguageConfig, path &string, grammars &map[string]Language, host &Host) ! {
	name := config.grammar or { return error('language ${config.name} provides query ${*path} but no grammar') }
	grammar := grammars[name] or { return error("grammar not found: '${name}'") }
	query := host.load_text(path)!
	host.validate_query(&grammar, &query)!
}

pub fn test_languages(manifest &Manifest, extension_path &string, grammars &map[string]Language, context &TestingContext, shared &arc.Arc[Host]) ! {
	host:=shared.get()
	for relative in manifest.languages {
		directory:=os.join_path(extension_path.clone(),relative)
		config_path:=os.join_path(directory.clone(),'config.toml')
		config:=host.load_language_config(&config_path)!
		if grammar_name:=config.grammar { if grammar_name !in grammars { return error("grammar not found: '${grammar_name}'") } }
		entries:=host.read_dir(&directory)!
		for entry in entries {
			if !entry.utf8_name { continue }
			file_name:=os.file_name(entry.path.clone())
			if file_name.len==0 { continue }
			match file_name {
				'config.toml' {
					// Loaded above
				}
				'semantic_token_rules.json' { host.load_semantic_token_rules(&entry.path)! }
				'tasks.json' {
					bytes:=host.load_bytes(&entry.path) or { return error('Failed to read tasks file at ${entry.path}: ${err}') }
					host.parse_tasks(&bytes) or { return error('Failed to parse tasks file at ${entry.path}: ${err}') }
				}
				else {
					if host.is_query_file(&file_name) {
						validate_language_query(&config, &entry.path, grammars, host)!
					} else if file_name.ends_with('.scm') { return error('query ${file_name} is not supported by Zed and should be removed')
					} else if !context.is_known_resource(&entry.path) { return error("'${file_name}' is not a supported file in a language directory and should be removed") }
				}
			}
		}
		message:='loaded language ${config.name}';host.log(&message)
	}
}

pub fn test_themes(manifest &Manifest, extension_path &string, shared &arc.Arc[Host]) ! {
	host:=shared.get()
	for relative in manifest.themes {
		path:=os.join_path(extension_path.clone(),relative)
		bytes:=host.load_bytes(&path)!
		family:=host.parse_theme(&bytes)!
		message:='loaded theme family ${family.name}';host.log(&message)
		for theme in family.themes {
			if theme.deprecated_scrollbar_thumb_background { return error('Theme "${theme.name}" is using a deprecated style property: scrollbar_thumb.background. Use `scrollbar.thumb.background` instead.') }
		}
	}
}

pub fn test_snippets(manifest &Manifest, extension_path &string, shared &arc.Arc[Host]) ! {
	host:=shared.get()
	for relative in manifest.snippets {
		path:=os.join_path(extension_path.clone(),relative)
		bytes:=host.load_bytes(&path)!
		errors:=host.parse_snippets(&bytes,&path) or { return error('Failed to parse snippet file at "${path}": ${err}') }
		if errors.len>0 {
			suffix:=if errors.len==1 { '' } else { 's' }
			return error('Could not parse ${errors.len} snippet${suffix} in file "${path}":\n\n'+errors.join('\n'))
		}
	}
}

pub fn test_debug_adapter_schemas(manifest &Manifest, extension_path &string, shared &arc.Arc[Host]) ! {
	mut jobs:=[]SchemaJob{}
	for entry in manifest.debug_adapters { jobs << SchemaJob{entry:entry.clone(),extension_path:extension_path.clone(),host:shared.clone()} }
	if jobs.len>0 { shared.get().join_schema_checks(jobs)! }
}
pub struct SchemaJob implements Owned {
	entry DebugAdapterEntry
	extension_path string
	host arc.Arc[Host]
}
pub fn (job &SchemaJob) run() ! { validate_schema(&job.entry,&job.extension_path,&job.host)! }
fn validate_schema(entry &DebugAdapterEntry, extension_path &string, shared &arc.Arc[Host]) ! {
	host:=shared.get()
	relative:=host.build_schema_path(entry)!
	path:=os.join_path(extension_path.clone(),relative)
	text:=host.load_text(&path) or { return error('failed to read debug adapter schema for `${entry.name}` from `"${path}"`: ${err}') }
	_:=json2.decode[json2.Any](text.clone()) or { return error('Debug adapter schema for `${entry.name}`(path: `"${path}"`) is not a valid JSON: ${err}') }
}
