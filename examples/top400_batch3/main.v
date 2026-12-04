// SPDX-License-Identifier: GPL-3.0-or-later
// Link every declaration in the ten ownership translations. Native adapters are not invoked.
module main

import multiregion
import vimsurround
import greptool
import hashedregions
import acpthreadiff
import gotoline
import vimrepeat
import eslintadapter
import filecontent
import agenttoolpermissions

fn main() {
	assert sizeof(multiregion.ByteRange) > 0
	assert sizeof(vimsurround.SurroundPair) > 0
	assert sizeof(greptool.GrepTool) > 0
	assert sizeof(hashedregions.SnippetMarkers) > 0
	assert sizeof(acpthreadiff.Point) > 0
	assert sizeof(gotoline.Point) > 0
	assert sizeof(vimrepeat.Vim) > 0
	assert sizeof(eslintadapter.Version) > 0
	assert sizeof(filecontent.Encoding) > 0
	assert sizeof(agenttoolpermissions.SensitivityPoll) > 0
	println('Ten more top400 ownership modules linked successfully.')
}
