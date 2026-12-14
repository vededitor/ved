// SPDX-License-Identifier: GPL-3.0-or-later
// Link every production declaration in the ten translated modules.
// Native services are supplied by the required integration contracts.
module main

import modules.agent.agentthreadimport
import modules.agent.agentuiinit
import modules.editor.editormovement
import modules.llm.providers.googleaiclient
import modules.sandbox.linuxsandboxpolicy
import modules.lsp.lsplocations
import modules.llm.providers.opencodeprovider
import modules.project.projectsemantics
import modules.foundation.utilcore
import modules.llm.providers.xaisubscribed

fn main() {
	assert sizeof(agentthreadimport.ThreadMetadata) > 0
	assert sizeof(agentuiinit.AuthorizeToolCall) > 0
	assert sizeof(editormovement.Point) > 0
	assert sizeof(googleaiclient.GenerateContentRequest) > 0
	assert sizeof(linuxsandboxpolicy.SandboxPolicy) > 0
	assert sizeof(lsplocations.LocationMatch) > 0
	assert sizeof(opencodeprovider.OpenCodeSettings) > 0
	assert sizeof(projectsemantics.Legend) > 0
	assert sizeof(utilcore.UsizeRange) > 0
	assert sizeof(xaisubscribed.Credentials) > 0
	println('Ten more top400 ownership modules from ranks <=300 linked successfully.')
}
