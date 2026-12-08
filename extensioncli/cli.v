module extensioncli

import os
import json2
import sync.arc

pub fn manifest_provides(manifest &Manifest) []Feature {
	mut features:=[]Feature{}
	if manifest.themes.len>0 { features<<Feature.themes }
	if manifest.icon_themes.len>0 { features<<Feature.icon_themes }
	if manifest.languages.len>0 { features<<Feature.languages }
	if manifest.language_servers.len>0 { features<<Feature.language_servers }
	if manifest.context_servers.len>0 { features<<Feature.context_servers }
	if manifest.slash_commands.len>0 { features<<Feature.slash_commands }
	if manifest.snippets.len>0 { features<<Feature.snippets }
	if manifest.debug_adapters.len>0 { features<<Feature.debug_adapters }
	if manifest.language_model_providers.len>0 { features<<Feature.language_model_providers }
	return features
}

pub fn parse_args(argv &[]string) !Args {
	mut values:=map[string]string{}
	mut i:=1
	for i<argv.len {
		arg:=argv[i].clone()
		mut key:=arg.clone()
		mut value:=''
		if separator:=arg.index('=') { key=arg[..separator];value=arg[separator+1..] }
		else { i++;if i>=argv.len { return error('missing value for ${arg}') };value=argv[i].clone() }
		if key !in ['--source-dir','--output-dir','--scratch-dir'] { return error('unknown option: ${key}') }
		if key in values { return error('duplicate option: ${key}') }
		values[key]=value
		i++
	}
	for key in ['--source-dir','--output-dir','--scratch-dir'] { if key !in values { return error('missing required option: ${key}') } }
	return Args{source_dir:values['--source-dir'].clone(),output_dir:values['--output-dir'].clone(),scratch_dir:values['--scratch-dir'].clone()}
}

pub fn run(args Args, shared &arc.Arc[Host]) ! {
	host:=shared.get()
	host.init_wasm_store()!
	extension_path:=host.canonicalize(&args.source_dir) or { return error('failed to canonicalize source_dir: ${err}') }
	host.create_dir(&args.scratch_dir) or { return error('failed to create scratch dir: ${err}') }
	scratch:=host.canonicalize(&args.scratch_dir) or { return error('failed to canonicalize scratch_dir: ${err}') }
	output:=if os.is_abs_path(args.output_dir) { args.output_dir.clone() } else { os.join_path(host.current_dir()!,args.output_dir.clone()) }
	log_message(shared,'loading extension manifest')
	mut manifest:=host.load_manifest(&extension_path)!
	log_message(shared,'compiling extension')
	user_agent:='Zed Extension CLI/${host.package_version} (${host.os_name}; ${host.architecture})'
	options:=CompileOptions{release:true,unbounded_concurrency:true}
	host.compile_extension(&extension_path,mut manifest,&options,&scratch,&user_agent) or { return error('failed to compile extension: ${err}') }
	validate_extension_manifest(&manifest)!
	provides:=manifest_provides(&manifest)
	validate_extension_features(&provides)!
	context:=new_testing_context(&manifest,&extension_path)
	grammars:=test_grammars(&manifest,&extension_path,shared)!
	test_languages(&manifest,&extension_path,&grammars,&context,shared)!
	log_message(shared,'validating themes')
	test_themes(&manifest,&extension_path,shared)!
	log_message(shared,'validating snippets')
	test_snippets(&manifest,&extension_path,shared)!
	log_message(shared,'validating debug adapter schemas')
	test_debug_adapter_schemas(&manifest,&extension_path,shared)!
	log_message(shared,'preparing archive directory')
	archive:=os.join_path(output.clone(),'archive')
	host.remove_dir(&archive,true,true) or {}
	log_message(shared,'copying extension resources')
	host.copy_resources(&manifest,&extension_path,&archive) or { return error('failed to copy extension resources: ${err}') }
	log_message(shared,'creating archive.tar.gz')
	spec:=ProcessSpec{command:'tar',cwd:output.clone(),args:['-czvf','archive.tar.gz','-C','archive','.']}
	tar:=host.run(&spec) or { return error('failed to run tar: ${err}') }
	if !tar.success { return error('failed to create archive.tar.gz: ${tar.stderr}') }
	api:=ApiManifest{name:manifest.name.clone(),version:manifest.version.clone(),description:manifest.description,authors:manifest.authors.clone(),schema_version:manifest.schema_version,repository:manifest.repository or { return error('missing repository in extension manifest') },wasm_api_version:manifest.wasm_api_version,provides:provides.clone()}
	encoded:=json2.encode(api)
	host.remove_dir(&archive,true,false)!
	path:=os.join_path(output.clone(),'manifest.json')
	bytes:=encoded.bytes()
	host.write_file(&path,&bytes)!
	log_message(shared,'extension packaged successfully')
}
fn log_message(shared &arc.Arc[Host], message string) { shared.get().log(&message) }
