module extensioncli

import json2

fn valid_manifest() Manifest { return Manifest{name:'Test',version:'1.0',description:'A useful test extension',authors:['A'],repository:'https://github.com/owner/repo'} }
fn reject_manifest(manifest Manifest, expected string) { validate_extension_manifest(&manifest) or { assert err.msg().contains(expected);return }; assert false }
fn test_manifest_validation_order_unicode_and_language_subsets() {
	manifest:=valid_manifest()
	validate_extension_manifest(&manifest) or { panic(err) }
	reject_manifest(Manifest{...valid_manifest(),name:'\u3000'},'specify a name')
	reject_manifest(Manifest{...valid_manifest(),description:none},'specify a description')
	reject_manifest(Manifest{...valid_manifest(),name:'éé',description:'éé'},'more expressive')
	reject_manifest(Manifest{...valid_manifest(),authors:['\u0085',' ']},'at least one author')
	reject_manifest(Manifest{...valid_manifest(),repository:'  '},'specify a repository')
	reject_manifest(Manifest{...valid_manifest(),repository:'mailto:user@example.com'},'not a valid URL')
	reject_manifest(Manifest{...valid_manifest(),repository:'//example.com/path'},'not a valid URL')
	reject_manifest(Manifest{...valid_manifest(),language_model_providers:['model']},'currently unsupported')
	reject_manifest(Manifest{...valid_manifest(),language_servers:{'server':LanguageServerEntry{languages:['Rust'],opt_in_languages:['Zig','Go']}}},'`Go`')
	unicode:=Manifest{...valid_manifest(),name:'é',description:'éé'}
	validate_extension_manifest(&unicode) or { panic(err) }
}
fn rejected_features(features []Feature, kind FeatureErrorKind, sole bool) {
	validate_extension_features(&features) or { assert err is FeatureError; if err is FeatureError { assert err.kind==kind;assert err.sole_feature==sole };return };assert false
}
fn test_feature_set_precedence_and_duplicates() {
	rejected_features([]Feature{},.no_features,false)
	rejected_features([Feature.themes,.languages],.themes_mixed,false)
	rejected_features([Feature.icon_themes,.slash_commands],.icon_themes_mixed,false)
	rejected_features([Feature.slash_commands],.slash_commands_deprecated,true)
	rejected_features([Feature.languages,.slash_commands],.slash_commands_deprecated,false)
	features:=[Feature.themes,.themes]
	validate_extension_features(&features) or { panic(err) }
	language_features:=[Feature.languages,.snippets,.debug_adapters]
	validate_extension_features(&language_features) or { panic(err) }
}
fn bytes_fixture(_ &string) ![]u8 { return '{}'.bytes() }
fn grammar_fixture(name &string, bytes &[]u8) !Language { assert bytes.len==2;return Language{handle:1,name:name.clone()} }
fn language_fixture(path &string) !LanguageConfig { assert path.ends_with('config.toml');return LanguageConfig{name:'Rust',grammar:'rust'} }
fn entries_fixture(_ &string) ![]DirectoryEntry { return [DirectoryEntry{path:'/extension/languages/rust/config.toml'},DirectoryEntry{path:'/extension/languages/rust/highlights.scm'},DirectoryEntry{path:'/extension/languages/rust/tasks.json'},DirectoryEntry{path:'/extension/languages/rust/semantic_token_rules.json'},DirectoryEntry{path:'/extension/languages/rust/snippets.json'}] }
fn text_fixture(_ &string) !string { return '{}' }
fn rules_fixture(_ &string) ! {}
fn tasks_fixture(bytes &[]u8) ! { assert bytes.len==2 }
fn query_fixture(language &Language, query &string) ! { assert language.handle==1 && *query=='{}' }
fn theme_fixture(_ &[]u8) !ThemeFamily { return ThemeFamily{name:'theme',themes:[Theme{name:'one'}]} }
fn deprecated_theme(_ &[]u8) !ThemeFamily { return ThemeFamily{name:'theme',themes:[Theme{name:'bad',deprecated_scrollbar_thumb_background:true}]} }
fn snippet_fixture(_ &[]u8, _ &string) ![]string { return []string{} }
fn bad_snippets(_ &[]u8, _ &string) ![]string { return ['first','second'] }
fn unknown_entries(_ &string) ![]DirectoryEntry { return [DirectoryEntry{path:'/extension/languages/rust/bad.scm'}] }
fn test_grammar_language_known_resource_and_resource_errors() {
	manifest:=Manifest{...valid_manifest(),languages:['languages/rust'],grammars:['rust'],snippets:['languages/rust/snippets.json']}
	path:='/extension'
	context:=new_testing_context(&manifest,&path)
	known:='/extension/languages/rust/snippets.json';unknown:='/extension/languages/rust/unknown.json'
	assert context.is_known_resource(&known) && !context.is_known_resource(&unknown)
	host:=shared_host(Host{load_bytes:bytes_fixture,load_grammar:grammar_fixture,load_language_config:language_fixture,read_dir:entries_fixture,load_text:text_fixture,load_semantic_token_rules:rules_fixture,parse_tasks:tasks_fixture,validate_query:query_fixture})
	grammars:=test_grammars(&manifest,&path,&host) or { panic(err) }
	assert grammars['rust'].name=='rust'
	test_languages(&manifest,&path,&grammars,&context,&host) or { panic(err) }
	bad:=shared_host(Host{load_language_config:language_fixture,read_dir:unknown_entries})
	test_languages(&manifest,&path,&grammars,&context,&bad) or { assert err.msg().contains('not supported by Zed');return }
	assert false
}
fn schema_executor(jobs []SchemaJob) ! { for job in jobs { job.run()! } }
fn test_theme_snippet_and_concurrent_schema_validation() {
	manifest:=Manifest{...valid_manifest(),themes:['theme.json'],snippets:['one.json'],debug_adapters:[DebugAdapterEntry{name:'A',schema_path:'a.json'},DebugAdapterEntry{name:'B',schema_path:'b.json'}]}
	path:='/extension'
	host:=shared_host(Host{load_bytes:bytes_fixture,parse_theme:theme_fixture,parse_snippets:snippet_fixture,load_text:text_fixture,join_schema_checks:schema_executor})
	test_themes(&manifest,&path,&host) or { panic(err) }
	test_snippets(&manifest,&path,&host) or { panic(err) }
	test_debug_adapter_schemas(&manifest,&path,&host) or { panic(err) }
	bad:=shared_host(Host{load_bytes:bytes_fixture,parse_theme:deprecated_theme,parse_snippets:bad_snippets})
	test_themes(&manifest,&path,&bad) or { assert err.msg().contains('scrollbar.thumb.background') }
	test_snippets(&manifest,&path,&bad) or { assert err.msg().contains('2 snippets') && err.msg().contains('first\nsecond');return }
	assert false
}
fn noop_init() ! {}
fn canonical(path &string) !string { return if path.starts_with('/') { path.clone() } else { '/cwd/'+path.clone() } }
fn current_dir() !string { return '/cwd' }
fn create_dir(_ &string) ! {}
fn load_manifest(_ &string) !Manifest { return Manifest{...valid_manifest(),themes:['theme.json']} }
fn compile_fixture(path &string, mut manifest Manifest, options &CompileOptions, scratch &string, agent &string) ! {
	assert *path=='/cwd/source' && *scratch=='/cwd/scratch'
	assert options.release && options.unbounded_concurrency
	assert *agent=='Zed Extension CLI/1 (linux; x86_64)'
	manifest.wasm_api_version='0.1.0'
}
fn remove_fixture(path &string, recursive bool, _ bool) ! { assert *path=='/cwd/out/archive' && recursive }
fn copy_fixture(_ &Manifest, source &string, target &string) ! { assert *source=='/cwd/source' && *target=='/cwd/out/archive' }
fn tar_fixture(spec &ProcessSpec) !ProcessOutput { assert spec.command=='tar' && spec.cwd=='/cwd/out';assert spec.args==['-czvf','archive.tar.gz','-C','archive','.'];return ProcessOutput{success:true} }
fn write_fixture(path &string, bytes &[]u8) ! {
	assert *path=='/cwd/out/manifest.json'
	text:=bytes.clone().bytestr()
	value:=json2.decode[json2.Any](text.clone())!
	assert value is map[string]json2.Any
	assert text.contains('0.1.0') && text.contains('themes')
}
fn test_full_packaging_pipeline_and_argument_parser() {
	argv:= ['zed-extension','--source-dir','source','--scratch-dir=scratch','--output-dir','out']
	args:=parse_args(&argv) or { panic(err) }
	assert args.source_dir=='source' && args.output_dir=='out' && args.scratch_dir=='scratch'
	host:=shared_host(Host{package_version:'1',os_name:'linux',architecture:'x86_64',init_wasm_store:noop_init,canonicalize:canonical,current_dir:current_dir,create_dir:create_dir,load_manifest:load_manifest,compile_extension:compile_fixture,load_bytes:bytes_fixture,parse_theme:theme_fixture,remove_dir:remove_fixture,copy_resources:copy_fixture,run:tar_fixture,write_file:write_fixture})
	run(args,&host) or { panic(err) }
}
