// SPDX-License-Identifier: GPL-3.0-or-later
// Link every declaration in the ten translated modules; native services are not invoked.
module main

import keystrokeinput
import documentsymbols
import tasksui
import remoteconnections
import devcontainerdocker
import taskmodal
import lspcommandselector
import anthropicprovider
import editordiagnostics
import textdiffview

fn main() {
	assert sizeof(keystrokeinput.Modifiers) > 0
	assert sizeof(documentsymbols.Anchor) > 0
	assert sizeof(tasksui.Point) > 0
	assert sizeof(remoteconnections.Window) > 0
	assert sizeof(devcontainerdocker.Command) > 0
	assert sizeof(taskmodal.TaskContext) > 0
	assert sizeof(lspcommandselector.Selector) > 0
	assert sizeof(anthropicprovider.Model) > 0
	assert sizeof(editordiagnostics.Point) > 0
	assert sizeof(textdiffview.Point) > 0
	println('Ten more top400 ownership modules linked successfully.')
}
