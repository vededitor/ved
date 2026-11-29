// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn mcp_servers_for_project(project_id u64, c &AcpConnection) []json2.Any {
	configurations := c.project_mcp[project_id] or { return []json2.Any{} }
	mut servers := []json2.Any{}
	for configuration in configurations {
		if configuration.kind == .http {
			mut headers := []json2.Any{}
			for name, value in configuration.headers {
				headers << json2.Any({
					'name':  json2.Any(name.clone())
					'value': json2.Any(value.clone())
				})
			}
			servers << json2.Any({
				'type':    json2.Any('http')
				'name':    json2.Any(configuration.name.clone())
				'url':     json2.Any(configuration.url.clone())
				'headers': json2.Any(headers)
			})
		} else {
			mut args := []json2.Any{}
			for arg in configuration.args { args << json2.Any(arg.clone()) }
			mut env := []json2.Any{}
			for name, value in configuration.env {
				env << json2.Any({
					'name':  json2.Any(name.clone())
					'value': json2.Any(value.clone())
				})
			}
			servers << json2.Any({
				'name':    json2.Any(configuration.name.clone())
				'command': json2.Any(configuration.path.clone())
				'args':    json2.Any(args)
				'env':     json2.Any(env)
			})
		}
	}
	return servers
}
