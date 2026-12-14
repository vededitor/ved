// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.project.agentserverstore

fn main() {
	$if !ownership ? {
		$compile_error('Use V -ownership')
	}
	name := agentserverstore.new_agent_id('registry-agent'.to_owned())
	package := '@scope/agent@1.2.3'
	bounded := agentserverstore.bounded_npm_package_spec(&package)
	version := 'release/1.2.3'
	println('Agent server store: ${name.str()}; npm=${bounded.package_spec}; cache label=${agentserverstore.sanitize_path_component(&version)}')
}
