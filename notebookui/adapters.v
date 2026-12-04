// SPDX-License-Identifier: GPL-3.0-or-later
module notebookui

import sync.arc

pub struct OptionalId implements Copy {
pub:
	value ?u64
}

pub struct Host implements IClone {
pub:
	resource                arc.Arc[NativeResource]
	force_shutdown          fn (&NativeResource, &Handle) !Handle                     = missing_force_shutdown
	create_entity           fn (&NativeResource, EntityKind) !Handle                  = missing_create_entity
	new_list                fn (&NativeResource, uint, f32) !Handle                   = missing_new_list
	project_info            fn (&NativeResource, &Handle) !ProjectInfo                = missing_project_info
	worktree_path           fn (&NativeResource, &Handle, u64) !OptionalText          = missing_worktree_path
	temporary_directory     fn (&NativeResource) !string                              = missing_temporary_directory
	absolute_path           fn (&NativeResource, &Handle, &ProjectPath) !OptionalText = missing_absolute_path
	path_extension          fn (&NativeResource, &string) !string                     = missing_path_extension
	path_file_name          fn (&NativeResource, &string) !string                     = missing_path_file_name
	flags                   fn (&NativeResource) !Flags                                     = missing_flags
	observe_flag            fn (&NativeResource, FlagObserver) !Handle                      = missing_observe_flag
	subscribe               fn (&NativeResource, &Subscription) !Handle                     = missing_subscribe
	schedule                fn (&NativeResource, Job) !Handle                               = missing_schedule
	schedule_open           fn (&NativeResource, OpenJob) !Handle                           = missing_schedule_open
	refresh_python_specs    fn (&NativeResource, &Handle, u64) !Handle                      = missing_refresh_python_specs
	language_for_name       fn (&NativeResource, &Handle, &string) !Handle                  = missing_language_for_name
	load_cell               fn (&NativeResource, &LoadCell) !Cell                           = missing_load_cell
	cell_info               fn (&NativeResource, &Handle) !CellSnapshot                     = missing_cell_info
	cell_data               fn (&NativeResource, &Handle) !CellData                         = missing_cell_data
	cursor                  fn (&NativeResource, &Handle) !CursorSnapshot                   = missing_cursor
	active_spec             fn (&NativeResource, u64) !OptionalKernelSpecification          = missing_active_spec
	as_local_spec           fn (&NativeResource, &KernelSpecification) !KernelSpecification = missing_as_local_spec
	launch_native           fn (&NativeResource, &LaunchKernel) !Handle                     = missing_launch_native
	launch_remote           fn (&NativeResource, &LaunchKernel) !Handle                     = missing_launch_remote
	launch_ssh              fn (&NativeResource, &LaunchKernel) !Handle                     = missing_launch_ssh
	launch_wsl              fn (&NativeResource, &LaunchKernel) !Handle                     = missing_launch_wsl
	await_kernel            fn (&NativeResource, &Handle) !Handle                 = missing_await_kernel
	kernel_status           fn (&NativeResource, &Handle) !KernelStatus           = missing_kernel_status
	execute_message         fn (&NativeResource, &string) !Message                = missing_execute_message
	interrupt_message       fn (&NativeResource) !Message                         = missing_interrupt_message
	send_message            fn (&NativeResource, &Handle, &Message) !             = missing_send_message
	convert_kernel_metadata fn (&NativeResource, &KernelMetadata) !KernelMetadata = missing_convert_kernel_metadata
	convert_language_info   fn (&NativeResource, &string) !LanguageInfo           = missing_convert_language_info
	parse_notebook          fn (&NativeResource, &string) !ParsedNotebook         = missing_parse_notebook
	upgrade_format          fn (&NativeResource, &ParsedNotebook) !NotebookData   = missing_upgrade_format
	serialize_notebook      fn (&NativeResource, &NotebookData, bool) !string     = missing_serialize_notebook
	parse_json              fn (&NativeResource, &string) !Handle                 = missing_parse_json
	json_cells              fn (&NativeResource, &Handle) ![]Handle               = missing_json_cells
	json_has_id             fn (&NativeResource, &Handle) !bool                   = missing_json_has_id
	json_set_id             fn (&NativeResource, &Handle, &string) !              = missing_json_set_id
	serialize_json          fn (&NativeResource, &Handle) !string                 = missing_serialize_json
	uuid                    fn (&NativeResource) !string                            = missing_uuid
	open_buffer             fn (&NativeResource, &Handle, &ProjectPath) !Handle     = missing_open_buffer
	buffer_text             fn (&NativeResource, &Handle) !string                   = missing_buffer_text
	entry_id                fn (&NativeResource, &Handle, &ProjectPath) !OptionalId = missing_entry_id
	command                 fn (&NativeResource, &Command) !                        = missing_command
	platform_os             fn (&NativeResource) !string  = missing_platform_os
	log                     fn (&NativeResource, &string) = default_log
}

pub fn placeholder_host() Host { return Host{ resource: arc.new(NativeResource{}) } }

fn missing_create_entity(_ &NativeResource, _ EntityKind) !Handle {
	return error('notebookui: connect GPUI entity/focus/popover creation')
}

fn missing_new_list(_ &NativeResource, _ uint, _ f32) !Handle {
	return error('notebookui: connect ListState.new with top alignment')
}

fn missing_project_info(_ &NativeResource, _ &Handle) !ProjectInfo {
	return error('notebookui: connect Project languages/filesystem')
}

fn missing_worktree_path(_ &NativeResource, _ &Handle, _ u64) !OptionalText {
	return error('notebookui: connect Project.worktree absolute path')
}

fn missing_temporary_directory(_ &NativeResource) !string {
	return error('notebookui: connect platform temporary directory')
}

fn missing_absolute_path(_ &NativeResource, _ &Handle, _ &ProjectPath) !OptionalText {
	return error('notebookui: connect Project.absolute_path')
}

fn missing_path_extension(_ &NativeResource, _ &string) !string {
	return error('notebookui: connect platform Path.extension')
}

fn missing_path_file_name(_ &NativeResource, _ &string) !string {
	return error('notebookui: connect platform Path.file_name')
}

fn missing_flags(_ &NativeResource) !Flags {
	return error('notebookui: connect NotebookFeatureFlag and valid LOCAL_NOTEBOOK_DEV environment')
}

fn missing_observe_flag(_ &NativeResource, observer FlagObserver) !Handle {
	drop_owned(observer)
	return error('notebookui: connect owning feature-flag observation')
}

fn missing_subscribe(_ &NativeResource, _ &Subscription) !Handle {
	return error('notebookui: connect GPUI cell/editor/item subscriptions')
}

fn missing_schedule(_ &NativeResource, job Job) !Handle {
	drop_owned(job)
	return error('notebookui: connect owning async/shared task executor')
}

fn missing_schedule_open(_ &NativeResource, job OpenJob) !Handle {
	drop_owned(job)
	return error('notebookui: connect owning notebook project-item opening task')
}

fn missing_refresh_python_specs(_ &NativeResource, _ &Handle, _ u64) !Handle {
	return error('notebookui: connect ReplStore.refresh_python_kernelspecs')
}

fn missing_language_for_name(_ &NativeResource, _ &Handle, _ &string) !Handle {
	return error('notebookui: connect LanguageRegistry.language_for_name')
}

fn missing_load_cell(_ &NativeResource, _ &LoadCell) !Cell {
	return error('notebookui: connect CodeCell/MarkdownCell/RawCell construction and Cell.load')
}

fn missing_cell_info(_ &NativeResource, _ &Handle) !CellSnapshot {
	return error('notebookui: connect cell dirty/editing/output/singleton buffer state')
}

fn missing_cell_data(_ &NativeResource, _ &Handle) !CellData {
	return error('notebookui: connect Cell.to_nbformat_cell')
}

fn missing_cursor(_ &NativeResource, _ &Handle) !CursorSnapshot {
	return error('notebookui: connect editor display selections and max point')
}

fn missing_active_spec(_ &NativeResource, _ u64) !OptionalKernelSpecification {
	return error('notebookui: connect ReplStore.active_kernelspec without language filter')
}

fn missing_as_local_spec(_ &NativeResource, _ &KernelSpecification) !KernelSpecification {
	return error('notebookui: connect PythonEnvKernelSpecification.as_local_spec')
}

fn missing_launch_native(_ &NativeResource, _ &LaunchKernel) !Handle {
	return error('notebookui: connect NativeRunningKernel.new future')
}

fn missing_launch_remote(_ &NativeResource, _ &LaunchKernel) !Handle {
	return error('notebookui: connect RemoteRunningKernel.new future')
}

fn missing_launch_ssh(_ &NativeResource, _ &LaunchKernel) !Handle {
	return error('notebookui: connect SshRunningKernel.new future')
}

fn missing_launch_wsl(_ &NativeResource, _ &LaunchKernel) !Handle {
	return error('notebookui: connect WslRunningKernel.new future')
}

fn missing_await_kernel(_ &NativeResource, _ &Handle) !Handle {
	return error('notebookui: connect kernel launch future completion')
}

fn missing_kernel_status(_ &NativeResource, _ &Handle) !KernelStatus {
	return error('notebookui: connect RunningKernel execution state/status')
}

fn missing_execute_message(_ &NativeResource, _ &string) !Message {
	return error('notebookui: connect Jupyter ExecuteRequest defaults and generated header')
}

fn missing_interrupt_message(_ &NativeResource) !Message {
	return error('notebookui: connect Jupyter InterruptRequest and generated header')
}

fn missing_send_message(_ &NativeResource, _ &Handle, _ &Message) ! {
	return error('notebookui: connect RunningKernel.request_tx.try_send')
}

fn missing_convert_kernel_metadata(_ &NativeResource, _ &KernelMetadata) !KernelMetadata {
	return error('notebookui: connect serde_json nbformat KernelSpec conversion')
}

fn missing_convert_language_info(_ &NativeResource, _ &string) !LanguageInfo {
	return error('notebookui: connect serde_json nbformat LanguageInfo conversion')
}

fn missing_parse_notebook(_ &NativeResource, _ &string) !ParsedNotebook {
	return error('notebookui: connect nbformat.parse_notebook')
}

fn missing_upgrade_format(_ &NativeResource, _ &ParsedNotebook) !NotebookData {
	return error('notebookui: connect nbformat repair/legacy/v3 upgrade selected by parsed.kind')
}

fn missing_serialize_notebook(_ &NativeResource, _ &NotebookData, _ bool) !string {
	return error('notebookui: connect serde_json notebook serialization')
}

fn missing_parse_json(_ &NativeResource, _ &string) !Handle {
	return error('notebookui: connect serde_json Value parse')
}

fn missing_json_cells(_ &NativeResource, _ &Handle) ![]Handle {
	return error('notebookui: connect optional JSON cells array member')
}

fn missing_json_has_id(_ &NativeResource, _ &Handle) !bool {
	return error('notebookui: connect JSON cell id member existence, including null')
}

fn missing_json_set_id(_ &NativeResource, _ &Handle, _ &string) ! {
	return error('notebookui: connect JSON cell id member assignment')
}

fn missing_serialize_json(_ &NativeResource, _ &Handle) !string {
	return error('notebookui: connect serde_json Value compact serialization')
}

fn missing_uuid(_ &NativeResource) !string {
	return error('notebookui: connect Uuid.new_v4')
}

fn missing_open_buffer(_ &NativeResource, _ &Handle, _ &ProjectPath) !Handle {
	return error('notebookui: connect await Project.open_buffer')
}

fn missing_buffer_text(_ &NativeResource, _ &Handle) !string {
	return error('notebookui: connect Buffer.text')
}

fn missing_entry_id(_ &NativeResource, _ &Handle, _ &ProjectPath) !OptionalId {
	return error('notebookui: connect Project.entry_for_path')
}

fn missing_command(_ &NativeResource, _ &Command) ! {
	return error('notebookui: connect native editor/kernel/project/UI command')
}

fn missing_platform_os(_ &NativeResource) !string {
	return error('notebookui: connect GPUI platform default key context')
}

fn default_log(_ &NativeResource, text &string) { eprintln(*text) }

fn missing_force_shutdown(_ &NativeResource, _ &Handle) !Handle {
	return error('notebookui: connect RunningKernel.force_shutdown task')
}

fn (host &Host) emit(command Command) ! {
	host.command(host.resource.get(), &command) or {
		drop_owned(command)
		return err
	}
	drop_owned(command)
}

fn (host &Host) report(text string) {
	host.log(host.resource.get(), &text)
	drop_owned(text)
}

fn (host &Host) make_cell(request LoadCell) !Cell {
	result := host.load_cell(host.resource.get(), &request) or {
		drop_owned(request)
		return err
	}
	drop_owned(request)
	return result
}

fn (host &Host) listen(request Subscription) ! {
	subscription := host.subscribe(host.resource.get(), &request) or {
		drop_owned(request)
		return err
	}
	drop_owned(request)
	host.emit(Command{ action: .detach_task, target: subscription })!
}

fn (host &Host) start_kernel(request LaunchKernel) !Handle {
	task := match request.specification.kind {
		.jupyter, .python_environment {
			host.launch_native(host.resource.get(), &request) or {
				drop_owned(request)
				return err
			}
		}
		.jupyter_server {
			host.launch_remote(host.resource.get(), &request) or {
				drop_owned(request)
				return err
			}
		}
		.ssh_remote {
			host.launch_ssh(host.resource.get(), &request) or {
				drop_owned(request)
				return err
			}
		}
		.wsl_remote {
			host.launch_wsl(host.resource.get(), &request) or {
				drop_owned(request)
				return err
			}
		}
	}
	drop_owned(request)
	return task
}

fn (editor &NotebookEditor) notify() ! {
	host := editor.host()
	host.emit(Command{ action: .notify, target: editor.entity().clone() })!
}

fn (editor &NotebookEditor) focus() ! {
	host := editor.host()
	host.emit(Command{ action: .focus, target: editor.focus_handle() })!
}
