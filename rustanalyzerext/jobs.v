module rustanalyzerext

fn request_for(job &Job, mut host Host) Request {
	if job.upstream.present {
		return Request{project_id: job.upstream.project_id, buffer_id: host.remote_buffer_id(&job.buffer[0]), server_id: job.server_id, anchor: job.anchor.clone()}
	}
	return Request{server_id: job.server_id, position: host.anchor_to_utf16(&job.buffer[0], &job.anchor)}
}

fn run_parent(job &Job, mut host Host) ! {
	request := request_for(job, mut host)
	links := if job.upstream.present {
		proto_links := host.rpc_parent(&job.upstream.client[0], &request) or { return error('lsp ext go to parent module proto request: ${err.msg()}') }
		host.decode_locations(proto_links, &job.lsp_store[0]) or { return error('go to parent module via collab: ${err.msg()}') }
	} else {
		host.local_parent(&job.project, &job.buffer[0], &request) or { return error('go to parent module: ${err.msg()}') }
	}
	host.navigate(job.editor, links, &job.navigation[0], true, false)!
}

fn run_macro(job &Job, mut host Host) ! {
	request := request_for(job, mut host)
	expansion := if job.upstream.present {
		host.rpc_macro(&job.upstream.client[0], &request) or { return error('lsp ext expand macro proto request: ${err.msg()}') }
	} else {
		host.local_macro(&job.project, &job.buffer[0], &request) or { return error('expand macro: ${err.msg()}') }
	}
	if expansion.is_empty() {
		host.log(.info, 'Empty macro expansion for position ${job.anchor.id}')
		return
	}
	buffer := host.create_buffer(&job.project, &job.language[0], false)!
	defer { drop_owned(buffer) }
	host.add_macro_editor(job.workspace[0], buffer.clone(), expansion.name.clone(), expansion.expansion.clone(), true, true)!
}

fn run_docs(job &Job, mut host Host) ! {
	request := request_for(job, mut host)
	urls := if job.upstream.present {
		host.rpc_docs(&job.upstream.client[0], &request) or { return error('lsp ext open docs proto request: ${err.msg()}') }
	} else {
		host.local_docs(&job.project, &job.buffer[0], &request) or { return error('open docs: ${err.msg()}') }
	}
	if urls.is_empty() {
		host.log(.debug, 'Empty docs urls for position ${job.anchor.id}')
		return
	}
	// Check if the local document exists, otherwise fallback to the online document.
	if local := urls.local {
		if host.local_document_exists(&local) {
			host.open_url_in_workspace(job.workspace[0], &local)
			return
		}
	}
	if web := urls.web { host.open_url_in_workspace(job.workspace[0], &web) }
}

pub fn run_job(job Job, mut host Host) ! {
	defer { drop_owned(job) }
	match job.kind {
		.go_to_parent_module { run_parent(&job, mut host)! }
		.expand_macro_recursively { run_macro(&job, mut host)! }
		.open_docs { run_docs(&job, mut host)! }
		.cancel_flycheck, .run_flycheck, .clear_flycheck { host.flycheck(&job.project, job.kind, &job.path)! }
	}
}

// Native detached execution logs failure instead of returning it to the event
// dispatcher. The consuming task still drops all captures on either path.
pub fn run_detached(job Job, mut host Host) {
	run_job(job, mut host) or { host.log(.error, err.msg()) }
}
