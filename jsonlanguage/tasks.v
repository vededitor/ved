module jsonlanguage

pub struct JsonTaskProvider {}
pub struct AssociatedTasks implements Owned, Drop {
 package_json bool
mut:
 files []ProjectFile
 released bool
}
pub fn (mut task AssociatedTasks) drop() {
 if task.released { return }
 task.released=true
 for task.files.len > 0 { drop_owned(task.files.pop()) }
 unsafe { task.files.free() }
}
fn (task &'a AssociatedTasks) file['a]() &'a ProjectFile { return &task.files[0] }
pub fn (_ &JsonTaskProvider) associated_tasks(buffer ?Handle,mut api TaskApi) AssociatedTasks {
 mut value := buffer or { return AssociatedTasks{} }
 defer { value.drop() }
 mut file := api.project_file(value.id()) or { return AssociatedTasks{} }
 defer { file.drop() }
 package := file.path == 'package.json' || file.path.ends_with('/package.json')
 composer := file.path == 'composer.json' || file.path.ends_with('/composer.json')
 if !package && !composer { return AssociatedTasks{} }
 return AssociatedTasks{files:[file.clone()],package_json:package}
}
pub fn (task AssociatedTasks) execute(mut api TaskApi) ?[]TaskTemplate {
 mut owner:=task
 defer { owner.drop() }
 return owner.run(mut api)
}
fn (task &AssociatedTasks) run(mut api TaskApi) ?[]TaskTemplate {
 if task.files.len == 0 { return none }
 file:=task.file()
 contents := api.load_file(file.worktree.id(),&file.path) or { return none }
 path := api.absolute_file_path(file.worktree.id(),&file.path)
 parsed := api.parse_lenient_json(&contents) or { return none }
 mut result := []TaskTemplate{}
 if task.package_json {
  if parsed.kind != .object { return none }
  package := api.package_json_data(&path,parsed)
  command := package.package_manager or { 'npm'.to_owned() }
  for key in package.scripts {
   result << TaskTemplate{label:'run ${key}',command:command.clone(),args:['run'.to_owned(),key.clone()],cwd:'$ZED_DIRNAME'.to_owned()}
  }
  result << TaskTemplate{label:'package script $ZED_CUSTOM_script'.to_owned(),command:command.clone(),args:['run'.to_owned(),'$ZED_CUSTOM_script'.to_owned()],cwd:'$ZED_DIRNAME'.to_owned(),tags:['package-script'.to_owned()]}
 } else {
  if parsed.kind != .object || 'scripts' !in parsed.properties { return none }
  scripts := parsed.properties['scripts'].clone()
  if scripts.kind != .object { return none }
  keys := scripts.properties.keys()
  for key in keys {
   result << TaskTemplate{label:'run ${key}',command:'composer'.to_owned(),args:['-d'.to_owned(),'$ZED_DIRNAME'.to_owned(),key.clone()]}
  }
  result << TaskTemplate{label:'composer script $ZED_CUSTOM_script'.to_owned(),command:'composer'.to_owned(),args:['-d'.to_owned(),'$ZED_DIRNAME'.to_owned(),'$ZED_CUSTOM_script'.to_owned()],tags:['composer-script'.to_owned()]}
 }
 return result
}
