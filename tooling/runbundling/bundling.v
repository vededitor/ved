// SPDX-License-Identifier: GPL-3.0-or-later
// Source: tooling/xtask/src/tasks/workflows/run_bundling.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module runbundling

import tooling.workflowvars

pub enum Arch { aarch64 x86_64 }
pub enum Platform { linux mac windows }
pub enum ReleaseChannel { nightly }
pub struct Step implements IClone {
pub:
 name string
 shell string
 run string
 uses string
 with_values map[string]string
 working_directory string
 artifact_path string
 artifact_name string
 error_if_no_files bool
}
pub struct Job {
pub mut:
 needs []string
 condition string
 timeout_minutes int = 60
 runs_on string
 env map[string]string
 steps []Step
}
pub struct NamedJob { pub: name string job Job }
pub struct Workflow {
pub:
 minimal_permissions bool
 pull_request_types []string
 concurrency_group string
 cancel_in_progress bool
 env map[string]string
 jobs []NamedJob
}
// Typed placeholders for external runners and workflow-step factories. Missing
// entries fail visibly. Values are copied only when an independent job owns them.
pub struct Dependencies {
pub:
 mac_runner string
 windows_runner string
 linux_aarch64_runner string
 linux_x86_64_runner string
 common_steps map[string]Step
 linux_install_steps []Step
}
pub fn (d &Dependencies) step(name &string) !Step {
 value := d.common_steps[*name] or { return error('missing workflow step adapter: ${*name}') }
 return value.clone()
}
fn common(d &Dependencies, name string) !Step { return d.step(&name) }
fn linux_runner(d &Dependencies, arch Arch) !string {
 value := if arch == .aarch64 { d.linux_aarch64_runner.clone() } else { d.linux_x86_64_runner.clone() }
 if value == '' { return error('missing Linux bundler runner') }
 return value
}
pub fn bundle_job(deps &[]string) Job {
 return Job{needs:deps.clone(),condition:if deps.len == 0 { "(github.event.action == 'labeled' && github.event.label.name == 'run-bundling') ||\n(github.event.action == 'synchronize' && contains(github.event.pull_request.labels.*.name, 'run-bundling'))" } else { '' },timeout_minutes:60}
}
pub fn run_bundling(d &Dependencies) !Workflow {
 deps := []string{}
 jobs := [
  bundle_linux(.aarch64,none,false,&deps,d)!,
  bundle_linux(.x86_64,none,false,&deps,d)!,
  build_static_bwrap(.aarch64,&deps,d)!,
  build_static_bwrap(.x86_64,&deps,d)!,
  bundle_mac(.aarch64,none,&deps,d)!,
  bundle_mac(.x86_64,none,&deps,d)!,
  bundle_windows(.aarch64,none,&deps,d)!,
  bundle_windows(.x86_64,none,&deps,d)!,
 ]
 return Workflow{minimal_permissions:true,pull_request_types:['labeled','synchronize'],concurrency_group:r'${{ github.workflow }}-${{ github.head_ref || github.ref }}',cancel_in_progress:true,env:{'CARGO_TERM_COLOR':'always','RUST_BACKTRACE':'1'},jobs:jobs}
}
pub fn print_macos_toolchain() Step {
 return Step{name:'print_macos_toolchain',shell:'bash',run:'sw_vers\nxcode-select -p\nxcodebuild -version\nxcrun --sdk macosx --show-sdk-version\nxcrun --sdk macosx --show-sdk-path\nxcrun clang --version\nprintf \'DEVELOPER_DIR=%s\\n\' "\${DEVELOPER_DIR-<unset>}"\nprintf \'SDKROOT=%s\\n\' "\${SDKROOT-<unset>}"\nprintf \'MACOSX_DEPLOYMENT_TARGET=%s\\n\' "\${MACOSX_DEPLOYMENT_TARGET-<unset>}"\n'}
}
pub fn bundle_mac_step(arch Arch) Step {
 target := if arch == .aarch64 { 'aarch64-apple-darwin' } else { 'x86_64-apple-darwin' }
 return Step{name:'bundle_mac',shell:'bash',run:'./script/bundle-mac ${target}'}
}
pub fn bundle_mac(arch Arch, channel ?ReleaseChannel, deps &[]string, d &Dependencies) !NamedJob {
 if d.mac_runner == '' { return error('missing macOS bundler runner') }
 target := if arch == .aarch64 { 'aarch64-apple-darwin' } else { 'x86_64-apple-darwin' }
 artifact := if arch == .aarch64 { workflowvars.asset_mac_aarch64 } else { workflowvars.asset_mac_x86_64 }
 remote := if arch == .aarch64 { workflowvars.asset_remote_server_mac_aarch64 } else { workflowvars.asset_remote_server_mac_x86_64 }
 mut job:=bundle_job(deps)
 job.runs_on=d.mac_runner.clone()
 job.env=workflowvars.bundle_envs(.mac).values
 job.steps << common(d,'checkout_repo')!
 job.steps << common(d,'cache_rust_dependencies_namespace')!
 if value:=channel { job.steps << set_release_channel(.mac,value) }
 job.steps << common(d,'setup_node')!
 job.steps << common(d,'setup_sentry')!
 job.steps << common(d,'clear_target_dir_if_large_mac')!
 job.steps << print_macos_toolchain()
 job.steps << bundle_mac_step(arch)
 path:='target/${target}/release/${artifact}'
 remote_path:='target/${remote}'
 job.steps << upload_artifact(&path)!
 job.steps << upload_artifact(&remote_path)!
 return NamedJob{name:'bundle_mac_${arch}',job:job}
}
pub fn upload_artifact(path &string) !Step {
 // Equivalent to Path::file_name, including its trailing-separator handling.
 trimmed:=path.trim_right('/')
 name:=trimmed.all_after_last('/')
 if name == '' || name == '.' || name == '..' { return error('artifact path has no file name') }
 return Step{name:'upload_artifact',artifact_name:name.clone(),artifact_path:path.clone(),error_if_no_files:true}
}
pub fn build_static_bwrap(arch Arch,deps &[]string,d &Dependencies) !NamedJob {
 artifact:=if arch == .aarch64 { workflowvars.asset_bwrap_linux_aarch64 } else { workflowvars.asset_bwrap_linux_x86_64 }
 if !artifact.ends_with('.gz') { return error('static bwrap artifact name should end in .gz') }
 binary:=artifact[..artifact.len-3]
 copy_artifact:='cp result/bin/bwrap ${binary}\nchmod 755 ${binary}\ngzip -f --stdout --best ${binary} > ${artifact}\n'
 mut job:=bundle_job(deps)
 job.runs_on=linux_runner(d,arch)!
 job.steps << common(d,'cache_nix_dependencies_namespace')!
 // Preserve the pinned action revisions (v31 and v16).
 job.steps << Step{name:'install-nix-action',uses:'cachix/install-nix-action@02a151ada4993995686f9ed4f1be7cfbb229e56f',with_values:{'github_access_token':workflowvars.github_token}}
 job.steps << Step{name:'cachix-action',uses:'cachix/cachix-action@0fc020193b5a1fa3ac4575aa3a7d3aa6a35435ad',with_values:{'name':'zed','authToken':workflowvars.cachix_auth_token,'cachixArgs':'-v'}}
 job.steps << Step{shell:'bash',run:'nix build nixpkgs#pkgsStatic.bubblewrap -L'}
 job.steps << Step{shell:'bash',run:copy_artifact}
 job.steps << upload_artifact(&artifact)!
 return NamedJob{name:'build_static_bwrap_linux_${arch}',job:job}
}
pub fn bundle_linux(arch Arch,channel ?ReleaseChannel,require_sentry bool,deps &[]string,d &Dependencies) !NamedJob {
 artifact:=if arch == .aarch64 { workflowvars.asset_linux_aarch64 } else { workflowvars.asset_linux_x86_64 }
 remote:=if arch == .aarch64 { workflowvars.asset_remote_server_linux_aarch64 } else { workflowvars.asset_remote_server_linux_x86_64 }
 mut job:=bundle_job(deps)
 job.runs_on=linux_runner(d,arch)!
 job.env=workflowvars.bundle_envs(.linux).values
 job.env['CC']='clang-18'
 job.env['CXX']='clang++-18'
 job.env['LLD']='/usr/bin/ld.lld-18'
 job.steps << common(d,'checkout_repo')!
 job.steps << common(d,'cache_rust_dependencies_namespace')!
 if value:=channel { job.steps << set_release_channel(.linux,value) }
 job.steps << common(d,'setup_sentry')!
 for step in d.linux_install_steps { job.steps << step.clone() }
 job.steps << Step{shell:'bash',run:if require_sentry { './script/bundle-linux --require-sentry' } else { './script/bundle-linux' }}
 path:='target/release/${artifact}'
 remote_path:='target/${remote}'
 job.steps << upload_artifact(&path)!
 job.steps << upload_artifact(&remote_path)!
 return NamedJob{name:'bundle_linux_${arch}',job:job}
}
pub fn bundle_windows_step(arch Arch) Step {
 return Step{name:'bundle_windows',shell:'pwsh',run:'script/bundle-windows.ps1 -Architecture ${arch}',working_directory:r'${{ env.ZED_WORKSPACE }}'}
}
pub fn bundle_windows(arch Arch,channel ?ReleaseChannel,deps &[]string,d &Dependencies) !NamedJob {
 if d.windows_runner == '' { return error('missing Windows bundler runner') }
 artifact:=if arch == .aarch64 { workflowvars.asset_windows_aarch64 } else { workflowvars.asset_windows_x86_64 }
 remote:=if arch == .aarch64 { workflowvars.asset_remote_server_windows_aarch64 } else { workflowvars.asset_remote_server_windows_x86_64 }
 mut job:=bundle_job(deps)
 job.runs_on=d.windows_runner.clone()
 job.env=workflowvars.bundle_envs(.windows).values
 job.steps << common(d,'checkout_repo')!
 if value:=channel { job.steps << set_release_channel(.windows,value) }
 job.steps << common(d,'setup_sentry')!
 job.steps << common(d,'clear_target_dir_if_large_windows')!
 job.steps << bundle_windows_step(arch)
 path:='target/${artifact}'
 remote_path:='target/${remote}'
 job.steps << upload_artifact(&path)!
 job.steps << upload_artifact(&remote_path)!
 return NamedJob{name:'bundle_windows_${arch}',job:job}
}
pub fn set_release_channel(platform Platform,channel ReleaseChannel) Step {
 return match channel { .nightly { set_release_channel_to_nightly(platform) } }
}
pub fn set_release_channel_to_nightly(platform Platform) Step {
 if platform == .windows {
  return Step{shell:'pwsh',working_directory:r'${{ env.ZED_WORKSPACE }}',run:'\$ErrorActionPreference = "Stop"\n\$version = git rev-parse --short HEAD\nWrite-Host "Publishing version: \$version on release channel nightly"\n"nightly" | Set-Content -Path "crates/zed/RELEASE_CHANNEL"\n'}
 }
 return Step{shell:'bash',run:'set -eu\nversion=\$(git rev-parse --short HEAD)\necho "Publishing version: \${version} on release channel nightly"\necho "nightly" > crates/zed/RELEASE_CHANNEL\n'}
}
