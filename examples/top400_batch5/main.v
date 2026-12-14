// SPDX-License-Identifier: GPL-3.0-or-later
// Link every declaration in the ten translated modules; native services are not invoked.
module main

import modules.agent.agentdb
import modules.agent.agentsandbox
import modules.editor.editorgitblame
import modules.editor.editorrunnables
import modules.platform.ios.iostextinput
import modules.llm.languagemodelcore
import modules.llm.providers.openrouterprovider
import modules.language.prettiercore
import modules.terminal.reploutputs
import modules.network.rpcpeer

fn main() {
	assert sizeof(agentdb.DbThread) > 0
	assert sizeof(agentsandbox.SandboxRequest) > 0
	assert sizeof(editorgitblame.GitBlameEntry) > 0
	assert sizeof(editorrunnables.RunnableTasks) > 0
	assert sizeof(iostextinput.Range) > 0
	assert sizeof(languagemodelcore.TokenUsage) > 0
	assert sizeof(openrouterprovider.Request) > 0
	assert sizeof(prettiercore.FormatParams) > 0
	assert sizeof(reploutputs.NotebookOutput) > 0
	assert sizeof(rpcpeer.ConnectionId) > 0
	println('Ten top400 ownership modules from ranks <=300 linked successfully.')
}
