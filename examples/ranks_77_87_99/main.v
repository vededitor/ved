// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.project.agentserverstore
import modules.git.branchpicker
import modules.settings.settingsstore

fn main() {
	$if !ownership ? {
		$compile_error('Build this example with V -ownership')
	}
	branches := [
		branchpicker.Branch{
			ref_name: 'refs/heads/main'.to_owned()
			is_head:  true
			upstream: branchpicker.some_text('refs/remotes/origin/main'.to_owned())
		},
		branchpicker.Branch{
			ref_name: 'refs/remotes/origin/main'.to_owned()
		},
	]
	checkout := branchpicker.process_branches(&branches, true)
	diff_base := branchpicker.process_branches(&branches, false)
	assert checkout.len == 1
	assert checkout[0].name() == 'main'
	assert diff_base.len == 2
	assert branches.len == 2
	println('Branch picker: checkout collapses tracked remotes; diff-base selection keeps them')

	project := settingsstore.SettingsFile{
		kind:        .project
		worktree_id: 7
		path:        'src'.to_owned()
	}
	user := settingsstore.SettingsFile{ kind: .user }
	assert project.compare(&user) < 0
	parent := 'src'.to_owned()
	child := 'src/editor'.to_owned()
	unrelated := 'src-old/editor'.to_owned()
	assert settingsstore.path_starts_with(&child, &parent)
	assert !settingsstore.path_starts_with(&unrelated, &parent)
	parse_result := settingsstore.SettingsParseResult{
		migration_status: settingsstore.MigrationStatus{ kind: .succeeded }
	}
	assert parse_result.requires_user_action()
	assert parse_result.result() or { panic(err) }
	println('Settings store: precedence, component ancestry and migration outcomes passed')

	package := '@zed/agent@1.2.3'.to_owned()
	bounded := agentserverstore.bounded_npm_package_spec(&package)
	assert bounded.package_name == '@zed/agent'
	assert bounded.package_spec == '@zed/agent@0.0.0 - 1.2.3'
	assert package == '@zed/agent@1.2.3'
	println('Agent server store: bounded npm version preserves the borrowed input')
}
