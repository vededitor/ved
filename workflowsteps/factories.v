module workflowsteps

pub fn use_clang(value Job) Job {mut result:=value.clone();result.env['CC']='clang';result.env['CXX']='clang++';return result}
pub fn repository_owner_guard_expression(always bool) string {
 return default_repository_owner_guard+if always {' && always()'} else {''}
}
pub fn (value Job) with_repository_owner_guard() Job {mut result:=value.clone();result.condition=repository_owner_guard_expression(false);return result}
pub fn (value Workflow) with_minimal_permissions() Workflow {mut result:=value.clone();result.permissions={'contents':'read'};return result}
pub fn dependant_job(dependencies &[]NamedJob) Job {mut needs:=[]string{};for dependency in dependencies {needs<<dependency.name.clone()};return Job{needs:needs}}
pub fn release_job(dependencies &[]NamedJob) Job {mut result:=dependant_job(dependencies).with_repository_owner_guard();result.timeout_minutes=60;return result}
pub fn (value Step) with_zippy_git_identity() Step {
 mut result:=value
 result.environment(&literal_40,&zippy_name);result.environment(&literal_41,&zippy_email)
 result.environment(&literal_42,&zippy_name);result.environment(&literal_43,&zippy_email)
 return result
}
pub fn harden_runner() Step {
 mut step:=named_uses(&literal_44,&literal_45,&literal_46,&literal_47)
 // Audit mode logs egress and blocks nothing. Namespace requires v2.19.0+.
 step.input(&literal_48,string_value(&literal_49));return step
}
pub fn setup_pnpm() Step {
 mut step:=named_uses(&literal_50,&literal_51,&literal_52,&literal_53)
 step.input(&literal_54,string_value(&literal_55));return step
}
pub fn setup_node() Step {
 mut step:=named_uses(&literal_56,&literal_57,&literal_58,&literal_59)
 step.input(&literal_60,string_value(&literal_61));step.input(&literal_62,bool_value(true));step.input(&literal_63,bool_value(false));return step
}
pub fn setup_sentry() Step {
 mut step:=named_uses(&literal_64,&literal_65,&literal_66,&literal_67)
 step.input(&literal_68,string_value(&literal_69));return step
}
pub fn prettier() Step {return named_bash(&literal_70,&literal_71)}
pub fn cargo_fmt() Step {return named_bash(&literal_72,&literal_73)}
pub fn taiki_install_action(tool &string) Step {
 mut step:=named_uses(&literal_74,&literal_75,&literal_76,&literal_77)
 step.input(&literal_78,string_value(tool));return step
}
pub fn install_cargo_edit() Step {mut step:=taiki_install_action(&literal_79);step.name='steps::install_cargo_edit';return step}
pub fn cargo_install_nextest() Step {mut step:=taiki_install_action(&literal_80);step.name='steps::cargo_install_nextest';return step}
pub fn setup_cargo_config(platform Platform) Step {
 command:=if platform==.windows {'New-Item -ItemType Directory -Path "./../.cargo" -Force\nCopy-Item -Path "./.cargo/ci-config.toml" -Destination "./../.cargo/config.toml"\n'} else {'mkdir -p ./../.cargo\ncp ./.cargo/ci-config.toml ./../.cargo/config.toml\n'}
 return named_run(&literal_81,platform,&command)
}
pub fn cleanup_cargo_config(platform Platform) Step {
 command:=if platform==.windows {'Remove-Item -Recurse -Path "./../.cargo" -Force -ErrorAction SilentlyContinue\n'} else {'rm -rf ./../.cargo\n'}
 mut step:=named_run(&literal_82,platform,&command);step.condition='always()';return step
}
pub fn clear_target_dir_if_large(platform Platform) Step {
 command:=if platform==.windows {'./script/clear-target-dir-if-larger-than.ps1 350 200'} else {'./script/clear-target-dir-if-larger-than 350 200'}
 return named_run(&literal_83,platform,&command)
}
pub fn clippy(platform Platform,target ?string) Step {
 mut command:='./script/clippy'.to_owned()
 if platform==.windows {command='./script/clippy.ps1'.to_owned()} else if value:=target {command+=' --target '+value}
 return named_run(&literal_84,platform,&command)
}
pub fn install_rustup_target(target &string) Step {command:='rustup target add '+*target;return named_bash(&literal_85,&command)}
pub fn cache_rust_dependencies_namespace() Step {
 mut step:=named_uses(&literal_86,&literal_87,&literal_88,&literal_89)
 step.input(&literal_90,string_value(&literal_91));step.input(&literal_92,string_value(&literal_93));return step
}
pub fn setup_sccache(platform Platform) Step {
 command:=if platform==.windows {'./script/setup-sccache.ps1'} else {'./script/setup-sccache'}
 mut step:=named_run(&literal_94,platform,&command)
 step.environment(&literal_95,&literal_96);step.environment(&literal_97,&literal_98)
 step.environment(&literal_99,&literal_100);step.environment(&literal_101,&literal_102);return step
}
pub fn show_sccache_stats(platform Platform) Step {
 // PowerShell needs the absolute wrapper path before GITHUB_PATH takes effect;
 // forks without secrets may not set RUSTC_WRAPPER at all.
 command:=if platform==.windows {r'if ($env:RUSTC_WRAPPER) { & $env:RUSTC_WRAPPER --show-stats }; exit 0'} else {'sccache --show-stats || true'}
 return named_run(&literal_103,platform,&command)
}
pub fn cache_nix_dependencies_namespace() Step {
 mut step:=named_uses(&literal_104,&literal_105,&literal_106,&literal_107)
 step.input(&literal_108,string_value(&literal_109));return step
}
pub fn cache_nix_store_macos() Step {
 // /nix is read-only on macOS; cache a writable directory and import/export
 // store paths in the separate workflow steps.
 mut step:=named_uses(&literal_110,&literal_111,&literal_112,&literal_113)
 step.input(&literal_114,string_value(&literal_115));return step
}
pub fn setup_linux() Step {return named_bash(&literal_116,&literal_117)}
pub fn download_wasi_sdk() Step {return named_bash(&literal_118,&literal_119)}
pub fn install_linux_dependencies(job Job) Job {mut result:=job.clone();result.steps<<setup_linux();result.steps<<download_wasi_sdk();return result}
pub fn script(name &string) Step {return if name.ends_with(literal_120) {named_pwsh(name,name)} else {named_bash(name,name)}}
