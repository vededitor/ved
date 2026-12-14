// SPDX-License-Identifier: GPL-3.0-or-later
module visualtestrunner

pub enum RootKind {
	workspace
	multi_workspace
	custom_view
}

// A concrete owning translation of open_window's Rust FnOnce closure. The
// native bridge creates the real Window, invokes build exactly once, and
// installs the returned Entity as its root. It may not retain borrowed fields.
pub struct WindowBuilder implements Owned {
	host                   Host
	resources              []Handle
	projects               []Handle
	kind                   RootKind
	prepare_all_workspaces bool
	view                   RenderView
}

pub struct OpenWindow implements Owned {
	builder WindowBuilder
pub:
	width  f32
	height f32
	focus  bool
	show   bool
}

// Consume the complete envelope and borrow its private payload only while
// constructing the root. The envelope then drops its captures exactly once;
// no partial-field move can leave a second cleanup path in the native bridge.
pub fn (window OpenWindow) build_root(window_id u64) !Handle {
	return build_open_window_root(window, window_id)
}

fn build_open_window_root(window OpenWindow, window_id u64) !Handle {
	owned := window
	return build_window_root(&owned.builder, window_id)
}

pub fn new_open_window(width f32, height f32, builder WindowBuilder) OpenWindow {
	return OpenWindow{ width: width, height: height, builder: builder }
}

pub fn new_window_builder(host Host, projects []Handle, resources []Handle, kind RootKind, upfront bool, view RenderView) WindowBuilder {
	return WindowBuilder{ host: host, projects: projects, resources: resources, kind: kind, prepare_all_workspaces: upfront, view: view }
}

pub fn (builder WindowBuilder) build(window_id u64) !Handle {
	return build_window(builder, window_id)
}

fn build_window(builder WindowBuilder, window_id u64) !Handle {
	owned := builder
	return build_window_root(&owned, window_id)
}

fn build_window_root(owned &WindowBuilder, window_id u64) !Handle {
	cx := new_context(owned.host.clone(), ''.to_owned(), ''.to_owned(), []u8{})
	if owned.kind == .custom_view {
		return cx.resource(.view, Request{ op: .new_view, target: window_id, view: owned.view.clone() })
	}
	if owned.projects.len == 0 { return error('need at least one project') }
	mut workspaces := []Handle{}
	limit := if owned.prepare_all_workspaces { owned.projects.len } else { 1 }
	for i in 0 .. limit {
		mut captures := clone_handles(&owned.resources)
		captures << owned.projects[i].clone()
		workspaces << cx.resource(.workspace, Request{ op: .new_workspace, target: owned.projects[i].id(), other: window_id, captures: captures })!
	}
	if owned.kind == .workspace { return workspaces[0].clone() }
	root := cx.resource(.multi_workspace, Request{ op: .new_multi_workspace, target: workspaces[0].id(), other: window_id, captures: [workspaces[0].clone()] })!
	for i in 1 .. owned.projects.len {
		if !owned.prepare_all_workspaces {
			mut captures := clone_handles(&owned.resources)
			captures << owned.projects[i].clone()
			workspaces << cx.resource(.workspace, Request{ op: .new_workspace, target: owned.projects[i].id(), other: window_id, captures: captures })!
		}
		cx.call(Request{ op: .activate_workspace, target: root.id(), other: workspaces[i].id(), captures: [workspaces[i].clone()] })!
	}
	return root
}

fn (cx &Context) open_native_window(width f32, height f32, projects []Handle, state_resources []Handle, kind RootKind, upfront bool, view RenderView) !Handle {
	core := cx.host.core.get()
	request := new_open_window(width, height, new_window_builder(cx.host.clone(), projects, state_resources, kind, upfront, view))
	id := core.api.open_window(core.id, request)!
	return adopt_handle(&cx.host, .window, id)
}

fn missing_open_window(_ u64, _ OpenWindow) !u64 {
	return error('missing GPUI open_window primitive')
}
