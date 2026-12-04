// SPDX-License-Identifier: GPL-3.0-or-later
module tasktemplate

// generate_json_schema generates the task-template JSON schema using draft
// 2019-09, default denial of unknown object fields, and root-level trailing
// comma support. The schema is the local adapter for schemars' generated Value.
pub fn generate_json_schema() string {
	return $embed_file('tasks.schema.json').to_string()
}
