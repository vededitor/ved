// SPDX-License-Identifier: GPL-3.0-or-later
module predictionsynthesis

import os
import time
import modules.agent.edit_prediction.predictionanthropic
import modules.agent.edit_prediction.predictionudiff

pub struct NativeFiles {}

pub fn (_ &NativeFiles) read_text(path &string) !string { return os.read_file(*path)! }

pub fn (_ &NativeFiles) write_text(path &string, text &string) ! { os.write_file(*path, *text)! }

pub fn (_ &NativeFiles) create_directory(path &string) ! { os.mkdir_all(*path)! }

pub fn (_ &NativeFiles) is_symlink(path &string) bool { return os.is_link(*path) }

pub fn (_ &NativeFiles) remove_file(path &string) ! { os.rm(*path)! }

pub fn (_ &NativeFiles) symlink_directory(target &string, link &string) ! {
	os.symlink(*target, *link)!
}

pub fn (_ &NativeFiles) local_timestamp(milliseconds bool) string {
	now := time.now()
	return if milliseconds {
		now.custom_format('YYYY-MM-DD--HH-mm-ss.sss')
	} else {
		now.custom_format('YYYY-MM-DD--HH-mm-ss')
	}
}

pub struct MissingHost {
	NativeFiles
}

pub fn (_ &MissingHost) ensure_repo_cloned(url &string) !string {
	return error('synthesis Git clone adapter is not connected: ${*url}')
}

pub fn (_ &MissingHost) run_git(path &string, args &[]string) !string {
	_ = path.len
	_ = args.len
	return error('synthesis Git command adapter is not connected')
}

pub fn (_ &MissingHost) differ() predictionudiff.Differ {
	return predictionudiff.Differ{ callback: missing_text_diff }
}

fn missing_text_diff(old &string, new &string) []predictionudiff.TextEdit {
	_ = old.len
	_ = new.len
	panic('synthesis language::text_diff adapter is not connected')
}

pub fn (_ &MissingHost) set_total_examples(total u64) {
	_ = total
	panic('synthesis global progress adapter is not connected')
}

pub fn (_ &MissingHost) start_progress(label &string) StepProgress {
	_ = label.len
	panic('synthesis progress scope adapter is not connected')
}

pub fn (_ &MissingHost) finalize_progress() {
	panic('synthesis global progress adapter is not connected')
}

pub fn (_ &MissingHost) log(level &string, text &string) { eprintln('${*level}: ${*text}') }

pub struct MissingScheduler {}

pub fn (mut scheduler MissingScheduler) spawn(task RepoTask) RepoFuture {
	_ = task.repo_url.len
	panic('synthesis owned-task scheduler adapter is not connected')
}

pub fn (mut scheduler MissingScheduler) next_completed(futures &[]RepoFuture, mut host Host, mut llm predictionanthropic.Host) RepoCompletion {
	_ = futures.len
	_ = host
	_ = llm
	panic('synthesis readiness scheduler adapter is not connected')
}
