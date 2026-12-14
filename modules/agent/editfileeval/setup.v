// SPDX-License-Identifier: GPL-3.0-or-later
module editfileeval

import modules.extensions.wasmhostv080 as api

pub struct LoadModelTask implements Owned {
mut:
	selected SelectedModel
	provider api.Handle
	jobs     []api.Job[api.Unit]
	done     bool
}

pub fn load_model(selected &SelectedModel, mut host Host) LoadModelTask {
	provider := host.provider(&selected.provider) or { panic('Provider not found') }
	job := host.begin_authenticate(provider.clone())
	return LoadModelTask{ selected: selected.clone(), provider: provider, jobs: [job] }
}

pub fn (mut task LoadModelTask) poll(mut host Host) api.NativePoll[Model] {
	assert !task.done
	mut auth := task.jobs[0].poll()
	if auth.state == .pending { return api.native_pending[Model]() }
	task.done = true
	task.jobs = []
	if auth.state == .failed { return api.native_failed[Model](auth.take_error()) }
	provider := host.provider(&task.selected.provider) or { panic('Provider not found') }
	models := host.provided_models(&provider)
	mut selected := []Model{}
	for i in 0 .. models.len {
		if models[i].id == task.selected.model {
			selected << models[i].clone()
			break
		}
	}
	// Retain the selected native identity, then retire the iterator's remaining
	// owners before the success return or Rust's missing-model panic.
	drop_owned(models)
	drop_owned(provider)
	if selected.len > 0 { return api.native_ready[Model](selected.pop()) }
	panic('Model ${task.selected.model} not found')
}

enum SetupStage {
	tree
	project
	authentication
	agent
	judge
	done
}

pub struct NewTestTask implements Owned {
mut:
	stage        SetupStage
	fs           api.Handle
	projects     []api.Handle
	unit_jobs    []api.Job[api.Unit]
	project_jobs []api.Job[api.Handle]
	auth_jobs    []api.Job[api.Unit]
	auth_done    []bool
	model_tasks  []LoadModelTask
	models       []Model
	agent        SelectedModel
	judge        SelectedModel
}

pub fn new_edit_tool_test(mut host Host) NewTestTask {
	host.allow_parking()
	fs := host.new_fake_fs()
	host.set_global_fs(fs.clone())
	host.install_test_settings(SettingsOptions{ ensure_final_newline_on_save: false, format_on_save_off: true })
	host.init_tokio()
	user_agent := 'agent tests'
	client := host.new_http_client(&user_agent) or { panic(err.msg()) }
	host.set_http_client(client)
	production := host.production_client()
	user_store := host.new_user_store(production.clone())
	host.init_language_model()
	host.register_token_listener(production.clone(), user_store.clone())
	host.init_language_models(user_store, production)
	job := host.begin_insert_tree(fs.clone(), '/root', '{}')
	return NewTestTask{ fs: fs, unit_jobs: [job] }
}

pub fn (mut task NewTestTask) poll(mut host Host) api.NativePoll[EditToolTest] {
	assert task.stage != .done
	for {
		match task.stage {
			.tree {
				mut result := task.unit_jobs[0].poll()
				if result.state == .pending { return api.native_pending[EditToolTest]() }
				if result.state == .failed {
					failure := result.take_error()
					panic(failure.display)
				}
				task.unit_jobs = []
				task.project_jobs << host.begin_project(task.fs.clone(), ['/root'])
				task.stage = .project
			}
			.project {
				mut result := task.project_jobs[0].poll()
				if result.state == .pending { return api.native_pending[EditToolTest]() }
				if result.state == .failed {
					failure := result.take_error()
					panic(failure.display)
				}
				task.projects << result.take()
				task.project_jobs = []
				agent_key := 'ZED_AGENT_MODEL'
				judge_key := 'ZED_JUDGE_MODEL'
				agent_name := host.environment(&agent_key) or { 'anthropic/claude-sonnet-4-6-latest'.to_owned() }
				judge_name := host.environment(&judge_key) or { 'anthropic/claude-sonnet-4-6-latest'.to_owned() }
				task.agent = host.parse_selected_model(&agent_name) or { panic(err.msg()) }
				task.judge = host.parse_selected_model(&judge_name) or { panic(err.msg()) }
				mut providers := host.providers()
				for providers.len > 0 {
					task.auth_jobs << host.begin_authenticate(providers.pop_left())
					task.auth_done << false
				}
				task.stage = .authentication
			}
			.authentication {
				mut complete := true
				for i in 0 .. task.auth_jobs.len {
					if task.auth_done[i] { continue }
					result := task.auth_jobs[i].poll()
					if result.state == .pending {
						complete = false
					} else {
						task.auth_done[i] = true
					}
					// Rust join_all deliberately ignores these authentication results.
				}
				if !complete { return api.native_pending[EditToolTest]() }
				task.auth_jobs = []
				task.model_tasks << load_model(&task.agent, mut host)
				task.stage = .agent
			}
			.agent, .judge {
				mut result := task.model_tasks[0].poll(mut host)
				if result.state == .pending { return api.native_pending[EditToolTest]() }
				if result.state == .failed {
					failure := result.take_error()
					panic(failure.display)
				}
				task.models << result.take()
				task.model_tasks = []
				if task.stage == .agent {
					task.model_tasks << load_model(&task.judge, mut host)
					task.stage = .judge
				} else {
					task.stage = .done
					effort := model_effort(&task.models[0])
					return api.native_ready[EditToolTest](EditToolTest{ fs: task.fs.clone(), project: task.projects.pop(), model: task.models.pop_left(), judge_model: task.models.pop_left(), model_thinking_effort: effort })
				}
			}
			.done { panic('polled completed setup') }
		}
	}
	return api.native_pending[EditToolTest]()
}
