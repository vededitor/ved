// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

fn initialize_editor_components(mut r Runner, env &Environment, started u64) ! {
	initialize_sequence(mut r, [
		'editor::init'.to_owned(),
		'image_viewer::init'.to_owned(),
		'repl::notebook::init'.to_owned(),
		'diagnostics::init'.to_owned(),
		'audio::init'.to_owned(),
		'workspace::init'.to_owned(),
		'ui_prompt::init'.to_owned(),
		'go_to_line::init'.to_owned(),
		'file_finder::init'.to_owned(),
		'tab_switcher::init'.to_owned(),
		'outline::init'.to_owned(),
		'call_hierarchy::init'.to_owned(),
		'project_bookmarks::init'.to_owned(),
		'project_symbols::init'.to_owned(),
		'project_panel::init'.to_owned(),
		'outline_panel::init'.to_owned(),
		'tasks_ui::init'.to_owned(),
		'snippets_ui::init'.to_owned(),
		'channel::init'.to_owned(),
		'search::init'.to_owned(),
		'lsp_locations::init'.to_owned(),
		'PaneSearchBarCallbacks::set_global'.to_owned(),
		'vim::init'.to_owned(),
		'terminal_view::init'.to_owned(),
		'journal::init'.to_owned(),
		'encoding_selector::init'.to_owned(),
		'language_selector::init'.to_owned(),
		'line_ending_selector::init'.to_owned(),
		'lsp_command_selector::init'.to_owned(),
		'toolchain_selector::init'.to_owned(),
		'theme_selector::init'.to_owned(),
		'settings_profile_selector::init'.to_owned(),
		'language_tools::init'.to_owned(),
		'call::init'.to_owned(),
		'notifications::init'.to_owned(),
		'collab_ui::init'.to_owned(),
		'git_ui::init'.to_owned(),
		'feedback::init'.to_owned(),
		'markdown_preview::init'.to_owned(),
		'tabular_data_preview::init'.to_owned(),
		'svg_preview::init'.to_owned(),
		'onboarding::init'.to_owned(),
		'settings_ui::init'.to_owned(),
		'keymap_editor::init'.to_owned(),
		'extensions_ui::init'.to_owned(),
		'edit_prediction::init'.to_owned(),
		'inspector_ui::init'.to_owned(),
		'json_schema_store::init'.to_owned(),
	])!
	r.perform(Call{ op: .initialize, text: 'miniprofiler_ui::init'.to_owned(), number: started })!
	initialize(mut r, 'which_key::init'.to_owned())!
	if env.platform == .windows { initialize(mut r, 'etw_tracing::init'.to_owned())! }
}

fn initialize_open_stream(mut r Runner, env &Environment, args &Args, settings &Settings, listener &Reply) ! {
	mut urls := []string{}
	for arg in args.paths_or_urls { urls << parse_url_arg(mut r, arg.clone())! }
	assert args.diff.len % 2 == 0
	mut pairs := []DiffPair{}
	mut diff_all := false
	for i := 0; i < args.diff.len; i += 2 {
		if !diff_all {
			diff_all = r.flag(Call{ op: .is_directory, text: args.diff[i].clone() })! || r.flag(Call{ op: .is_directory, text: args.diff[i + 1].clone() })!
		}
		pairs << DiffPair{ old_path: args.diff[i].clone(), new_path: args.diff[i + 1].clone() }
	}
	if urls.len > 0 || pairs.len > 0 {
		r.perform(Call{
			op:        .listener_send
			raw:       RawOpenRequest{
				urls:          urls
				diff_paths:    pairs
				diff_all:      diff_all
				dev_container: args.dev_container
				wsl:           if env.platform == .windows {
					args.wsl.clone()
				} else {
					Text{}
				}
			}
			resources: listener.resources.clone()
		})!
	}
	session := r.checked(Call{ op: .current_session })!
	initial := r.effect(Call{ op: .try_open_request, resources: listener.resources.clone() })!
	mut present := false
	mut request := OpenRequest{}
	if initial.failure.len == 0 && initial.present {
		parsed := r.logged(Call{ op: .parse_open_request, raw: initial.raw.clone() }, '')!
		if parsed.failure.len == 0 {
			present = true
			request = parsed.request.clone()
		}
	}
	full := !present || request.is_focus_app_only()
	restore := r.checked(Call{
		op:  .spawn_shared
		job: JobSpec{
			kind:        if full {
				.restore_workspace
			} else {
				.startup_request
			}
			request:     request
			environment: env.clone()
			settings:    settings.clone()
			deadline:    if full {
				Number{}
			} else {
				Number{ present: true, value: r.now_ms() + 5000 }
			}
		}
	})!
	first_window := r.checked(Call{ op: .first_window_subscription, flag: full, handler: .first_window })!
	r.perform(Call{ op: .schedule_local, job: JobSpec{ kind: .garbage_collect, settings: session.settings.clone(), resource: restore.resources.clone() } })!
	initialize(mut r, 'component_preview::init'.to_owned())!
	mut dependencies := restore.resources.clone()
	dependencies << first_window.resources.clone()
	dependencies << listener.resources.clone()
	r.perform(Call{ op: .schedule_local, job: JobSpec{ kind: .open_loop, environment: env.clone(), settings: settings.clone(), resource: dependencies } })!
}

fn open_loop(mut r Runner, spec &JobSpec) !bool {
	if spec.resource.len < 3 {
		return error('open stream requires restore, first-window and receiver owners')
	}
	r.cycle_prefix = 0
	incoming := r.checked(Call{ op: .next_open_request, resources: [spec.resource[2].clone()] })!
	if !incoming.present { return false }
	restored := r.begin(Call{ op: .await_future, resources: [spec.resource[0].clone()] })!
	first := r.begin(Call{ op: .await_future, resources: [spec.resource[1].clone()] })!
	restore_ready := r.poll_once(restored)!
	if !restore_ready.ready {
		window_ready := r.poll_once(first)!
		if !window_ready.ready { return PendingError{} }
		r.cancel_pending(restored)
	} else {
		r.cancel_pending(first)
	}
	parsed := r.logged(Call{ op: .parse_open_request, raw: incoming.raw.clone() }, '')!
	if parsed.failure.len == 0 {
		settings := r.checked(Call{ op: .current_settings })!
		schedule(mut r, .open_request, &spec.environment, &settings.settings, parsed.request.clone())!
	}
	return true
}

// Bodies of the source's registered pane callbacks stay local. Native resources
// retain the language registry, toolbar and window supplied at invocation.
pub fn setup_search_bar(mut r Runner, context &Reply) ! {
	search := r.checked(Call{ op: .search_bar_new, resources: context.resources.clone(), window: context.window.clone() })!
	mut owners := context.resources.clone()
	owners << search.resources.clone()
	r.perform(Call{ op: .toolbar_add_item, resources: owners, window: context.window.clone() })!
}

pub fn register_pane_search_actions(mut r Runner, context &Reply) ! {
	r.perform(Call{ op: .register_search_actions, resources: context.resources.clone(), window: context.window.clone() })!
}
