module workflowsteps

pub struct Nextest implements IClone { pub mut: step Step }
pub fn cargo_nextest(platform Platform) Nextest {
 return Nextest{named_run(&literal_121,platform,&literal_122)}
}
pub fn (value Nextest) with_filter_expr(expression &string) Nextest {
 mut result := value.clone()
 if result.step.run != '' { result.step.run += ' -E "' + *expression + '"' }
 return result
}
pub fn (value Nextest) with_changed_packages_filter(job &string) Nextest {
 mut result := value.clone()
 if result.step.run != '' {
  result.step.run += '$' + '{{ needs.' + *job + '.outputs.changed_packages && format(\' -E "{0}"\', needs.' + *job + '.outputs.changed_packages) || \'\' }}'
 }
 return result
}
pub fn (value Nextest) into_step() Step { return value.step }

pub enum FetchDepthKind { shallow full custom }
pub struct CheckoutStep implements IClone {
pub mut:
 fetch_depth FetchDepthKind
 custom_depth InputValue
 fetch_tags bool
 name ?string
 token ?string
 path ?string
 repository ?string
 ref_name ?string
}
pub fn checkout_repo() CheckoutStep { return CheckoutStep{} }
pub fn (value CheckoutStep) with_full_history() CheckoutStep { mut result:=value.clone();result.fetch_depth=.full;return result }
pub fn (value CheckoutStep) with_custom_name(name &string) CheckoutStep { mut result:=value.clone();result.name=name.clone();return result }
pub fn (value CheckoutStep) with_custom_fetch_depth(depth InputValue) CheckoutStep { mut result:=value.clone();result.fetch_depth=.custom;result.custom_depth=depth;return result }
// Sets fetch-depth to 2 on main and 350 on all other branches.
pub fn (value CheckoutStep) with_deep_history_on_non_main() CheckoutStep {
 return value.with_custom_fetch_depth(string_value(&literal_123))
}
pub fn (value CheckoutStep) with_token(token &StepOutput) CheckoutStep { mut result:=value.clone();result.token=token.str();return result }
pub fn (value CheckoutStep) with_path(path &string) CheckoutStep { mut result:=value.clone();result.path=path.clone();return result }
pub fn (value CheckoutStep) with_repository(repository &string) CheckoutStep { mut result:=value.clone();result.repository=repository.clone();return result }
pub fn (value CheckoutStep) with_ref(name &string) CheckoutStep { mut result:=value.clone();result.ref_name=name.clone();return result }
pub fn (value CheckoutStep) with_fetch_tags() CheckoutStep { mut result:=value.clone();result.fetch_tags=true;return result }
pub fn (value CheckoutStep) into_step() Step {
 name:=value.name or { 'steps::checkout_repo'.to_owned() }
 mut step:=named_uses(&name,&literal_124,&literal_125,&literal_126)
 // Prevent checkout's git clean -ffdx from deleting the target directory.
 step.input(&literal_127,bool_value(false))
 match value.fetch_depth { .shallow {} .full {step.input(&literal_128,integer_value(0))} .custom {step.input(&literal_129,value.custom_depth)} }
 if path:=value.path {step.input(&literal_130,string_value(&path))}
 if repository:=value.repository {step.input(&literal_131,string_value(&repository))}
 if value.fetch_tags {step.input(&literal_132,bool_value(true))}
 if ref_name:=value.ref_name {step.input(&literal_133,string_value(&ref_name))}
 if token:=value.token {step.input(&literal_134,string_value(&token))}
 return step
}

pub enum ResultEncoding { string_value json_value }
pub fn (value ResultEncoding) as_str() string { return match value {.string_value {'string'} .json_value {'json'}} }
pub struct GitHubScriptStep implements IClone {
pub mut:
 name string
 script string
 step_id ?string
 encoding ?ResultEncoding
 token_value ?string
 environments map[string]string
}
pub fn github_script(script string) GitHubScriptStep { return GitHubScriptStep{name:'steps::github_script',script:script} }
pub fn (value GitHubScriptStep) custom_name(name &string) GitHubScriptStep {mut result:=value.clone();result.name=name.clone();return result}
pub fn (value GitHubScriptStep) id(id &string) GitHubScriptStep {mut result:=value.clone();result.step_id=id.clone();return result}
pub fn (value GitHubScriptStep) result_encoding(encoding ResultEncoding) GitHubScriptStep {mut result:=value.clone();result.encoding=encoding;return result}
pub fn (value GitHubScriptStep) token(token &string) GitHubScriptStep {mut result:=value.clone();result.token_value=token.clone();return result}
pub fn (value GitHubScriptStep) env(key string,val string) GitHubScriptStep {mut result:=value.clone();result.environments[key]=val;return result}
pub fn (value GitHubScriptStep) into_step() Step {
 mut step:=named_uses(&value.name,&literal_135,&literal_136,&github_script_sha)
 step.input(&literal_137,string_value(&value.script))
 if encoding:=value.encoding {text:=encoding.as_str();step.input(&literal_138,string_value(&text))}
 if token:=value.token_value {step.input(&literal_139,string_value(&token))}
 if id:=value.step_id {step.id=id.clone()}
 for key,val in value.environments {step.environment(&key,&val)}
 return step
}
pub enum IfNoFilesFound { warn error ignore }
pub fn (value IfNoFilesFound) as_str() string { return match value {.warn {'warn'} .error {'error'} .ignore {'ignore'}} }
pub struct UploadArtifactStep implements IClone {
pub mut:
 name string
 artifact_name string
 path string
 missing ?IfNoFilesFound
 days ?u32
 condition ?string
 replace bool
}
pub fn upload_artifact(name string,path string) UploadArtifactStep {return UploadArtifactStep{name:'steps::upload_artifact',artifact_name:name,path:path}}
pub fn (value UploadArtifactStep) if_no_files_found(behavior IfNoFilesFound) UploadArtifactStep {mut result:=value.clone();result.missing=behavior;return result}
pub fn (value UploadArtifactStep) retention_days(days u32) UploadArtifactStep {mut result:=value.clone();result.days=days;return result}
pub fn (value UploadArtifactStep) if_condition(condition string) UploadArtifactStep {mut result:=value.clone();result.condition=condition;return result}
pub fn (value UploadArtifactStep) overwrite(replace bool) UploadArtifactStep {mut result:=value.clone();result.replace=replace;return result}
pub fn (value UploadArtifactStep) into_step() Step {
 mut step:=named_uses(&value.name,&literal_140,&literal_141,&upload_artifact_sha)
 step.input(&literal_142,string_value(&value.artifact_name));step.input(&literal_143,string_value(&value.path))
 if missing:=value.missing {text:=missing.as_str();step.input(&literal_144,string_value(&text))}
 if days:=value.days {text:=days.str();step.input(&literal_145,string_value(&text))}
 if condition:=value.condition {step.condition=condition.clone()}
 if value.replace {step.input(&literal_146,bool_value(true))}
 return step
}
pub struct DownloadArtifactStep implements IClone {pub mut: name string artifact_name_value ?string path_value ?string}
pub fn download_artifact() DownloadArtifactStep {return DownloadArtifactStep{name:'steps::download_artifact'}}
pub fn (value DownloadArtifactStep) artifact_name(name string) DownloadArtifactStep {mut result:=value.clone();result.artifact_name_value=name;return result}
pub fn (value DownloadArtifactStep) path(path &string) DownloadArtifactStep {mut result:=value.clone();result.path_value=path.clone();return result}
pub fn (value DownloadArtifactStep) into_step() Step {
 mut step:=named_uses(&value.name,&literal_147,&literal_148,&download_artifact_sha)
 if name:=value.artifact_name_value {step.input(&literal_149,string_value(&name))}
 if path:=value.path_value {step.input(&literal_150,string_value(&path))}
 return step
}
