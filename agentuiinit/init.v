// SPDX-License-Identifier: GPL-3.0-or-later
module agentuiinit

pub enum InitModule {
	thread_store
	prompt_store
	agent_panel
	context_server_configuration
	thread_metadata_store
	terminal_thread_metadata_store
	inline_assistant
	terminal_inline_assistant
}

pub enum WorkspaceCallback {
	registry
	profiles
	import_threads
	migration
}

pub struct WorkspaceObserver implements Owned, Drop {
pub:
	kind WorkspaceCallback
	fs   []Handle
}

pub struct WorkspaceAction implements Owned, Drop {
pub:
	kind WorkspaceCallback
	fs   []Handle
}

pub struct SkillsHook implements Copy {}

pub enum FlagsCallback {
	palette
	migration
}

pub struct FlagsObserver implements Owned, Drop {
pub:
	kind FlagsCallback
	fs   []Handle
}

pub fn (mut observer WorkspaceObserver) drop() {
	unsafe { observer.fs.free() }
}

pub fn (mut action WorkspaceAction) drop() {
	unsafe { action.fs.free() }
}

pub fn (mut observer FlagsObserver) drop() {
	unsafe { observer.fs.free() }
}

pub interface WorkspaceHost {
	MigrationHost
mut:
	workspaces() []WeakHandle
	agent_panel(workspace &Handle) ![]Handle
	refresh_skills(panel &Handle)
	register_workspace_action(workspace &Handle, action WorkspaceAction)
	register_manage_profiles(workspace &Handle)
	active_pane_items(workspace &Handle) []Handle
	registry_page(item &Handle) []Handle
	refresh_agent_registry(page &Handle)
	activate_item(workspace &Handle, page &Handle, activate_pane bool, focus_item bool)
	new_registry_page(workspace &Handle) Handle
	add_item_to_active_pane(workspace &Handle, page Handle, focus bool)
	import_threads_from_other_channels(workspace &Handle)
}

pub interface StartupHost {
	SettingsHost
	MigrationHost
mut:
	initialize_module(module InitModule, resources []Handle)
	install_skills_hook(hook SkillsHook)
	observe_workspaces(observer WorkspaceObserver)
	observe_flags(observer FlagsObserver)
	migrate_rules_to_skills_if_needed(fs Handle)
}

pub struct InitOptions implements Copy {
pub:
	is_new_install bool
	is_eval        bool
	test_support   bool
}

/// Initializes the `agent` crate.
pub fn init(fs Handle, prompt_builder Handle, language_registry Handle, options InitOptions, mut host StartupHost) {
	mut fs_owner := fs
	defer { fs_owner.drop() }
	mut prompt_owner := prompt_builder
	defer { prompt_owner.drop() }
	mut language_owner := language_registry
	defer { language_owner.drop() }
	host.initialize_module(.thread_store, []Handle{})
	host.initialize_module(.prompt_store, []Handle{})
	host.install_skills_hook(SkillsHook{})
	if !options.is_eval {
		// Initializing the language model from the user settings messes with the eval, so we only initialize them when
		// we're not running inside of the eval.
		init_language_model_settings(mut host)
	}
	host.initialize_module(.agent_panel, []Handle{})
	host.initialize_module(.context_server_configuration, [language_owner.clone(), fs_owner.clone()])
	host.initialize_module(.thread_metadata_store, []Handle{})
	host.initialize_module(.terminal_thread_metadata_store, []Handle{})
	host.initialize_module(.inline_assistant, [fs_owner.clone(), prompt_owner.clone()])
	host.initialize_module(.terminal_inline_assistant, [fs_owner.clone(), prompt_owner.clone()])
	host.observe_workspaces(WorkspaceObserver{ kind: .registry })
	host.observe_workspaces(WorkspaceObserver{ kind: .profiles })
	host.observe_workspaces(WorkspaceObserver{ kind: .import_threads })
	host.observe_workspaces(WorkspaceObserver{ kind: .migration, fs: [fs_owner.clone()] })
	// Update command palette filter based on AI settings
	update_command_palette_filter(mut host)
	// Watch for settings changes
	host.observe_settings(.palette)
	host.observe_flags(FlagsObserver{ kind: .palette })
	// Kick off the one-time migration of non-Default Rules to global
	// Skills. Test builds keep the old feature-flag deferral because
	// server flags are never received in `gpui::test` contexts, avoiding
	// sqlite worker activity that can race with the deterministic scheduler.
	if options.test_support {
		host.observe_flags(FlagsObserver{ kind: .migration, fs: [fs_owner.clone()] })
	} else {
		host.migrate_rules_to_skills_if_needed(fs_owner.clone())
	}
	maybe_backfill_editor_layout(fs_owner.clone(), options.is_new_install, mut host)
}

pub fn (_ SkillsHook) run(mut host WorkspaceHost) {
	mut workspaces := host.workspaces()
	defer { unsafe { workspaces.free() } }
	for weak in &workspaces {
		mut workspace := weak.upgrade() or { continue }
		defer { workspace.drop() }
		mut panels := host.agent_panel(&workspace) or { continue }
		defer { unsafe { panels.free() } }
		if panels.len > 0 {
			mut panel := panels[0].clone()
			defer { panel.drop() }
			host.refresh_skills(&panel)
		}
	}
}

pub fn (observer &WorkspaceObserver) created(workspace &Handle, mut host WorkspaceHost) {
	if observer.kind == .profiles {
		host.register_manage_profiles(workspace)
		return
	}
	host.register_workspace_action(workspace, WorkspaceAction{ kind: observer.kind, fs: observer.fs.clone() })
}

pub fn (action &WorkspaceAction) run(workspace &Handle, mut host WorkspaceHost) {
	match action.kind {
		.registry {
			mut items := host.active_pane_items(workspace)
			defer { unsafe { items.free() } }
			for item in &items {
				mut pages := host.registry_page(item)
				defer { unsafe { pages.free() } }
				if pages.len > 0 {
					mut page := pages[0].clone()
					defer { page.drop() }
					host.refresh_agent_registry(&page)
					host.activate_item(workspace, &page, true, true)
					return
				}
			}
			page := host.new_registry_page(workspace)
			host.add_item_to_active_pane(workspace, page, true)
		}
		.profiles { host.register_manage_profiles(workspace) }
		.import_threads { host.import_threads_from_other_channels(workspace) }
		.migration { rerun_rules_to_skills_migration(workspace, action.fs[0].clone(), mut host) }
	}
}

pub fn (observer &FlagsObserver) ready(mut host StartupHost) {
	match observer.kind {
		.palette {
			update_command_palette_filter(mut host)
		}
		.migration { host.migrate_rules_to_skills_if_needed(observer.fs[0].clone()) }
	}
}
