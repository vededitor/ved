// Zed crates/dev_container/src/command_json.rs.
module devcontainercommandjson
pub struct Command {pub: program string args []string}
pub struct Output {pub: success bool stdout string stderr string}
pub interface CommandRunner {
mut:
	run_command(command &Command) !Output
	log_error(message &string)
}
pub struct DefaultCommandRunner {}
// Native process adapter must pass literal argv and collect stdout/stderr.
pub fn (runner DefaultCommandRunner) run_command(command &Command,mut host CommandRunner) !Output {return host.run_command(command)}
pub struct Decoded[T] {pub: value ?T}
pub type Decoder[T] = fn (&string) !T
pub fn deserialize_yaml_output[T](output Output,decode Decoder[T]) !Decoded[T] {return deserialize_output(output,decode,'yaml')}
pub fn deserialize_json_output[T](output Output,decode Decoder[T]) !Decoded[T] {return deserialize_output(output,decode,'json')}
fn deserialize_output[T](output Output,decode Decoder[T],format string) !Decoded[T] {
	if !output.success {return error('Sent non-successful output; cannot deserialize. StdErr: ${output.stderr}')}
	raw:=&output.stdout
	if raw.len==0 || raw.trim_space() in ['[]','{}'] {return Decoded[T]{}}
	value:=decode(raw) or {return error('Error deserializing from raw ${format}: ${err.msg()}')}
	return Decoded[T]{value:value}
}
pub fn evaluate_json_command[T](command Command,decode Decoder[T],mut host CommandRunner) !Decoded[T] {return evaluate(command,decode,'json',mut host)}
pub fn evaluate_yaml_command[T](command Command,decode Decoder[T],mut host CommandRunner) !Decoded[T] {return evaluate(command,decode,'yaml',mut host)}
fn evaluate[T](command Command,decode Decoder[T],format string,mut host CommandRunner) !Decoded[T] {
	output:=host.run_command(&command) or {
		message:='Error running command ${command.program}: ${err.msg()}'
		host.log_error(&message)
		return error('CommandFailed: ${command.program}')
	}
	return deserialize_output(output,decode,format) or {
		message:='Error running command ${command.program}: ${err.msg()}'
		host.log_error(&message)
		return error('CommandFailed: ${command.program}')
	}
}
