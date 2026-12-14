// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.llm.providers.cloudmodels
import modules.editor.columnarselection
import modules.editor.editorselection

fn main() {
	$if !ownership ? {
		$compile_error('Compile these translations with V -ownership')
	}
	println(cloud_summary())
	println(columnarselection.example_summary())
	println(editorselection.example_summary())
}

fn cloud_summary() string {
	host := cloudmodels.new_host(0, cloudmodels.NativeApi{})
	config := cloudmodels.CloudModel{
		provider: .open_ai
		id: 'example'
		display_name: 'Example'
		max_token_count: 128000
		max_output_tokens: 4096
		supports_server_side_compaction: true
	}
	descriptor := cloudmodels.language_model(&config, &host)
	assert descriptor.supports_explicit_compaction
	lease := cloudmodels.new_model_lease(config)
	second := lease.clone()
	assert lease.strong_count() == 2
	assert second.get().id == descriptor.id
	return 'cloudmodels: model capabilities and shared ownership verified'
}
