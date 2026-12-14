// SPDX-License-Identifier: GPL-3.0-or-later
module storedprompts

import sync.arc

pub fn load['a](fs arc.Arc[FsHandle], stdout_is_a_pty bool, cx &'a App, mut host LoadingHost) arc.Arc[PromptBuilder] {
	mut repo_path := ?string(none)
	if stdout_is_a_pty {
		if path := host.current_dir() {
			repo_path = path
		} else {
			host.log(.error, err.msg())
		}
	}
	params := PromptLoadingParams{ fs: fs.clone(), repo_path: repo_path, cx: cx }
	if builder := new_builder(params, mut host) {
		return arc.new(builder)
	} else {
		host.log(.error, err.msg())
	}
	fallback := new_builder(none, mut host) or { panic(err) }
	return arc.new(fallback)
}

pub fn new_builder['a](params ?PromptLoadingParams['a], mut host LoadingHost) !PromptBuilder {
	engine := host.new_engine()
	register_built_in_templates(&engine, mut host)!
	shared_engine := arc.new(engine)
	if loading := params {
		watch_fs_for_template_overrides(loading, shared_engine.clone(), mut host)
	}
	return PromptBuilder{ engine: shared_engine }
}

pub fn watch_fs_for_template_overrides['a](params PromptLoadingParams['a], engine arc.Arc[Engine], mut host LoadingHost) {
	directory := host.prompt_overrides_dir(params.repo_path)
	job := TemplateWatch{ fs: params.fs.clone(), engine: engine, directory: directory }
	task := host.spawn_background(params.cx.id, job)
	task.detach()
}

pub fn register_built_in_templates[H](engine &Engine, mut host H) ! {
	prefix := 'prompts'
	for path in host.list_assets(&prefix)! {
		name := path.all_after_last('/')
		if !name.ends_with('.hbs') { continue }
		id := name[..name.len - 4].clone()
		if asset := host.load_asset(&path) {
			if asset.found {
				host.log(.debug, 'Registering built-in prompt template: ${id}')
				text := normalize_line_endings(lossy_utf8(&asset.bytes))
				engine.register(engine.native.id, &id, &text)!
			}
		} else {
			host.log(.error, err.msg())
		}
	}
}

fn register_override(engine &Engine, name &string, content &string) ! {
	mut guard := engine.lock(engine.native.id)
	defer { guard.drop() }
	engine.register(engine.native.id, name, content)!
}
