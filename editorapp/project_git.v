// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os

fn git_ignores_project_file(path &string) bool {
	// Start in the file's directory so Git discovers the closest worktree,
	// including repositories nested inside the open project folder.
	mut process := os.new_process('/usr/bin/env'.to_owned())
	defer { process.close() }
	process.set_args(['git', '-c', 'core.fsmonitor=false', '-C', os.dir(*path), 'check-ignore', '-q', '--',
		'./${os.file_name(*path)}'])
	process.set_redirect_stdio()
	process.wait()
	return process.code == 0
}
