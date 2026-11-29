// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

// The integration example exercises real capability, URI and edit-range logic.
pub fn example_summary() string {
    capabilities := Capabilities{providers: {CommandKind.code_actions: Provider{kind: .options, action_kinds: ['refactor.extract']}}}
    command := Command{kind: .code_actions, kinds: ['refactor']}
    snapshot := Snapshot{id: 40, text: 'a😀b\nzed'.to_owned()}
    range := anchor_range_from_lsp(PointRange{start: Point{column: 1}, end: Point{column: 3}}, &snapshot)
    path := '/workspace/example zed.v'
    uri := file_path_to_lsp_url(&path) or { panic(err) }
    return 'lspcommand: ${command.display_name()}, supported=${command.check_capabilities(&capabilities)}, UTF-16 range bytes=${range.start.offset}..${range.end.offset}, ${uri}'
}
