// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.editor.editorcore
import math
import modules.workspace.workspacepersistence as persistence

// Exercise the production methods that previously passed -check but emitted
// invalid C in ownership mode. The SQL adapter records real binding values;
// it supplies no production filesystem, database or window implementation.
fn main() {
	$if !ownership ? {
		$compile_error('Native build regressions require -ownership')
	}
	check_mouse_menu_dismissal()
	check_pane_flex_serialization()
	println('native build regressions: mouse-menu ownership and pane-flex JSON passed')
}

fn check_mouse_menu_dismissal() {
	mut editor := editorcore.Editor{ id: 7 }
	mut window := editorcore.EditorWindow{ id: 8 }
	mut context := editorcore.EditorContext{}
	assert !editor.dismiss_menus_and_popups(true, mut window, mut context)
	for index in 0 .. 3 {
		editor.deploy_mouse_context_menu(editorcore.StateSize{}, editorcore.StateMouseMenu{
			id: u64(index + 1)
			items: [editorcore.StateMenuItem{ label: 'owned menu ${index}' }]
		}, mut window, mut context)
		assert editor.has_mouse_context_menu()
		assert editor.dismiss_menus_and_popups(true, mut window, mut context)
		assert !editor.has_mouse_context_menu()
		assert !editor.dismiss_menus_and_popups(true, mut window, mut context)
	}
}

fn check_pane_flex_serialization() {
	check_flexes([f32(0.25), f32(math.nan()), f32(math.inf(1)), f32(math.inf(-1)),
		f32(0.75)], '[0.25,null,null,null,0.75]', false)
	check_flexes([]f32{}, '[]', false)
	check_flexes(none, '', true)
}

fn check_flexes(flexes ?[]f32, expected string, expect_null bool) {
	connection := persistence.new_connection(RecordingConnection{
		expected: expected
		expect_null: expect_null
	})
	persistence.save_pane_group(&connection, persistence.WorkspaceId{ value: 11 },
		persistence.SerializedPaneGroup{
			is_group: true
			axis: persistence.SerializedAxis{ value: .horizontal }
			flexes: flexes
		}, none) or { panic(err) }
}

// This stateless lease belongs only to the deterministic SQL fixture. There is
// no operating-system resource behind its identity to retain or close.
struct RecordingLease implements Copy {}

fn (_ RecordingLease) native_id() u64 { return 1 }

fn (_ RecordingLease) clone() persistence.NativeLease { return RecordingLease{} }

struct RecordingConnection {
	expected string
	expect_null bool
}

fn (connection &RecordingConnection) clone() persistence.NativeConnection {
	return RecordingConnection{
		expected: connection.expected.clone()
		expect_null: connection.expect_null
	}
}

fn (_ &RecordingConnection) lease() persistence.NativeLease { return RecordingLease{} }

fn (connection &RecordingConnection) prepare(_ string) !persistence.NativeStatement {
	return RecordingStatement{
		expected: connection.expected.clone()
		expect_null: connection.expect_null
	}
}

fn (_ &RecordingConnection) debug_log(_ string) {}

struct RecordingStatement {
	expected string
	expect_null bool
}

fn (_ &RecordingStatement) execute(_ []persistence.SqlValue) ! {
	return error('unexpected SQL execution in pane-flex regression')
}

fn (statement &RecordingStatement) select(bindings []persistence.SqlValue) ![]persistence.SqlRow {
	assert bindings.len == 5
	if statement.expect_null {
		assert bindings[4] is persistence.SqlNull
	} else {
		encoded := bindings[4]
		if encoded is string {
			assert encoded == statement.expected
		} else {
			panic('pane flexes must be bound as a JSON string')
		}
	}
	return [persistence.SqlRow{ values: [persistence.SqlValue(i64(17))] }]
}
