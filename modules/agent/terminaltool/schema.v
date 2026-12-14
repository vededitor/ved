// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from the pinned JsonSchema doc attributes by record_terminal_tool_translation.py.
module terminaltool

pub struct FieldSchema implements Owned, IClone {
pub:
	name         string
	type_name    string
	item_type    string
	nullable     bool
	required     bool
	default_json string
	description  string
}

pub struct Schema implements Owned, IClone {
pub:
	name        string
	description string
	fields      []FieldSchema
}

pub fn input_schema(platform Platform) Schema {
	mut fields := []FieldSchema{}
	{
		mut description := []string{}
		description << 'The one-liner command to execute. Do not include shell substitutions or interpolations such as `\$VAR`, `\${VAR}`, `\$(...)`, backticks, `\$((...))`, `<(...)`, or `>(...)`; resolve those values first or ask the user for the literal value to use.'
		description << ''
		description << 'REMINDER: read-only git commands (`git log`, `git diff`, `git show`, `git blame`) MUST include `--no-pager` (e.g. `git --no-pager log`). Prefer `git --no-optional-locks status` over `git status` to avoid optional metadata writes. Git commands that may open an editor (`git rebase`, `git commit`, `git merge`, `git tag`) MUST be prefixed with `GIT_EDITOR=true ` (e.g. `GIT_EDITOR=true git rebase origin/main`). Otherwise the terminal will hang.'
		fields << FieldSchema{ name: 'command', type_name: 'string', item_type: '', nullable: false, required: true, default_json: '', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Working directory: a project root directory or any subdirectory of one, given by name or absolute path. E.g. `my-project/src`, `/home/user/my-project`, or on Windows `my-project\\src` or `C:\\Users\\me\\my-project`.'
		fields << FieldSchema{ name: 'cd', type_name: 'string', item_type: '', nullable: false, required: true, default_json: '', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Optional maximum runtime (in milliseconds). If exceeded, the running terminal task is killed.'
		fields << FieldSchema{ name: 'timeout_ms', type_name: 'integer', item_type: '', nullable: true, required: false, default_json: '', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Return only the first N lines of terminal output to the model after the command finishes. Do not pipe output to `head`; use this parameter instead so the user can still see live output. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.'
		fields << FieldSchema{ name: 'head_lines', type_name: 'integer', item_type: '', nullable: true, required: false, default_json: 'null', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Return only the last N lines of terminal output to the model after the command finishes. Do not pipe output to `tail`; use this parameter instead so the user can still see live output. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.'
		fields << FieldSchema{ name: 'tail_lines', type_name: 'integer', item_type: '', nullable: true, required: false, default_json: 'null', description: description.join('\n') }
	}
	return Schema{ name: 'TerminalToolInput', description: "Executes a shell one-liner and returns the combined output.\n\nThis tool spawns a process using the user's shell, reads from stdout and stderr (preserving the order of writes), and returns a string with the combined output result.\n\nThe output results will be shown to the user already, only list it again if necessary, avoid being redundant.\n\nAlways set the working directory with the `cd` parameter, never with `cd` inside `command`; otherwise it will error.\n\nDo not generate terminal commands that use shell substitutions or interpolations such as `\$VAR`, `\${VAR}`, `\$(...)`, backticks, `\$((...))`, `<(...)`, or `>(...)`. Resolve those values yourself before calling this tool, or ask the user for the literal value to use.\n\nDo not pipe output to `head`, `tail`, or similar output-filtering commands just to reduce what you receive. Instead, use `head_lines` and/or `tail_lines`; this keeps the terminal output visible to the user in real time while limiting only the final output sent back to you. When both are specified, the first `head_lines` lines are returned, then a blank line, then the last `tail_lines` lines. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.\n\nDo not use this tool for commands that run indefinitely, such as servers (like `npm run start`, `npm run dev`, `python -m http.server`, etc) or file watchers that don't terminate on their own.\n\nFor potentially long-running commands, prefer specifying `timeout_ms` to bound runtime and prevent indefinite hangs.\n\nRemember that each invocation of this tool will spawn a new shell process, so you can't rely on any state from previous invocations.\n\nThe terminal is an interactive pty, so any command that blocks waiting for input will hang the tool until it times out. To avoid this:\n\n- Always insert `--no-pager` immediately after `git` for any read-only git command, including `git log`, `git diff`, `git show`, `git blame`, and `git stash show`. Example: `git --no-pager log -n 5` (NOT `git log -n 5`).\n- Prefer Git flags that avoid optional metadata writes when possible, such as `git --no-optional-locks status` instead of `git status`.\n- Always prepend `GIT_EDITOR=true ` to any git command that may invoke an editor, including `git rebase`, `git commit`, `git merge`, and `git tag`. Example: `GIT_EDITOR=true git rebase origin/main` (NOT `git rebase origin/main`).\n- For other commands that may open a pager or editor, set `PAGER=cat` and/or `EDITOR=true` similarly.", fields: fields.clone() }
}

pub fn sandboxed_input_schema(platform Platform) Schema {
	mut fields := []FieldSchema{}
	{
		mut description := []string{}
		description << 'The one-liner command to execute. Do not include shell substitutions or interpolations such as `\$VAR`, `\${VAR}`, `\$(...)`, backticks, `\$((...))`, `<(...)`, or `>(...)`; resolve those values first or ask the user for the literal value to use.'
		description << ''
		description << 'REMINDER: read-only git commands (`git log`, `git diff`, `git show`, `git blame`) MUST include `--no-pager` (e.g. `git --no-pager log`). Prefer `git --no-optional-locks status` over `git status` to avoid optional metadata writes. Git commands that may open an editor (`git rebase`, `git commit`, `git merge`, `git tag`) MUST be prefixed with `GIT_EDITOR=true ` (e.g. `GIT_EDITOR=true git rebase origin/main`). Otherwise the terminal will hang.'
		fields << FieldSchema{ name: 'command', type_name: 'string', item_type: '', nullable: false, required: true, default_json: '', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Working directory: a project root directory or any subdirectory of one, given by name or absolute path. E.g. `my-project/src`, `/home/user/my-project`, or on Windows `my-project\\src` or `C:\\Users\\me\\my-project`.'
		fields << FieldSchema{ name: 'cd', type_name: 'string', item_type: '', nullable: false, required: true, default_json: '', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Optional maximum runtime (in milliseconds). If exceeded, the running terminal task is killed.'
		fields << FieldSchema{ name: 'timeout_ms', type_name: 'integer', item_type: '', nullable: true, required: false, default_json: '', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Return only the first N lines of terminal output to the model after the command finishes. Do not pipe output to `head`; use this parameter instead so the user can still see live output. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.'
		fields << FieldSchema{ name: 'head_lines', type_name: 'integer', item_type: '', nullable: true, required: false, default_json: 'null', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Return only the last N lines of terminal output to the model after the command finishes. Do not pipe output to `tail`; use this parameter instead so the user can still see live output. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.'
		fields << FieldSchema{ name: 'tail_lines', type_name: 'integer', item_type: '', nullable: true, required: false, default_json: 'null', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Hosts the command needs outbound network access to.'
		description << ''
		description << 'Sandboxed commands cannot reach the network by default. List the hosts'
		description << 'the command needs (e.g. `["github.com", "*.npmjs.org"]`) when running'
		description << 'commands that fetch or upload (installing dependencies, cloning,'
		description << 'pushing, downloading, etc.). Each entry must be a hostname or a'
		description << 'leading-`*.` subdomain wildcard; IP literals and other wildcards are'
		description << 'rejected. Requesting network access triggers a user approval prompt, so'
		description << 'only list hosts you expect the command to need.'
		if platform in [.macos, .linux, .windows] {
			description << '\nHost-specific access is enforced by an HTTP/HTTPS proxy, so use `https://` URLs rather than `git@`/`ssh://`.'
		}
		fields << FieldSchema{ name: 'allow_hosts', type_name: 'array', item_type: 'string', nullable: false, required: false, default_json: '[]', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Set to `true` only if the command needs outbound network access to'
		description << "hosts you can't enumerate up front."
		description << ''
		description << 'This grants unrestricted outbound network access. On platforms that'
		description << 'support host-specific grants, prefer `allow_hosts` with specific'
		description << "hostnames whenever possible, so the user knows what's being approved."
		description << 'Requesting it triggers a user approval prompt.'
		fields << FieldSchema{ name: 'allow_all_hosts', type_name: 'boolean', item_type: '', nullable: true, required: false, default_json: 'null', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Paths the command needs to write to outside the default-writable'
		description << 'locations.'
		description << ''
		if platform in [.macos] {
			description << 'Sandboxed commands can already write to the project worktree directories and a per-thread temporary directory (exposed via `\$TMPDIR`), so only list paths outside those.'
		}
		description << 'Provide absolute or worktree-relative paths; each'
		description << 'directory grants write access to its whole subtree. Prefer this over'
		description << '`allow_fs_write_all` whenever you can enumerate the paths. Requesting'
		description << 'paths triggers a user approval prompt. Git metadata paths cannot be'
		description << 'requested and will never be made writable while sandboxed.'
		if platform in [.linux] {
			description << '\nOn Linux, every path here must be a directory that already exists. Requesting a file, or a path that does not exist yet, is an error. To create new files, request write access to the existing directory that will contain them.'
		}
		if platform in [.windows] {
			description << '\nEvery path here must be an existing directory, given as a Windows drive path (`C:\\...`); a path that does not exist cannot be granted. To write somewhere new, request write access to the nearest existing parent directory.'
		}
		fields << FieldSchema{ name: 'fs_write_paths', type_name: 'array', item_type: 'string', nullable: false, required: false, default_json: '[]', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Set to `true` only when the command needs to write outside the'
		description << 'default-writable locations but the specific paths cannot be'
		description << 'enumerated up front.'
		description << ''
		description << 'This is a broad escape hatch — prefer `fs_write_paths` whenever the'
		description << 'set of paths is known. Protected Git metadata remains read-only.'
		description << 'Requesting it triggers a user approval prompt.'
		fields << FieldSchema{ name: 'allow_fs_write_all', type_name: 'boolean', item_type: '', nullable: true, required: false, default_json: 'null', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'Set to `true` only as a last resort, to run the command fully outside'
		description << 'the sandbox.'
		description << ''
		description << 'First try the narrower options (`allow_hosts`, `fs_write_paths`, or'
		description << '`allow_fs_write_all`); use this only when the command'
		description << "needs behavior the sandbox can't grant on a per-permission basis,"
		description << 'including commands that must write Git metadata.'
		description << 'Requesting it triggers a user approval prompt.'
		fields << FieldSchema{ name: 'unsandboxed', type_name: 'boolean', item_type: '', nullable: true, required: false, default_json: 'null', description: description.join('\n') }
	}
	{
		mut description := []string{}
		description << 'A short justification for why this command needs the sandbox'
		description << 'permission(s) it requests (`allow_hosts`, `allow_all_hosts`,'
		description << '`fs_write_paths`, `allow_fs_write_all`, or `unsandboxed`).'
		description << ''
		description << 'Required whenever you request any of those permissions; omit it for'
		description << 'ordinary commands that request none. Write it in your own voice — it'
		description << "is shown to the user, attributed to you, when they're asked to approve"
		description << 'the request.'
		fields << FieldSchema{ name: 'reason', type_name: 'string', item_type: '', nullable: true, required: false, default_json: 'null', description: description.join('\n') }
	}
	return Schema{ name: 'SandboxedTerminalToolInput', description: "Executes a shell one-liner and returns the combined output.\n\nThis tool spawns a process using the user's shell, reads from stdout and stderr (preserving the order of writes), and returns a string with the combined output result.\n\nThe output results will be shown to the user already, only list it again if necessary, avoid being redundant.\n\nAlways set the working directory with the `cd` parameter, never with `cd` inside `command`; otherwise it will error.\n\nDo not generate terminal commands that use shell substitutions or interpolations such as `\$VAR`, `\${VAR}`, `\$(...)`, backticks, `\$((...))`, `<(...)`, or `>(...)`. Resolve those values first or ask the user for the literal value to use.\n\nDo not pipe output to `head`, `tail`, or similar output-filtering commands just to reduce what you receive. Instead, use `head_lines` and/or `tail_lines`; this keeps the terminal output visible to the user in real time while limiting only the final output sent back to you. When both are specified, the first `head_lines` lines are returned, then a blank line, then the last `tail_lines` lines. Avoid requesting too many lines, or the response may waste tokens or exceed the context window.\n\nDo not use this tool for commands that run indefinitely, such as servers (like `npm run start`, `npm run dev`, `python -m http.server`, etc) or file watchers that don't terminate on their own.\n\nFor potentially long-running commands, prefer specifying `timeout_ms` to bound runtime and prevent indefinite hangs.\n\nRemember that each invocation of this tool will spawn a new shell process, so you can't rely on any state from previous invocations.\n\nThe terminal is an interactive pty, so any command that blocks waiting for input will hang the tool until it times out. To avoid this:\n\n- Always insert `--no-pager` immediately after `git` for any read-only git command, including `git log`, `git diff`, `git show`, `git blame`, and `git stash show`. Example: `git --no-pager log -n 5` (NOT `git log -n 5`).\n- Prefer Git flags that avoid optional metadata writes when possible, such as `git --no-optional-locks status` instead of `git status`.\n- Always prepend `GIT_EDITOR=true ` to any git command that may invoke an editor, including `git rebase`, `git commit`, `git merge`, and `git tag`. Example: `GIT_EDITOR=true git rebase origin/main` (NOT `git rebase origin/main`).\n- For other commands that may open a pager or editor, set `PAGER=cat` and/or `EDITOR=true` similarly.", fields: fields.clone() }
}
