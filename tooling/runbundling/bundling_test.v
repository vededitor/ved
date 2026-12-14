// vtest vflags: -ownership
module runbundling

fn fixture_dependencies() Dependencies {
 mut steps:=map[string]Step{}
 for name in ['checkout_repo','cache_rust_dependencies_namespace','setup_node','setup_sentry','clear_target_dir_if_large_mac','clear_target_dir_if_large_windows','cache_nix_dependencies_namespace'] { steps[name]=Step{name:name.clone()} }
 return Dependencies{mac_runner:'mac',windows_runner:'windows',linux_aarch64_runner:'linux-arm',linux_x86_64_runner:'linux-x86',common_steps:steps,linux_install_steps:[Step{name:'install_linux_dependencies'}]}
}
fn test_workflow_jobs_conditions_and_upload_paths() {
 d:=fixture_dependencies()
 w:=run_bundling(&d)!
 assert w.jobs.len == 8 && w.cancel_in_progress && w.minimal_permissions
 assert w.jobs[0].name == 'bundle_linux_aarch64'
 assert w.jobs[0].job.env['CC'] == 'clang-18'
 assert w.jobs[0].job.steps[w.jobs[0].job.steps.len-1].artifact_path == 'target/zed-remote-server-linux-aarch64.gz'
 assert w.jobs[4].job.steps[w.jobs[4].job.steps.len-2].artifact_path == 'target/aarch64-apple-darwin/release/Zed-aarch64.dmg'
 assert w.jobs[7].job.steps[3].run == 'script/bundle-windows.ps1 -Architecture x86_64'
 assert w.jobs[0].job.condition.contains('run-bundling')
 deps:=['build']
 linux:=bundle_linux(.x86_64,.nightly,true,&deps,&d)!
 assert linux.job.condition == ''
 assert linux.job.needs == ['build']
 assert linux.job.steps[5].run == './script/bundle-linux --require-sentry'
}
fn test_static_bwrap_and_nightly_platform_scripts() {
 d:=fixture_dependencies()
 deps:=[]string{}
 job:=build_static_bwrap(.aarch64,&deps,&d)!
 assert job.job.steps[1].uses.ends_with('@02a151ada4993995686f9ed4f1be7cfbb229e56f')
 assert job.job.steps[4].run.contains('gzip -f --stdout --best bwrap-linux-aarch64 > bwrap-linux-aarch64.gz')
 assert job.job.steps[5].error_if_no_files
 assert set_release_channel_to_nightly(.windows).shell == 'pwsh'
 assert set_release_channel_to_nightly(.mac).run.contains('git rev-parse --short HEAD')
}
