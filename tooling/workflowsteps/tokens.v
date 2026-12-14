module workflowsteps

pub enum TokenPermissions { contents issues members pull_requests workflows }
pub fn (permission TokenPermissions) environment_name() string {
 return match permission {.contents {'permission-contents'} .issues {'permission-issues'} .members {'permission-members'} .pull_requests {'permission-pull-requests'} .workflows {'permission-workflows'}}
}
pub enum Level { none read write }
pub struct Permission {pub: permission TokenPermissions level Level}
pub struct RepositoryTarget {pub: owner string repositories string}
pub fn repository_target(owner &string,repositories &[]string) RepositoryTarget {return RepositoryTarget{owner.clone(),repositories.join(literal_5)}}
pub fn current_repository() RepositoryTarget {return RepositoryTarget{'$'+'{{ github.repository_owner }}','$'+'{{ github.event.repository.name }}'}}
const zippy_app_id = r'${{ secrets.ZED_ZIPPY_APP_ID }}'
const zippy_app_secret = r'${{ secrets.ZED_ZIPPY_APP_PRIVATE_KEY }}'
pub struct Unset {}
// Typestate retains the Rust guarantees: into_step only accepts both selected
// repository target and selected permissions. Credentials remain borrowed.
pub struct GenerateAppToken['a,T,P] {
pub:
 job_name string
 app_id &'a string
 app_secret &'a string
 target T
 permissions P
}
pub fn generate_token['a](id &'a string, secret &'a string) GenerateAppToken['a,Unset,Unset] {
 return generate_token_with_job_name(id,secret,&literal_6)
}
pub fn generate_token_with_job_name['a](id &'a string,secret &'a string,name &string) GenerateAppToken['a,Unset,Unset] {
 return GenerateAppToken['a,Unset,Unset]{job_name:name.clone(),app_id:id,app_secret:secret}
}
// Secret expressions are static workflow inputs, not credentials read at translation time.
pub fn authenticate_as_zippy() GenerateAppToken['static,Unset,Unset] {
 return GenerateAppToken['static,Unset,Unset]{job_name:'steps::authenticate_as_zippy',app_id:&zippy_app_id,app_secret:&zippy_app_secret}
}
pub fn (token GenerateAppToken['a,Unset,P]) for_repository['a,P](target RepositoryTarget) GenerateAppToken['a,RepositoryTarget,P] {
 return GenerateAppToken['a,RepositoryTarget,P]{job_name:token.job_name,app_id:token.app_id,app_secret:token.app_secret,target:target,permissions:token.permissions}
}
pub fn (token GenerateAppToken['a,T,Unset]) with_permissions['a,T](permissions []Permission) GenerateAppToken['a,T,[]Permission] {
 return GenerateAppToken['a,T,[]Permission]{job_name:token.job_name,app_id:token.app_id,app_secret:token.app_secret,target:token.target,permissions:permissions}
}
pub fn token_step['a](token GenerateAppToken['a,RepositoryTarget,[]Permission]) (Step,StepOutput) {
 mut step:=named_uses(&token.job_name,&literal_7,&literal_8,&literal_9)
 step.id='generate-token'
 step.input(&literal_10,string_value(token.app_id));step.input(&literal_11,string_value(token.app_secret))
 step.input(&literal_12,string_value(&token.target.owner));step.input(&literal_13,string_value(&token.target.repositories))
 for item in token.permissions {key:=item.permission.environment_name();level:=item.level.str();step.input(&key,string_value(&level))}
 return step,StepOutput{'generate-token','token'}
}

pub struct BotCommitStep implements IClone {pub mut: message string branch string files string token string}
pub fn bot_commit(message &string,branch &string,token &StepOutput) BotCommitStep {return BotCommitStep{message.clone(),branch.clone(),&literal_14,token.str()}}
pub fn (value BotCommitStep) with_files(files &string) BotCommitStep {mut result:=value.clone();result.files=files.clone();return result}
pub fn (value BotCommitStep) into_step() Step {
 mut step:=named_uses(&literal_15,&literal_16,&literal_17,&literal_18)
 ref_name:='refs/heads/'+value.branch
 step.id='commit';step.input(&literal_19,string_value(&value.message));step.input(&literal_20,string_value(&ref_name))
 step.input(&literal_21,string_value(&value.files));step.input(&literal_22,string_value(&value.token));return step
}
pub enum RefKind { tag branch }
pub struct GitRef implements IClone {pub: kind_value RefKind name string}
pub fn tag(name &string) GitRef {return GitRef{.tag,name.clone()}}
pub fn branch(name &string) GitRef {return GitRef{.branch,name.clone()}}
pub fn (value &GitRef) create_ref_path() string {return 'refs/'+value.update_ref_path()}
pub fn (value &GitRef) update_ref_path() string {return match value.kind_value {.tag {'tags/'+value.name} .branch {'heads/'+value.name}}}
pub fn (value &GitRef) kind() string {return value.kind_value.str()}
pub struct RefSha {pub: context bool custom string}
pub fn custom_sha(value &string) RefSha {return RefSha{custom:value.clone()}}
pub fn context_sha() RefSha {return RefSha{context:true}}
pub struct RefOp {pub: git_ref GitRef update bool force bool sha RefSha token string}
pub fn create_ref(git_ref GitRef,sha RefSha,token &StepOutput) RefOp {return RefOp{git_ref:git_ref,sha:sha,token:token.str()}}
pub fn update_ref(git_ref GitRef,sha RefSha,token &StepOutput,force bool) RefOp {return RefOp{git_ref:git_ref,sha:sha,token:token.str(),update:true,force:force}}
pub fn (operation RefOp) into_step() Step {
 api_method:=if operation.update {'updateRef'} else {'createRef'}
 ref_path:=if operation.update {operation.git_ref.update_ref_path()} else {operation.git_ref.create_ref_path()}
 force_line:=if operation.update {',\n    force: '+operation.force.str()} else {''.to_owned()}
 prefix:=if operation.update {'update_'} else {'create_'}
 name:='steps::'+prefix+operation.git_ref.kind()
 sha:=if operation.sha.context {'context.sha'.to_owned()} else {"'"+operation.sha.custom+"'"}
 script_text:='github.rest.git.'+api_method+'({\n    owner: context.repo.owner,\n    repo: context.repo.repo,\n    ref: \''+ref_path+'\',\n    sha: '+sha+force_line+'\n})\n'
 return github_script(script_text).custom_name(&name).token(&operation.token).into_step()
}
pub struct CreatePrStep implements IClone {pub mut: title string body string branch string base string token string assignees ?string labels ?string path ?string}
pub fn create_pr(title &string,branch &string,token &StepOutput) CreatePrStep {
 return CreatePrStep{title:title.clone(),body:'Release Notes:\n\n- N/A',branch:branch.clone(),base:'main',token:token.str(),assignees:r'${{ github.actor }}'}
}
pub fn (value CreatePrStep) with_body(body &string) CreatePrStep {mut result:=value.clone();result.body=body.clone();return result}
pub fn (value CreatePrStep) with_assignee(assignee &string) CreatePrStep {mut result:=value.clone();result.assignees=assignee.clone();return result}
pub fn (value CreatePrStep) with_labels(labels &string) CreatePrStep {mut result:=value.clone();result.labels=labels.clone();return result}
pub fn (value CreatePrStep) with_path(path &string) CreatePrStep {mut result:=value.clone();result.path=path.clone();return result}
pub fn (value CreatePrStep) into_step() Step {
 mut step:=named_uses(&literal_23,&literal_24,&literal_25,&literal_26)
 step.input(&literal_27,string_value(&value.title));step.input(&literal_28,string_value(&value.body));step.input(&literal_29,string_value(&value.title))
 step.input(&literal_30,string_value(&value.branch));step.input(&literal_31,string_value(&zippy_committer));step.input(&literal_32,string_value(&zippy_committer))
 step.input(&literal_33,string_value(&value.base));step.input(&literal_34,bool_value(true));step.input(&literal_35,string_value(&value.token));step.input(&literal_36,bool_value(true))
 if assignees:=value.assignees {step.input(&literal_37,string_value(&assignees))}
 if labels:=value.labels {step.input(&literal_38,string_value(&labels))}
 if path:=value.path {step.input(&literal_39,string_value(&path))}
 return step
}
