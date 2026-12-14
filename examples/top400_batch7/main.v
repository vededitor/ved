// SPDX-License-Identifier: GPL-3.0-or-later
// The batch validator links every declaration with -no-skip-unused.
// Live native services remain supplied by each module's typed contracts.
module main

import modules.settings.agentcontent
import modules.remote.dockertransport
import modules.agent.editfileeval
import modules.editor.editormouse
import modules.gpui.gpuitaffy
import modules.language.languageregistry
import modules.project.projectsearchcore
import modules.settings.skillcreatorpage
import modules.project.taskinventory
import modules.extensions.wasmwit

fn main() {
	assert sizeof(agentcontent.AgentSettingsContent) > 0
	assert sizeof(dockertransport.DockerConnectionOptions) > 0
	assert sizeof(editfileeval.EvalInput) > 0
	assert sizeof(editormouse.EditorElement) > 0
	assert sizeof(gpuitaffy.TaffyLayoutEngine) > 0
	assert sizeof(languageregistry.LanguageRegistry) > 0
	assert sizeof(projectsearchcore.Search) > 0
	assert sizeof(skillcreatorpage.SkillCreatorPage) > 0
	assert sizeof(taskinventory.Inventory) > 0
	assert sizeof(wasmwit.Version) > 0

	threshold := agentcontent.threshold_visit_i64(90000)
	assert *threshold.as_ref() == '90000'
	assert gpuitaffy.round_half_toward_zero(2.5) == 2
	assert gpuitaffy.round_half_toward_zero(-2.5) == -2
	assert wasmwit.is_supported_wasm_api_version(.stable, wasmwit.Version{ minor: 7 })
	assert !wasmwit.is_supported_wasm_api_version(.stable, wasmwit.Version{ minor: 8 })
	assert wasmwit.is_supported_wasm_api_version(.dev, wasmwit.Version{ minor: 8 })
	println('Ten top400 ownership modules within ranks 1–300 linked and smoke checks passed.')
}
