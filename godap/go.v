// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/dap_adapters/src/go.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module godap

import json2
import os

pub const adapter_name = 'Delve'
pub struct Platform { pub: os_name string architecture string }
pub fn (platform &Platform) exe_suffix() string { return if platform.os_name == 'windows' { '.exe' } else { '' } }
pub struct AdapterVersion implements IClone { pub: tag_name string url string }
pub struct ReleaseAsset { pub: name string browser_download_url string }
pub struct Release { pub: tag_name string assets []ReleaseAsset }
pub struct DirectoryEntry { pub: path string readable bool = true }
pub enum DownloadedFileType { zip gzip_tar }
pub struct InstallOutput { pub: success bool stdout string stderr string }
pub struct TcpArgumentsTemplate implements IClone { pub: host ?string port ?u16 timeout ?u64 }
pub struct TcpArguments { pub: host string port u16 timeout ?u64 stdio_proxy ?string }
pub enum RequestKind { launch attach }
pub struct LaunchRequest { pub: program string cwd ?string args []string env map[string]string }
pub struct AttachRequest { pub: process_id ?u64 }
pub type DebugRequest = AttachRequest | LaunchRequest
pub struct ZedDebugConfig { pub: request DebugRequest adapter string label string stop_on_entry ?bool }
pub struct DebugScenario { pub: adapter string label string config json2.Any build ?string tcp_connection ?TcpArgumentsTemplate }
pub struct DebugTaskDefinition { pub: config json2.Any tcp_connection ?TcpArgumentsTemplate }
pub struct StartDebuggingRequestArguments { pub: configuration json2.Any request RequestKind }
pub struct DebugAdapterBinary {
pub:
    command ?string
    arguments []string
    cwd ?string
    envs map[string]string
    connection ?TcpArguments
    request_args StartDebuggingRequestArguments
}

// Each injected operation completes at the corresponding Rust await point. The
// host owns network/filesystem/process scheduling and dotenv parsing; these V
// methods preserve operation order and retain their borrowed delegate throughout.
pub interface DapDelegate {
    latest_release(repository &string, prerelease bool, assets bool) !Release
    download(name &string, version &AdapterVersion, file_type DownloadedFileType) !
    debug_adapters_dir() string
    read_dir(path &string) ![]DirectoryEntry
    metadata_exists(path &string) bool
    which(name &string) ?string
    install_go(go_path &string, arguments &[]string, environment &map[string]string) !InstallOutput
    is_file(path &string) bool
    worktree_root() string
    configure_tcp(options TcpArgumentsTemplate) !TcpArguments
    read_env_file(path &string) !map[string]string
    warn(message &string)
}

pub struct UnavailableDelegate {}
pub fn (host &UnavailableDelegate) latest_release(repository &string, prerelease bool, assets bool) !Release { return error('GitHub release adapter unavailable') }
pub fn (host &UnavailableDelegate) download(name &string, version &AdapterVersion, file_type DownloadedFileType) ! { return error('download adapter unavailable') }
pub fn (host &UnavailableDelegate) debug_adapters_dir() string { return '' }
pub fn (host &UnavailableDelegate) read_dir(path &string) ![]DirectoryEntry { return error('filesystem adapter unavailable') }
pub fn (host &UnavailableDelegate) metadata_exists(path &string) bool { return false }
pub fn (host &UnavailableDelegate) which(name &string) ?string { return none }
pub fn (host &UnavailableDelegate) install_go(go_path &string, arguments &[]string, environment &map[string]string) !InstallOutput { return error('process adapter unavailable') }
pub fn (host &UnavailableDelegate) is_file(path &string) bool { return false }
pub fn (host &UnavailableDelegate) worktree_root() string { return '' }
pub fn (host &UnavailableDelegate) configure_tcp(options TcpArgumentsTemplate) !TcpArguments { return error('TCP adapter unavailable') }
pub fn (host &UnavailableDelegate) read_env_file(path &string) !map[string]string { return error('dotenv/filesystem adapter unavailable') }
pub fn (host &UnavailableDelegate) warn(message &string) {}

pub struct GoDebugAdapter { mut: shim_path ?string }
pub fn (adapter &GoDebugAdapter) name() string { return adapter_name }
pub fn (adapter &GoDebugAdapter) adapter_language_name() ?string { return 'Go' }

pub fn fetch_latest_adapter_version(delegate &DapDelegate, platform &Platform) !AdapterVersion {
    repository := 'zed-industries/delve-shim-dap'
    release := delegate.latest_release(&repository, true, false)!
    os_component := match platform.os_name {
        'macos' { 'apple-darwin' }
        'linux' { 'unknown-linux-gnu' }
        'windows' { 'pc-windows-msvc' }
        else { return error('Running on unsupported os: ${platform.os_name}') }
    }
    suffix := if platform.os_name == 'windows' { '.zip' } else { '.tar.gz' }
    asset_name := 'delve-shim-dap-${platform.architecture}-${os_component}${suffix}'
    for asset in release.assets {
        if asset.name == asset_name { return AdapterVersion{tag_name: release.tag_name.clone(), url: asset.browser_download_url.clone()} }
    }
    return error('no asset found matching `"${asset_name}"`')
}

pub fn (mut adapter GoDebugAdapter) install_shim(delegate &DapDelegate, platform &Platform) !string {
    if path := adapter.shim_path { return path.clone() }
    adapter_dir := os.join_path(delegate.debug_adapters_dir(), 'delve-shim-dap')
    if asset := fetch_latest_adapter_version(delegate, platform) {
        name := 'delve-shim-dap'
        kind := if platform.os_name == 'windows' { DownloadedFileType.zip } else { DownloadedFileType.gzip_tar }
        delegate.download(&name, &asset, kind)!
        path := os.join_path(adapter_dir, 'delve-shim-dap_${asset.tag_name}', 'delve-shim-dap${platform.exe_suffix()}')
        adapter.shim_path = path.clone()
        return path
    } else {
        failure := err.msg()
        binary_name := 'delve-shim-dap${platform.exe_suffix()}'
        if entries := delegate.read_dir(&adapter_dir) {
            for entry in entries {
                if !entry.readable { continue }
                candidate := os.join_path(entry.path, binary_name)
                if delegate.metadata_exists(&candidate) {
                    warning := 'Failed to fetch latest delve-shim-dap, using cached version: ${failure}'
                    delegate.warn(&warning)
                    adapter.shim_path = candidate.clone()
                    return candidate
                }
            }
        }
        return error(failure)
    }
}

fn json_copy(value &json2.Any) json2.Any { return json2.decode[json2.Any](value.json_str()) or { panic(err) } }

pub fn (adapter &GoDebugAdapter) config_from_zed_format(scenario ZedDebugConfig) !DebugScenario {
    mut config := map[string]json2.Any{}
    match scenario.request {
        AttachRequest {
            config['request'] = 'attach'
            config['mode'] = 'local'
            config['processId'] = if id := scenario.request.process_id { json2.Any(id) } else { json2.Any(json2.Null{}) }
        }
        LaunchRequest {
            config['request'] = 'launch'
            config['mode'] = if scenario.request.program == '.' { 'debug' } else { 'exec' }
            config['program'] = scenario.request.program.clone()
            config['cwd'] = if cwd := scenario.request.cwd { json2.Any(cwd.clone()) } else { json2.Any(json2.Null{}) }
            mut args := []json2.Any{}
            for arg in scenario.request.args { args << arg.clone() }
            config['args'] = args
            mut env := map[string]json2.Any{}
            for key, value in scenario.request.env { env[key] = value.clone() }
            config['env'] = env
        }
    }
    if stop := scenario.stop_on_entry { config['stopOnEntry'] = stop }
    return DebugScenario{adapter: scenario.adapter, label: scenario.label, config: json2.Any(config)}
}

fn request_kind(config &json2.Any) !RequestKind {
    if config is map[string]json2.Any {
        if value := config['request'] {
            if value is string {
                if value == 'launch' { return .launch }
                if value == 'attach' { return .attach }
            }
        }
    }
    return error('unable to determine debug request kind')
}

fn update_delve(delegate &DapDelegate, adapter_path &string) ! {
    go_name := 'go'
    go_path := delegate.which(&go_name) or { return error('Go not found in path. Please install Go first, then Dlv will be installed automatically.') }
    env := {'GO111MODULE': 'on', 'GOBIN': adapter_path.clone()}
    args := ['install', 'github.com/go-delve/delve/cmd/dlv@latest']
    output := delegate.install_go(&go_path, &args, &env)!
    if !output.success {
        return error('failed to install dlv via `go install`. stdout: "${output.stdout}", stderr: "${output.stderr}"\n Please try installing it manually using \'go install github.com/go-delve/delve/cmd/dlv@latest\'')
    }
}

pub fn (mut adapter GoDebugAdapter) get_binary(delegate &DapDelegate, platform &Platform, task &DebugTaskDefinition, user_path ?string, user_args ?[]string, user_env ?map[string]string) !DebugAdapterBinary {
    adapter_path := os.join_path(delegate.debug_adapters_dir(), adapter_name)
    dlv_path := os.join_path(adapter_path, 'dlv${platform.exe_suffix()}')
    dlv_name := 'dlv'
    mut delve_path := ''
    if path := user_path { delve_path = path.clone() }
    else if path := delegate.which(&dlv_name) { delve_path = path }
    else {
        // Refresh managed Delve for each debug session so Go upgrades aren't blocked by a stale binary.
        update_delve(delegate, &adapter_path) or {
            if delegate.is_file(&dlv_path) {
                warning := 'Failed to update Delve, using cached version: ${err.msg()}'
                delegate.warn(&warning)
            } else { return err }
        }
        delve_path = dlv_path.clone()
    }
    mut cwd := delegate.worktree_root()
    if task.config is map[string]json2.Any {
        if value := task.config['cwd'] { if value is string { cwd = value.clone() } }
    }
    mut configuration := json_copy(&task.config)
    mut envs := if env := user_env { env.clone() } else { map[string]string{} }
    if mut configuration is map[string]json2.Any {
        if 'cwd' !in configuration { configuration['cwd'] = delegate.worktree_root() }
        handle_envs(mut configuration, mut envs, &cwd, delegate)
    }
    mut command := ?string(none)
    mut args := []string{}
    mut connection := ?TcpArguments(none)
    if options := task.tcp_connection {
        conn := delegate.configure_tcp(options.clone())!
        connection = TcpArguments{host: conn.host, port: conn.port, timeout: conn.timeout}
    } else {
        shim := adapter.install_shim(delegate, platform)!
        tcp := delegate.configure_tcp(TcpArgumentsTemplate{})!
        command = shim
        if supplied := user_args {
            args << delve_path
            for arg in supplied { args << arg.clone() }
        } else {
            args = [delve_path, 'dap', '--listen', '${tcp.host}:${tcp.port}']
            if platform.os_name == 'windows' { args << '--headless' }
        }
    }
    return DebugAdapterBinary{command: command, arguments: args, cwd: cwd, envs: envs, connection: connection, request_args: StartDebuggingRequestArguments{configuration: configuration, request: request_kind(&task.config)!}}
}

// delve doesn't do anything with the envFile setting, so we intercept it
pub fn handle_envs(mut config map[string]json2.Any, mut envs map[string]string, cwd ?&string, delegate &DapDelegate) bool {
    value := config['envFile'] or { return false }
    mut files := []string{}
    match value {
        string { files << value.clone() }
        []json2.Any { for item in value { if item is string { files << item.clone() } } }
        else { return false }
    }
    mut variables := map[string]string{}
    for file in files {
        mut path := file.clone()
        if !os.is_abs_path(path) {
            if dir := cwd { path = os.join_path(*dir, path) } else { continue }
        }
        if values := delegate.read_env_file(&path) {
            for key, entry in values { envs[key] = entry.clone(); variables[key] = entry.clone() }
        } else {
            warning := 'While starting Go debug session: failed to read env file "${path}"'
            delegate.warn(&warning)
        }
    }
    mut env_object := map[string]json2.Any{}
    for key, entry in variables { env_object[key] = entry.clone() }
    if existing := config['env'] {
        if existing is map[string]json2.Any { for key, entry in existing { env_object[key] = json_copy(&entry) } }
    }
    if env_object.len > 0 { config['env'] = env_object }
    // remove envFile now that it's been handled
    config.delete('envFile')
    return true
}
