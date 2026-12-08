// SPDX-License-Identifier: Apache-2.0
module askpasscore

import os
import encoding.utf8

fn shell_quote(text &string) !string {
    if text.contains('\x00') || !utf8.validate_str(text) { return error('path is not a valid UTF-8 shell argument') }
    return "'" + text.replace("'", "'\"'\"'") + "'"
}

pub fn generate_askpass_script(program &string, socket &string) !string {
    quoted_program := shell_quote(program)!
    quoted_socket := shell_quote(socket)!
    return "#!/bin/sh\nprintf '%s\\0' \"\$@\" | " + quoted_program + ' --askpass=' + quoted_socket + ' 2> /dev/null \n'
}

pub fn generate_gpg_wrapper_script(program &string, socket &string, gpg_program ?string) !ScriptResult {
    gpg := gpg_program or { return ScriptResult{} }
    command := shell_quote(&gpg)!
    askpass := shell_quote(program)!
    address := shell_quote(socket)!
    prompt := 'Enter passphrase for your Git signing key:'
    quoted_prompt := shell_quote(&prompt)!
    template := "#!/bin/sh\nfor arg in \"\$@\"; do\n    case \"\$arg\" in\n        # Long-form signing options.\n        --sign|--detach-sign|--clearsign|--clear-sign) is_signing=1 ;;\n        # Skip other long options so flags like `--status-fd` don't match below.\n        --*) ;;\n        # Short-flag clusters containing `s`, e.g. git's `-bsau`.\n        -*s*) is_signing=1 ;;\n    esac\ndone\n\n# Not a signing request: run gpg as-is, leaving its prompting untouched.\nif [ -z \"\${is_signing}\" ]; then\n    exec {gpg_program} \"\$@\"\nfi\n\n# Signing. Buffer stdin (the payload) and each attempt's output\n# so we can retry cleanly on failure without git seeing partial output.\ntmpdir=\$(mktemp -d) || exit 1\ntrap 'rm -rf \"\$tmpdir\"' EXIT\npayload=\"\$tmpdir/payload\"\nsignature=\"\$tmpdir/signature\"\nstatus=\"\$tmpdir/status\"\ncat > \"\$payload\" || exit 1\n\n# Stage 1: fully silent. Only succeeds if gpg-agent already has the passphrase\n# cached or the key is unprotected; `--pinentry-mode error` forbids launching\n# any pinentry, so this can never prompt anywhere.\nif {gpg_program} --pinentry-mode error \"\$@\" < \"\$payload\" > \"\$signature\" 2> \"\$status\"; then\n    cat \"\$status\" >&2\n    cat \"\$signature\"\n    exit 0\nfi\n\n# Stage 2: let gpg launch the configured pinentry, matching terminal git. GUI\n# pinentries work without a TTY and may fetch the passphrase from an OS\n# keychain silently (or show their native dialog); TTY pinentries fail fast\n# with \"Inappropriate ioctl for device\" since gpg has no TTY here.\nif {gpg_program} \"\$@\" < \"\$payload\" > \"\$signature\" 2> \"\$status\"; then\n    cat \"\$status\" >&2\n    cat \"\$signature\"\n    exit 0\nfi\n\n# Stage 3: gpg cannot obtain the passphrase on its own. Ask Zed for it, then\n# hand it to gpg on fd 3 using loopback mode so no pinentry/terminal is\n# required.\npassphrase=\$(printf '%s\\0' {prompt} | {askpass_program} --askpass={askpass_socket} 2>/dev/null)\nprintf '%s\\n' \"\$passphrase\" |\n{gpg_program} --pinentry-mode loopback --passphrase-fd 3 \"\$@\" 3<&0 < \"\$payload\"\n"
    return ScriptResult{script: template.replace('{gpg_program}', command).replace('{askpass_program}', askpass).replace('{askpass_socket}', address).replace('{prompt}', quoted_prompt)}
}

pub fn find_gpg_program() ?string {
    for candidate in ['gpg', 'gpg2'] {
        if path := os.find_abs_path_of_executable(candidate) { return path }
    }
    return none
}
