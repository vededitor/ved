// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

// Shell text is translated from the source literal; it is never executed here.
pub fn post_start_marker_script(started_at string, script_commands map[string]Command) string {
	mut script := 'user_id="\$(id -u)"\nhome_directory="\${HOME:-}"\nif [ -z "\$home_directory" ]; then\n  home_directory="\$( (command -v getent >/dev/null 2>&1 && getent passwd "\$user_id" || grep -E "^[^:]*:[^:]*:\${user_id}:" /etc/passwd || true) | head -n 1 | cut -d: -f6)"\nfi\nif [ -z "\$home_directory" ]; then\n  home_directory=/root\nfi\nmarker_directory="\$home_directory/.devcontainer"\nmarker="\$marker_directory/.postStartCommandMarker"\nstarted_at={started_at}\nmarker_available=false\nif mkdir -p "\$marker_directory"; then\n  previous_started_at="\$(cat "\$marker" 2>/dev/null || true)"\n  if [ "\$previous_started_at" = "\$started_at" ]; then\n    exit 0\n  fi\n  marker_available=true\nfi\n'.replace('{started_at}', shell_single_quote(started_at))
	for _, command in script_commands {
		script += command_to_shell_string(&command)
		script += '\ncommand_status=\$?\n[ "\$command_status" -eq 0 ] || exit "\$command_status"\n'
	}
	return script + 'if [ "\$marker_available" = "true" ]; then\n  printf \'%s\' "\$started_at" > "\$marker" || exit \$?\nfi'
}
