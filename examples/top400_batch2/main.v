// SPDX-License-Identifier: GPL-3.0-or-later
// Link smoke test for all ten ownership translations. Native adapters are not invoked.
module main

import modules.editor.emmetext
import modules.agent.writefiletool
import modules.vim.vimpaste
import modules.editor.outlinepicker
import modules.gpui.gpuianimation
import modules.gpui.gpuikeymap
import modules.editor.cursoranimation
import modules.agent.listdirectorytool
import modules.editor.jsxautoclose
import modules.agent.rulesskillsmigration

fn main() {
	assert sizeof(emmetext.Editor) > 0
	assert sizeof(writefiletool.WriteFileTool) > 0
	assert sizeof(vimpaste.Vim) > 0
	assert sizeof(outlinepicker.OutlineView) > 0
	assert sizeof(gpuianimation.Animation) > 0
	assert sizeof(gpuikeymap.Keymap) > 0
	assert sizeof(cursoranimation.CursorAnimationStates) > 0
	assert sizeof(listdirectorytool.ListDirectoryTool) > 0
	assert sizeof(jsxautoclose.AutoCloseTask) > 0
	assert sizeof(rulesskillsmigration.MigrationResult) > 0
	println('Ten top400 ownership modules linked successfully.')
}
