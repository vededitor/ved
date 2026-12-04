// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module macosseatbelt

import os

// Compare rules without documentary text so prose mentioning a denied service
// cannot accidentally make a positive permission assertion pass.
fn rules_only(profile &string) string {
    mut lines := []string{}
    for line in profile.split_into_lines() {
        if !line.trim_space().starts_with(';') { lines << line.clone() }
    }
    return lines.join('\n')
}

fn test_default_policy_and_explicit_network_grants() {
    request := ConfigRequest{writable_directories: ['/project']}
    profile := generate_seatbelt_config(&request) or { panic(err) }
    rules := rules_only(&profile)
    assert rules.starts_with('(version 1)')
    assert rules.contains('(deny default)')
    assert rules.contains('(allow file-read*)')
    assert rules.contains('(subpath "/project")')
    assert rules.contains('(literal "/dev/null")')
    assert !rules.contains('(allow network')
    assert !rules.contains('(allow mach-lookup)')
    assert !rules.contains('com.apple.trustd')
    assert !rules.contains('com.apple.coreservices.launchservicesd')

    proxy := ConfigRequest{
        allowed_tcp_ports: [u16(22), 9418]
        allowed_unix_socket_paths: ['/private/tmp/agent.sock']
        permissions: SandboxPermissions{network: NetworkAccess{mode: .localhost_port, port: 18080}}
    }
    proxy_profile := generate_seatbelt_config(&proxy) or { panic(err) }
    proxy_rules := rules_only(&proxy_profile)
    assert proxy_rules.contains('(remote tcp "localhost:18080")')
    assert proxy_rules.contains('(remote tcp "*:22")')
    assert proxy_rules.contains('(remote tcp "*:9418")')
    assert proxy_rules.contains('/private/var/run/mDNSResponder')
    assert proxy_rules.contains('/private/tmp/agent.sock')
    assert !proxy_rules.contains('(allow network*)')
    assert !proxy_rules.contains('com.apple.trustd')

    all := ConfigRequest{
        allowed_tcp_ports: [u16(22)]
        permissions: SandboxPermissions{network: NetworkAccess{mode: .all}}
    }
    all_profile := generate_seatbelt_config(&all) or { panic(err) }
    all_rules := rules_only(&all_profile)
    assert all_rules.contains('(allow network*)')
    assert all_rules.contains('com.apple.trustd')
    assert !all_rules.contains('(remote tcp "*:22")')

    opted_in := ConfigRequest{
        permissions: SandboxPermissions{
            network: NetworkAccess{mode: .localhost_port, port: 1234}
            allow_system_network_services: true
        }
    }
    opt_profile := generate_seatbelt_config(&opted_in) or { panic(err) }
    opt_rules := rules_only(&opt_profile)
    assert opt_rules.contains('com.apple.trustd')
    none := ConfigRequest{permissions: SandboxPermissions{allow_system_network_services: true}}
    none_profile := generate_seatbelt_config(&none) or { panic(err) }
    none_rules := rules_only(&none_profile)
    assert !none_rules.contains('com.apple.trustd')
}

fn test_restrictions_remain_after_allow_rules_and_pin_ancestors() {
    name := new_protected_file_name('.envrc'.to_owned()) or { panic(err) }
    request := ConfigRequest{
        writable_directories: ['/project', '/project-a']
        protected_paths: ['/project/.git/config', '/project/.git/HEAD']
        protected_file_names: [name]
        paths_disallowing_reads: ['/project/private']
        paths_allowing_reads: ['/project/private/public', '/outside']
    }
    profile := generate_seatbelt_config(&request) or { panic(err) }
    read_deny := profile.index('(deny file-read*') or { panic('missing read deny') }
    read_allow := profile.index('; Allow reads of a path allowing reads') or { panic('missing read allow') }
    write_allow := profile.index('; Allow writing to a permitted directory') or { panic('missing write allow') }
    write_deny := profile.index('; Block writes to a path disallowing reads') or { panic('missing write deny') }
    overlap := profile.index('; Allow writes to a path allowing reads') or { panic('missing overlap') }
    protected := profile.index('; Block protected path writes') or { panic('missing protected deny') }
    names := profile.index('; Block writes to every file with a protected name') or { panic('missing name deny') }
    assert read_deny < read_allow
    assert write_allow < write_deny
    assert write_deny < overlap && overlap < protected && protected < names
    assert profile.contains('(deny file-write-unlink\n    (literal "/")\n    (literal "/project")\n    (literal "/project/.git"))')
    assert profile.contains('(deny file-write-create\n    (literal "/")\n    (literal "/project")\n    (literal "/project/.git"))')
    assert profile.count('; Allow writes to a path allowing reads') == 1
    assert profile.contains('(subpath "/project/private/public")')

    unrestricted := ConfigRequest{
        protected_paths: ['/project/secret']
        paths_disallowing_reads: ['/project/private']
        paths_allowing_reads: ['/outside']
        permissions: SandboxPermissions{allow_fs_write: true}
    }
    unrestricted_profile := generate_seatbelt_config(&unrestricted) or { panic(err) }
    assert unrestricted_profile.contains('(allow file-write*)')
    assert unrestricted_profile.contains('; Block protected path writes')
    assert unrestricted_profile.contains('; Block writes to a path disallowing reads')
    assert unrestricted_profile.contains('; Allow writes to a path allowing reads')
}

fn test_path_component_semantics_and_escaping() {
    a := '/projectile/child'
    b := '/project'
    assert !path_starts_with(&a, &b)
    c := '/project//./child/'
    assert path_starts_with(&c, &b)
    dotted := './relative'
    plain := 'relative'
    assert !path_starts_with(&dotted, &plain)
    parent := parent_path(&c) or { panic('missing parent') }
    assert parent == '/project'
    root := '/'
    assert parent_path(&root) == none
    relative := 'foo'
    empty := parent_path(&relative) or { panic('missing empty parent') }
    assert empty == ''
    assert parent_path(&empty) == none

    path := '/tmp/a"b\\c'
    escaped := escape_sandbox_path(&path) or { panic(err) }
    assert escaped == '/tmp/a\\"b\\\\c'
    name := new_protected_file_name('E.n[v]+(x)?$^|{}\\é'.to_owned()) or { panic(err) }
    expression := protected_file_name_regex(&name)
    assert expression == '/[eE]\\.[nN]\\[[vV]\\]\\+\\([xX]\\)\\?\\$\\^\\|\\{\\}\\\\é$'
    invalid := [u8(255)].bytestr()
    if _ := escape_sandbox_path(&invalid) {
        assert false, 'invalid UTF-8 was accepted'
    }
    incomplete := [u8(226), 130].bytestr()
    broken := [u8(240), 144, 40, 188].bytestr()
    assert display_path(&invalid) == '�'
    assert display_path(&incomplete) == '�'
    assert display_path(&broken) == '�(�'
    for invalid_name in ['', '.', '..', 'a/b', 'a\x00b'] {
        if _ := new_protected_file_name(invalid_name.clone()) {
            assert false, 'invalid protected filename was accepted'
        }
    }
}

fn create_and_drop_config() !string {
    request := ConfigRequest{writable_directories: ['/project']}
    file := new_config_file(&request)!
    path := file.path()
    assert os.exists(*path)
    content := os.read_file(*path)!
    expected := generate_seatbelt_config(&request)!
    assert content == expected
    return path.clone()
}

fn create_and_drop_invocation() !string {
    request := ConfigRequest{}
    program := '/bin/sh'
    args := ['-c', r'printf "%s" "$HOME"']
    invocation := wrap_invocation(&program, &args, &request)!
    assert invocation.program == '/usr/bin/sandbox-exec'
    assert invocation.args.len == 5
    assert invocation.args[0] == '-f'
    assert invocation.args[1] == *invocation.config_file.path()
    assert invocation.args[2] == '/bin/sh'
    assert invocation.args[3] == '-c'
    assert invocation.args[4] == r'printf "%s" "$HOME"'
    assert args.len == 2
    assert os.exists(*invocation.config_file.path())
    return invocation.config_file.path().clone()
}

fn test_temporary_file_is_live_until_its_single_owner_drops() {
    path := create_and_drop_config() or { panic(err) }
    assert !os.exists(path)
    wrapped_path := create_and_drop_invocation() or { panic(err) }
    assert !os.exists(wrapped_path)
}
