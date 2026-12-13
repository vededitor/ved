// SPDX-License-Identifier: GPL-3.0-or-later
module vlang

pub struct TaskTemplate {
pub:
	label   string
	command string
	args    []string
	cwd     ?string
	tags    []string
}

// task_templates mirrors the `V: Build` / `V: Run` / `V: Test` family of
// vlang/vscode-vlang and the task presets documented by zed-vlang. `$ZED_*`
// placeholders are expanded by the editor, so they stay raw strings here.
pub fn task_templates() []TaskTemplate {
	return [
		TaskTemplate{
			label:   'V: run current file'
			command: 'v'
			args:    ['run', r'$ZED_FILE']
			cwd:     r'$ZED_WORKTREE_ROOT'
			tags:    ['v-main']
		},
		TaskTemplate{
			label:   'V: build workspace'
			command: 'v'
			args:    ['build', '.']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
		TaskTemplate{
			label:   'V: test workspace'
			command: 'v'
			args:    ['test', '.']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
		TaskTemplate{
			label:   'V: test current file'
			command: 'v'
			args:    ['test', r'$ZED_FILE']
			cwd:     r'$ZED_WORKTREE_ROOT'
			tags:    ['v-test']
		},
		TaskTemplate{
			label:   'V: format current file'
			command: 'v'
			args:    ['fmt', '-w', r'$ZED_FILE']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
		TaskTemplate{
			label:   'V: check workspace'
			command: 'v'
			args:    ['-check', '.']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
		TaskTemplate{
			label:   'V: vet workspace'
			command: 'v'
			args:    ['vet', '-W', '.']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
		TaskTemplate{
			label:   'V: optimized build'
			command: 'v'
			args:    ['-prod', '.']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
		TaskTemplate{
			label:   'V: emit C from current file'
			command: 'v'
			args:    ['-o', 'out.c', r'$ZED_FILE']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
		TaskTemplate{
			label:   'V: clone c2v (one-time)'
			command: 'v'
			args:    ['install', '--git', 'https://github.com/vlang/c2v']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
		TaskTemplate{
			label:   'V: build c2v (needs clang)'
			command: 'v'
			args:    ['-g', '~/.vmodules/c2v/']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
		TaskTemplate{
			label:   'V: translate C to V (needs c2v)'
			command: 'c2v'
			args:    [r'$ZED_FILE']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
		TaskTemplate{
			label:   'V: show V version'
			command: 'v'
			args:    ['--version']
			cwd:     r'$ZED_WORKTREE_ROOT'
		},
	]
}
