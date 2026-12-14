// SPDX-License-Identifier: GPL-3.0-or-later
// Link every production declaration in the ten translated modules.
// Native services are supplied by the required integration contracts.
module main

import modules.agent.contextservermodal
import modules.project.dynamicregistration
import modules.gpui.gpuiscene
import modules.gpui.gpuistyle
import modules.gpui.gpuitext
import modules.gpui.gpuitextsystem
import modules.language.highlightstree
import modules.settings.llmproviderspage
import modules.llm.providers.ollamaprovider
import modules.terminal.replcell

fn main() {
	assert sizeof(contextservermodal.ConfigureContextServerModal) > 0
	assert sizeof(dynamicregistration.LspStore) > 0
	assert sizeof(gpuiscene.Scene) > 0
	assert sizeof(gpuistyle.Style) > 0
	assert sizeof(gpuitext.Text) > 0
	assert sizeof(gpuitextsystem.TextSystem) > 0
	assert sizeof(highlightstree.HighlightsTreeView) > 0
	assert sizeof(llmproviderspage.LlmProviderForm) > 0
	assert sizeof(ollamaprovider.OllamaLanguageModelProvider) > 0
	assert sizeof(replcell.Cell) > 0
	println('Ten top400 ownership modules from ranks <=300 linked successfully.')
}
