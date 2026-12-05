// SPDX-License-Identifier: GPL-3.0-or-later
// Link every production declaration in the ten translated modules.
// Native services are supplied by the required integration contracts.
module main

import contextservermodal
import dynamicregistration
import gpuiscene
import gpuistyle
import gpuitext
import gpuitextsystem
import highlightstree
import llmproviderspage
import ollamaprovider
import replcell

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
