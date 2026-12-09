// vtest vflags: -ownership
module zlogsink

import os
import sync.arc

fn test_format_scope_module_and_line() {
	scope := ['crate','sub','child','']
	path := 'mod.rs'
	assert SourceFmt{scope:&scope,module_path:&path,line:u32(7)}.fmt() == '[crate.sub.child:7]'
	plain := ['crate','','','']
	assert SourceFmt{scope:&plain,module_path:&path,ansi:true}.fmt() == '[\x1b[1mmod.rs\x1b[0m]'
	empty := ['','','','']
	assert SourceFmt{scope:&empty}.fmt() == '[?]'
	assert level_output_strings[int(Level.warn)] == 'WARN '
}

fn test_stdout_precedence_shared_state_and_line_filtering() {
	count := arc.new_atomic(0)
	writer_count := count.clone()
	flushes := arc.new_atomic(0)
	flush_count := flushes.clone()
	sink := new_sink(Backend{
		local_timestamp:fn () string { return '2026-12-09T00:00:00+00:00' }
		write_console:fn [writer_count] (stderr bool,text &string) ! {
			assert !stderr
			assert text.contains('[\x1b[1mmodule\x1b[0m]')
			assert !text.contains(':42]')
			writer_count.add(1)
		}
		flush_console:fn [flush_count] (stderr bool) ! { assert !stderr; flush_count.add(1) }
	})
	copy := sink.clone()
	sink.init_output_stderr()
	copy.init_output_stdout()
	scope := ['crate','','','']
	message := 'message'
	module_path := 'module'
	sink.submit(Record{scope:&scope,level:.info,message:&message,module_path:&module_path,line:u32(42)})
	copy.flush()
	assert count.load() == 1 && flushes.load() == 1
}

fn test_file_append_rotation_and_missing_rotation_path() {
	directory := os.join_path(os.temp_dir(),'zlogsink-${os.getpid()}')
	os.mkdir_all(directory) or { panic(err) }
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory,'log.txt')
	rotated := os.join_path(directory,'previous.txt')
	os.write_file(path,'hello') or { panic(err) }
	file := open_or_create_log_file(&path,&rotated,4) or { panic(err) }
	drop_owned(file)
	assert (os.read_file(path) or { panic(err) }) == ''
	assert (os.read_file(rotated) or { panic(err) }) == 'hello'
	os.write_file(path,'append') or { panic(err) }
	appended := open_or_create_log_file(&path,&rotated,100) or { panic(err) }
	drop_owned(appended)
	assert (os.read_file(path) or { panic(err) }) == 'append'
	mut truncated := rotate_log_file(&path,none) or { panic(err) }
	if truncated.files.len > 0 { drop_owned(truncated.files.pop()) }
	assert os.file_size(path) == 0
}

fn test_submission_size_threshold_and_rotation_counter_reset() {
	directory := os.join_path(os.temp_dir(),'zlogsink-submit-${os.getpid()}')
	os.mkdir_all(directory) or { panic(err) }
	defer { os.rmdir_all(directory) or {} }
	path := os.join_path(directory,'log.txt')
	rotated := os.join_path(directory,'previous.txt')
	sink := new_sink(Backend{local_timestamp:fn () string { return 'time' }})
	sink.init_output_file(&path,&rotated) or { panic(err) }
	scope := ['crate','','','']
	message := 'x'.repeat(int(sink_file_size_bytes_max))
	sink.submit(Record{scope:&scope,level:.info,message:&message})
	assert os.file_size(rotated) > sink_file_size_bytes_max
	assert os.file_size(path) == 0
	assert sink.state.get().file_size.load() == 0
	next := 'small'
	sink.submit(Record{scope:&scope,level:.error,message:&next})
	assert (os.read_file(path) or { panic(err) }) == 'time ERROR [crate] small\n'
	drop_owned(sink)
}
