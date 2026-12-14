module main

import modules.agent.agentserveracp
import modules.project.dapcommand
import modules.storage.fakegitrepo
import modules.language.languagecore
import modules.lsp.lspcore
import modules.platform.common.randomizedelementtreebench
import modules.platform.linux.wayland.waylandwindow
import modules.platform.windows.windowswindow
import modules.workspace.workspaceitem
import modules.project.worktreestore

// Link every production declaration from all ten modules. Native adapters are
// exercised by each module's behavior tests; these checks use pure algorithms.
fn main() {
	agent := 'agent'
	method := 'oauth'
	assert agentserveracp.terminal_auth_task_id(&agent, &method) == 'external-agent-agent-oauth-login'
	encoded := 'aGk='
	decoded := dapcommand.decode_standard_base64(&encoded) or { panic(err) }
	assert decoded == [u8(`h`), `i`]
	bytes := 'first\nsecond\n'.bytes()
	assert fakegitrepo.count_lines(&bytes) == 2
	point := languagecore.PointUtf16{ row: 3, column: 8 }
	position := languagecore.point_to_lsp(point)
	assert position.line == 3 && position.character == 8
	assert languagecore.point_from_lsp(position).point == point
	assert lspcore.language_server_id_from_proto(42).to_proto() == 42
	mut name := lspcore.language_server_name_from_proto('example-lsp'.clone())
	mut retained_name := name.clone()
	name.drop()
	assert *retained_name.as_ref() == 'example-lsp'
	retained_name.drop()
	panel := randomizedelementtreebench.TextPanel{ index: 2, value: 7 }
	mut rendered := panel.render()
	assert rendered.children.len == 64 && rendered.integer_id == ?u64(2)
	rendered.drop()
	tiling := waylandwindow.tiled()
	assert tiling.top && tiling.bottom && tiling.left && tiling.right
	offset := windowswindow.WindowBorderOffset{ width: 12, height: 30 }
	bounds := windowswindow.DeviceBounds{ origin: windowswindow.DevicePoint{ x: 20, y: 40 }, size: windowswindow.DeviceSize{ width: 200, height: 100 } }
	rect := windowswindow.calculate_window_rect(bounds, &offset)
	client := windowswindow.calculate_client_rect(rect, &offset, 2)
	assert client.origin.x == 10 && client.origin.y == 20
	assert client.size.width == 100 && client.size.height == 50
	assert workspaceitem.default_save_options().format
	mut counter := worktreestore.default_counter()
	mut retained_counter := counter.clone()
	assert counter.next() == 1
	counter.drop()
	assert retained_counter.next() == 2
	retained_counter.drop()
	folders := ['/z'.clone(), '/a'.clone()]
	list := worktreestore.path_list(&folders)
	paths := worktreestore.from_folder_paths(&list)
	assert *paths.folder_path_list().paths() == ['/a', '/z']
	assert paths.ordered_pairs()[0].folder == '/z'
	println('All ten batch12 production modules linked; pure behavior checks passed.')
}
