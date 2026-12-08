// vtest vflags: -ownership
module workflowsteps

fn test_checkout_preserves_optional_inputs_and_json_types() {
 name:='source';path:='tree';repository:='owner/repo';revision:='main'
 token:=StepOutput{'auth','token'}
 step:=checkout_repo().with_custom_name(&name).with_full_history().with_fetch_tags().with_repository(&repository).with_path(&path).with_ref(&revision).with_token(&token).into_step()
 assert step.name=='source'
 assert step.inputs['clean'].kind==.bool_value
 assert step.inputs['clean'].text=='false'
 assert step.inputs['fetch-depth'].kind==.integer_value
 assert step.inputs['fetch-depth'].text=='0'
 assert step.inputs['path'].text=='tree'
 assert step.inputs['repository'].text=='owner/repo'
 assert step.inputs['token'].text==r'${{ steps.auth.outputs.token }}'
 assert checkout_repo().into_step().inputs.len==1
 assert checkout_repo().with_deep_history_on_non_main().into_step().inputs['fetch-depth'].text==r"${{ github.ref == 'refs/heads/main' && 2 || 350 }}"
}
fn test_platform_commands_and_cache_metadata() {
 assert setup_cargo_config(.windows).shell==pwsh_shell
 assert setup_cargo_config(.linux).run.contains('cp ./.cargo/ci-config.toml')
 assert cleanup_cargo_config(.mac).condition=='always()'
 assert clear_target_dir_if_large(.windows).run.ends_with('.ps1 350 200')
 assert clippy(.windows,'ignored-target').run=='./script/clippy.ps1'
 assert clippy(.linux,'x86_64-unknown-linux-gnu').run.ends_with('--target x86_64-unknown-linux-gnu')
 assert show_sccache_stats(.windows).run.contains(r'$env:RUSTC_WRAPPER')
 assert setup_sccache(.linux).env['SCCACHE_BUCKET']=='sccache-zed'
 assert cache_nix_store_macos().inputs['path'].text=='~/nix-cache'
 assert cache_nix_dependencies_namespace().inputs['cache'].text=='nix'
 assert cache_rust_dependencies_namespace().inputs['path'].text=='~/.rustup'
 assert setup_node().inputs['package-manager-cache'].text=='false'
}
fn test_nextest_filters() {
 filter:='package(test)';job:='orchestrate'
 step:=cargo_nextest(.windows).with_filter_expr(&filter).with_changed_packages_filter(&job).into_step()
 assert step.shell=='pwsh'
 assert step.run.contains(' -E "package(test)"')
 assert step.run.contains('needs.orchestrate.outputs.changed_packages')
 assert step.run.contains(r"format(' -E "+'"'+r"{0}"+'"'+r"', needs.orchestrate.outputs.changed_packages)")
}
fn test_artifact_and_script_options() {
 condition:='success()';path:='out';name:='build';key:='MODE';val:='release'
 upload:=upload_artifact(name.clone(),path.clone()).if_no_files_found(.error).retention_days(7).if_condition(condition.clone()).overwrite(true).into_step()
 assert upload.inputs['retention-days'].kind==.string_value
 assert upload.inputs['retention-days'].text=='7'
 assert upload.inputs['overwrite'].text=='true'
 assert upload.condition=='success()'
 download:=download_artifact().artifact_name(name.clone()).path(&path).into_step()
 assert download.inputs['name'].text=='build'
 script_step:=github_script('return 1'.to_owned()).custom_name(&name).id(&name).result_encoding(.json_value).token(&name).env(key.clone(),val.clone()).into_step()
 assert script_step.env['MODE']=='release'
 assert script_step.inputs['result-encoding'].text=='json'
 assert script_step.inputs['script'].text=='return 1'
 assert script_step.id=='build'
}
fn test_app_token_typestate_and_borrowed_credentials() {
 id:='app'.to_owned();secret:='private'.to_owned()
 builder:=generate_token(&id,&secret)
 scoped:=builder.for_repository(current_repository())
 selected:=scoped.with_permissions([Permission{.contents,.write},Permission{.issues,.read}])
 step,output:=token_step(selected)
 assert step.inputs['app-id'].text=='app'
 assert step.inputs['private-key'].text=='private'
 assert step.inputs['permission-contents'].text=='write'
 assert output.str()==r'${{ steps.generate-token.outputs.token }}'
 assert id=='app' && secret=='private'
}
fn test_ref_operations_and_bot_commit() {
 name:='release';sha:='abc';message:='release build';files:='*.md';token:=StepOutput{'auth','token'}
 created:=create_ref(tag(&name),custom_sha(&sha),&token).into_step()
 assert created.name=='steps::create_tag'
 assert created.inputs['script'].text.contains('github.rest.git.createRef')
 assert created.inputs['script'].text.contains("ref: 'refs/tags/release'")
 updated:=update_ref(branch(&name),context_sha(),&token,true).into_step()
 assert updated.name=='steps::update_branch'
 assert updated.inputs['script'].text.contains("ref: 'heads/release'")
 assert updated.inputs['script'].text.contains('sha: context.sha,\n    force: true')
 committed:=bot_commit(&message,&name,&token).with_files(&files).into_step()
 assert committed.inputs['ref'].text=='refs/heads/release'
 assert committed.inputs['files'].text=='*.md'
}
fn test_pull_request_options_and_identity() {
 title:='New release';branch_name:='release';body:='Body';assignee:='person';labels:='release';path:='repo'
 token:=StepOutput{'auth','token'}
 step:=create_pr(&title,&branch_name,&token).with_body(&body).with_assignee(&assignee).with_labels(&labels).with_path(&path).into_step()
 assert step.inputs['title'].text==step.inputs['commit-message'].text
 assert step.inputs['assignees'].text=='person'
 assert step.inputs['delete-branch'].kind==.bool_value
 assert step.inputs['sign-commits'].text=='true'
 named:='compile';command:='build'
 identity:=named_bash(&named,&command).with_zippy_git_identity()
 assert identity.env['GIT_AUTHOR_EMAIL']==identity.env['GIT_COMMITTER_EMAIL']
 assert identity.env['GIT_AUTHOR_NAME']=='zed-zippy[bot]'
}
fn test_job_guards_and_name_resolution() {
 dependencies:=[NamedJob{'prepare',Job{}},NamedJob{'test',Job{}}]
 job:=release_job(&dependencies)
 assert job.needs==['prepare','test']
 assert job.timeout_minutes==60
 assert job.condition==default_repository_owner_guard
 assert repository_owner_guard_expression(true).ends_with(' && always()')
 assert install_linux_dependencies(use_clang(Job{})).steps.len==2
 name:='workflows::release::run'
 assert named_workflow(&name).name=='workflows::release'
 assert named_job(&name,Job{}).name=='run'
 frames:=['one','two','three','skip','xtask::tasks::workflows::release::publish']
 assert function_name(&frames,1)=='release::publish'
 assert Workflow{}.with_minimal_permissions().permissions['contents']=='read'
}
fn increment(value int) int {return value+1}
fn decrement(value int) int {return value-1}
fn add_value(value int,extra int) int {return value+extra}
fn stringify(value int) string {return value.str()}
fn test_fluent_conditionals() {
 assert builder_map[int,string](4,stringify)=='4'
 assert builder_when(4,true,increment)==5
 assert builder_when(4,false,increment)==4
 assert builder_when_else(4,false,increment,decrement)==3
 present:=?int(3);absent:=?int(none)
 assert builder_when_some[int,int](4,present,add_value)==7
 assert builder_when_some[int,int](4,absent,add_value)==4
 present_ref:=OptionalValue[int]{present};absent_ref:=OptionalValue[int]{absent}
 assert builder_when_none[int,int](4,&present_ref,increment)==4
 assert builder_when_none[int,int](4,&absent_ref,increment)==5
}
