module wslkernel

import modules.terminal.nativekernel as native
import json2

pub struct DiscoveryTask implements Owned { pub: distro string }

pub fn wsl_kernel_specifications(mut host Host) ![]WslKernelSpecification {
	command:=native.Command{program:'wsl',args:['-l','-q']}
	output:=host.run_command(&command) or { return []WslKernelSpecification{} }
	if !output.success { return []WslKernelSpecification{} }
	text:=distro_output(&output.stdout)
	mut tasks:=[]DiscoveryTask{}
	for line in text.split('\n') {
		distro:=rust_trim(&line)
		if distro.len>0 { tasks<<DiscoveryTask{distro:distro} }
	}
	if tasks.len==0 { return []WslKernelSpecification{} }
	return host.join_discovery(tasks)
}

pub fn (task DiscoveryTask) run(mut host Host) []WslKernelSpecification {
	defer { drop_owned(task) }
	command:=native.Command{program:'wsl',args:['-d',task.distro.clone(),'bash','-l','-c','jupyter kernelspec list --json']}
	output:=host.run_command(&command) or { message:='wsl_kernel_specifications command execution failed: ${err}';host.log(.error,&message);return []WslKernelSpecification{} }
	if !output.success { message:='wsl_kernel_specifications command failed';host.log(.error,&message);return []WslKernelSpecification{} }
	text:=utf8_lossy(&output.stdout)
	return parse_kernel_specs(&text,&task.distro) or {
		message:='wsl_kernel_specifications parse error: ${err} \nJSON: ${text}'
		host.log(.error,&message)
		return []WslKernelSpecification{}
	}
}

fn object(encoded &string) !map[string]string {
	parsed:=json2.decode[json2.Any](encoded.clone())!
	if parsed is map[string]json2.Any {
		mut fields:=map[string]string{}
		for key,value in parsed { fields[key.clone()]=value.json_str() }
		return fields
	}
	return error('expected JSON object')
}
fn required(fields &map[string]string,key string) !string { if value:=fields[key] { return value.clone() };return error('missing field `${key}`') }
fn string_value(encoded &string) !string { value:=json2.decode[json2.Any](encoded.clone())!;if value is string { return value.clone() };return error('expected string') }
fn string_array(encoded &string) ![]string {
	value:=json2.decode[json2.Any](encoded.clone())!
	if value is []json2.Any {
		mut result:=[]string{}
		for entry in value { if entry is string { result<<entry.clone() } else { return error('expected string array') } }
		return result
	}
	return error('expected array')
}
fn optional_string(fields &map[string]string,key string) ![]string {
	if raw:=fields[key] { if raw!='null' { return [string_value(&raw)!] } }
	return []string{}
}

pub fn parse_kernel_specs(text &string,distro &string) ![]WslKernelSpecification {
	root:=object(text)!
	encoded:=required(&root,'kernelspecs')!
	specs:=object(&encoded)!
	mut result:=[]WslKernelSpecification{}
	for name,encoded_spec in specs {
		entry:=object(&encoded_spec)!
		spec_text:=required(&entry,'spec')!
		fields:=object(&spec_text)!
		argv_text:=required(&fields,'argv')!
		argv:=string_array(&argv_text)!
		display_text:=required(&fields,'display_name')!
		display_name:=string_value(&display_text)!
		language_text:=required(&fields,'language')!
		language:=string_value(&language_text)!
		interrupt:=optional_string(&fields,'interrupt_mode')!
		mut env:=?map[string]string(none)
		if raw:=fields['env'] {
			if raw!='null' {
				values:=object(&raw)!
				mut decoded:=map[string]string{}
				for key,value in values { decoded[key.clone()]=string_value(&value)! }
				env=decoded.clone()
			}
		}
		mut metadata:=?map[string]JsonValue(none)
		if raw:=fields['metadata'] {
			if raw!='null' {
				values:=object(&raw)!
				mut decoded:=map[string]JsonValue{}
				for key,value in values { decoded[key.clone()]=JsonValue{encoded:value.clone()} }
				metadata=decoded.clone()
			}
		}
		result<<WslKernelSpecification{name:name.clone(),distro:distro.clone(),kernelspec:JupyterKernelspec{argv:argv,display_name:display_name,language:language,interrupt_mode:if interrupt.len>0 {interrupt[0].clone()} else {none},env:env,metadata:metadata}}
	}
	return result
}
