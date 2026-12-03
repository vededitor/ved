// SPDX-License-Identifier: GPL-3.0-or-later
module visualtestrunner

import os
import sync.arc

pub enum ContentKind {
	content
	diff
	terminal
}

// ACP schema data belongs to another module. The encoded payload is lossless;
// this source only discriminates Content versus non-content and forwards it.
pub struct ToolContent implements IClone {
pub:
	kind    ContentKind
	encoded string
}

pub struct ToolLocation implements IClone {
pub:
	path string
	line ?u32
}

pub struct ToolCall implements IClone {
pub:
	id        string
	title     string
	kind      string = 'Read'
	status    string = 'Completed'
	content   []ToolContent
	locations []ToolLocation
}

pub struct ToolEvent implements IClone {
pub:
	ok                  bool
	v2_tool_call_update bool
	content             []ToolContent
	locations           []ToolLocation
}

pub struct PromptAction implements Owned {
	host      Host
	tool_call ToolCall
}

pub fn new_prompt_action(host Host, tool_call ToolCall) PromptAction {
	return PromptAction{ host: host, tool_call: tool_call }
}

// The native StubAgentConnection retains this owning FnOnce payload, then
// invokes it for the next prompt. The actual ToolCall data moves with it.
pub fn (action PromptAction) run(agent_thread &Handle) ! {
	run_prompt_action(action, agent_thread)!
}

fn run_prompt_action(action PromptAction, agent_thread &Handle) ! {
	owned := action
	core := owned.host.core.get()
	request := Request{ op: .upsert_local_tool_call, target: agent_thread.id(), tool_call: owned.tool_call.clone() }
	discard_reply(core.api.perform(core.id, &request)!)
}

fn missing_prompt(_ u64, _ u64, _ PromptAction) ! {
	return error('missing StubAgentConnection.set_next_prompt_action adapter')
}

struct StubServerCore {
	connection Handle
}

// The source stores this server behind Rc<dyn AgentServer>. Arc is also safe
// on the serialized UI thread and preserves shared allocation identity.
pub struct StubAgentServer implements Owned, IClone, Drop {
	core arc.Arc[StubServerCore]
}

pub type AnyAgentServer = StubAgentServer

// BEGIN ADAPTED SOURCE COMMENTS new_stub_agent_server
// Source L1967: A stub AgentServer for visual testing that returns a pre-programmed connection.
// END ADAPTED SOURCE COMMENTS
pub fn new_stub_agent_server(connection Handle) StubAgentServer {
	return StubAgentServer{ core: arc.new(StubServerCore{ connection: connection }) }
}

pub fn (server &StubAgentServer) clone() StubAgentServer {
	return StubAgentServer{ core: server.core.clone() }
}

// Derived Clone of the Rust struct creates a distinct server value while
// retaining the same StubAgentConnection; Rc::clone uses clone() above.
pub fn (server &StubAgentServer) clone_value() StubAgentServer {
	return new_stub_agent_server(server.core.get().connection.clone())
}

pub fn (_ &StubAgentServer) logo() string { return 'ZedAssistant'.to_owned() }

pub fn (_ &StubAgentServer) agent_id() string { return 'Visual Test Agent'.to_owned() }

pub fn (server &StubAgentServer) connect() Handle { return server.core.get().connection.clone() }

pub fn (server StubAgentServer) into_any() AnyAgentServer { return AnyAgentServer(server) }

@[markused]
pub fn (mut server StubAgentServer) drop() { server.core.drop() }

fn missing_external_thread(_ u64, _ u64, _ u64, _ StubAgentServer) ! {
	return error('missing AgentPanel.open_external_thread_with_server primitive')
}

pub fn collect_tool_events(receiver &Handle, cx &Context) !ToolCall {
	mut content := []ToolContent{}
	mut locations := []ToolLocation{}
	for {
		reply := cx.perform(Request{ op: .try_receive_tool_event, target: receiver.id() }) or { break }
		if !reply.found { break }
		if !reply.event.ok || !reply.event.v2_tool_call_update { continue }
		for item in reply.event.content {
			if item.kind != .content {
				return error('ReadFileTool produced non-content output in the image fixture')
			}
			content << item.clone()
		}
		locations << reply.event.locations.clone()
	}
	if content.len == 0 { return error('ReadFileTool did not produce any content') }
	return ToolCall{ content: content, locations: locations }
}

// BEGIN ADAPTED SOURCE COMMENTS run_agent_thread_view_test
// Source L2014: Create a temporary directory with the test image
// Source L2015: Canonicalize to resolve symlinks (on macOS, /var -> /private/var)
// Source L2016: Use keep() to prevent auto-cleanup - we'll clean up manually after stopping background tasks
// Source L2025: Create a project with the test image
// Source L2042: Add the test directory as a worktree
// Source L2058: Create the necessary entities for the ReadFileTool
// Source L2061: Create the ReadFileTool
// Source L2064: Create a test event stream to capture tool output
// Source L2067: Run the real ReadFileTool to get the actual image content
// Source L2090: Collect the events from the tool execution
// Source L2118: Create stub connection with the real tool output
// Source L2131: Create a window sized for the agent panel
// Source L2158: Load the AgentPanel
// Source L2183: Inject the stub server and open the stub thread
// Source L2192: Get the thread view and send a message
// Source L2206: Send the message to trigger the image response
// Source L2218: Get the tool call ID for expanding later
// Source L2237: Capture the COLLAPSED state
// Source L2245: Now expand the tool call so the image is visible
// Source L2258: Capture the EXPANDED state
// Source L2266: Remove the worktree from the project to stop background scanning tasks
// Source L2267: This prevents "root path could not be canonicalized" errors when we clean up
// Source L2283: Close the window
// Source L2284: Note: This may cause benign "editor::scroll window not found" errors from scrollbar
// Source L2285: auto-hide timers that were scheduled before the window was closed. These errors
// Source L2286: don't affect test results.
// Source L2292: Run until all cleanup tasks complete
// Source L2295: Give background tasks time to finish, including scrollbar hide timers (1 second)
// Source L2301: Note: We don't delete temp_path here because background worktree tasks may still
// Source L2302: be running. The directory will be cleaned up when the process exits.
// END ADAPTED SOURCE COMMENTS
pub fn run_agent_thread_view_test(state &AppState, cx &Context, update bool) !TestResult {
	path := temporary_project()!
	image_path := os.join_path(path, 'test-image.png')
	if cx.embedded_test_image.len == 0 {
		return error('missing assets::EMBEDDED_TEST_IMAGE (crates/zed/resources/app-icon.png)')
	}
	os.write_file_array(image_path, cx.embedded_test_image)!
	project := new_project(state, cx)!
	worktree := add_worktree(&project, &path, cx)!
	cx.park()!
	root := cx.perform(Request{ op: .worktree_root_name, target: worktree.id() })!
	log := cx.resource(.action_log, Request{ op: .new_action_log, target: project.id(), captures: [project.clone()] })!
	tool := cx.resource(.read_file_tool, Request{
		op:       .new_read_file_tool
		target:   project.id()
		flag:     true
		captures: [
			project.clone(),
			log.clone(),
		]
	})!
	stream_reply := cx.perform(Request{ op: .new_read_file_stream })!
	stream := adopt_handle(&cx.host, .event_stream, stream_reply.id)
	if stream_reply.ids.len == 0 { return error('ReadFileTool event receiver not available') }
	receiver := adopt_handle(&cx.host, .event_receiver, stream_reply.ids[0])
	// Run the real sibling ReadFileTool; start/end line options are both None.
	discard_reply(cx.block(Request{
		op:       .run_read_file_tool
		target:   tool.id()
		other:    stream.id()
		path:     '${root.text}/test-image.png'
		captures: [
			tool.clone(),
			stream.clone(),
		]
	}) or { return error('ReadFileTool failed: ${err}') })
	cx.park()!
	collected := collect_tool_events(&receiver, cx)!
	tool_call := ToolCall{ id: 'read_file', title: 'Read file `${root.text}/test-image.png`', content: collected.content.clone(), locations: collected.locations.clone() }
	connection := cx.resource(.connection, Request{ op: .new_stub_connection })!
	core := cx.host.core.get()
	core.api.install_prompt(core.id, connection.id(), new_prompt_action(cx.host.clone(), tool_call))!
	server := new_stub_agent_server(connection.clone())
	window := open_workspace(&project, state, 500, 900, false, cx) or { return error('Failed to open agent window: ${err}') }
	cx.park()!
	// Panel loading keeps a weak workspace lease, matching the native
	// WeakEntity. The caller's window remains alive while block_test runs.
	panel := load_panel(&window, .load_agent_panel, cx) or { return error('Failed to load AgentPanel: ${err}') }
	cx.log_call(Request{ op: .add_panel, target: window.id(), other: panel.id(), captures: [panel.clone()] })
	cx.log_call(Request{ op: .open_panel, target: window.id(), text: 'AgentPanel' })
	cx.park()!
	core.api.open_external_thread(core.id, panel.id(), window.id(), server.clone())!
	cx.park()!
	view_reply := cx.perform(Request{ op: .active_thread_view, target: panel.id() })!
	if !view_reply.found { return error('No active thread view') }
	view := retain_handle(&cx.host, .thread_view, view_reply.id)!
	thread_reply := cx.perform(Request{ op: .active_thread, target: view.id() })!
	if !thread_reply.found { return error('Thread not available') }
	agent_thread := retain_handle(&cx.host, .thread, thread_reply.id)!
	discard_reply(cx.block(Request{ op: .send_message, target: agent_thread.id(), strings: ['Show me the Zed logo'], captures: [agent_thread.clone()] }) or { return error('Failed to send message: ${err}') })
	cx.park()!
	calls := cx.perform(Request{ op: .thread_tool_call_ids, target: agent_thread.id() })!
	if calls.strings.len == 0 { return error('Expected a ToolCall entry in thread') }
	call_id := calls.strings[0].clone()
	refresh(&window, cx)!
	literal_21 := 'agent_thread_with_image_collapsed'
	collapsed := run_visual_test(&literal_21, &window, cx, update)!
	cx.call(Request{ op: .expand_tool_call, target: view.id(), text: call_id })!
	cx.park()!
	refresh(&window, cx)!
	literal_22 := 'agent_thread_with_image_expanded'
	expanded := run_visual_test(&literal_22, &window, cx, update)!
	// Stop scanning before closing; scheduled scrollbar errors after closing
	// are benign. Keep the temporary path for outstanding background work.
	cleanup_project_window(&window, &project, 15, cx)!
	results := [collapsed, expanded]
	return combine_first(&results)
}
