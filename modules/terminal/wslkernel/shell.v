module wslkernel

import modules.terminal.nativekernel as native

pub fn quote_posix_shell_arguments(arguments &[]string) !string {
	mut quoted:=[]string{cap:arguments.len}
	for argument in arguments { quoted<<quote_posix(argument)! }
	return quoted.join(' ')
}
pub fn quote_posix(argument &string) !string {
	mut safe:=argument.len>0
	for byte in argument.bytes() {
		if byte==0 { return error('cannot quote a shell argument containing NUL') }
		if !((byte>=`a` && byte<=`z`) || (byte>=`A` && byte<=`Z`) || (byte>=`0` && byte<=`9`) || byte in [`_`,`@`,`%`,`+`,`=`,`:`,`,`,`.`,`/`,`-`]) { safe=false }
	}
	if safe { return argument.clone() }
	return "'"+argument.replace("'","'\"'\"'")+"'"
}

pub fn kernel_command(specification &WslKernelSpecification,connection_path &string,working_directory ?string,temporary_directory string,mut host Host) !native.Command {
	if specification.kernelspec.argv.len==0 { return error('Empty argv in kernelspec ${specification.name}') }
	mut command_args:= ['-d',specification.distro.clone()]
	mut cd:=''
	if wd:=working_directory {
		command_args<<'--cd';command_args<<wd.clone()
		quoted_wd:=quote_posix(&wd)!
		cd='cd ${quoted_wd} && '
	}
	mut resolved:=[]string{}
	for argument in specification.kernelspec.argv {
		resolved<<if argument=='{connection_file}' { connection_path.clone() } else { argument.clone() }
	}
	executable:=resolved[0].clone()
	python_resolution:=executable=='python' || executable=='python3' || !executable.starts_with('/')
	mut env_assignments:=[]string{}
	if env:=specification.kernelspec.env {
		for key,value in env { assignment:='${key}=${value}';env_assignments<<quote_posix(&assignment)! }
	}
	mut shell:=''
	if python_resolution {
		rest:=resolved[1..].clone()
		quoted_arguments:=quote_posix_shell_arguments(&rest)!
		export:=if env_assignments.len==0 { '' } else { 'export '+env_assignments.clone().join(' ')+'; ' }
		shell=host.build_python_exec_shell_script(&quoted_arguments,&cd,&export)
	} else {
		quoted_arguments:=quote_posix_shell_arguments(&resolved)!
		env_prefix:=if env_assignments.len==0 { '' } else { 'env '+env_assignments.clone().join(' ')+' ' }
		shell='${cd}exec ${env_prefix}${quoted_arguments}'
	}
	command_args<<['bash','-l','-c',shell.clone()]
	return native.Command{program:'wsl',args:command_args,cwd:temporary_directory}
}
