// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/project_benchmarks/src/main.rs.
module projectbenchmarks

import modules.project.projectsearchquery as search
import time

pub struct Args implements Owned {
pub mut:
	/// List of worktrees to run the search against.
	worktrees []string
	query ?string
	/// Askpass socket for SSH authentication
	askpass ?string
	/// Treat query as a regex.
	regex bool
	/// Matches have to be standalone words.
	whole_word bool
	/// Make matching case-sensitive.
	case_sensitive bool
	/// Include gitignored files in the search.
	include_ignored bool
	ssh ?string
}

pub fn parse_args(argv &[]string) !Args {
	mut args := Args{}
	mut positional := false
	mut seen := map[string]bool{}
	for i := 0; i < argv.len; i++ {
		arg := argv[i]
		if positional || !arg.starts_with('-') || arg == '-' {
			args.worktrees << arg.clone()
			continue
		}
		if arg == '--' {
			positional = true
			continue
		}
		mut option := arg.all_before('=')
		if option == '-r' { option = '--regex' }
		if option.starts_with('-q') { option = '--query' }
		if option in seen { return error('duplicate option ${option}') }
		seen[option] = true
		if option in ['--query', '--ssh', '--askpass'] {
			mut value := ''
			if arg.starts_with('-q') && arg.len > 2 && arg[2] != `=` {
				value = arg[2..].clone()
			} else if arg.contains('=') {
				value = arg.all_after_first('=').clone()
			} else {
				i++
				if i >= argv.len || (argv[i].starts_with('-') && argv[i] != '-') {
					return error('missing value for ${option}')
				}
				value = argv[i].clone()
			}
			match option {
				'--query' { args.query = value }
				'--ssh' { args.ssh = value }
				else { args.askpass = value }
			}
			continue
		}
		if arg.contains('=') { return error('unexpected value for ${option}') }
		match option {
			'--regex' { args.regex = true }
			'--case-sensitive' { args.case_sensitive = true }
			'--whole-word' { args.whole_word = true }
			'--include-ignored' { args.include_ignored = true }
			else { return error('unknown option ${option}') }
		}
	}
	return args
}

pub fn (args &Args) search_query() !search.SearchQuery {
	value := args.query or { return error('-q/--query is required') }
	options := search.QueryOptions{
		whole_word: args.whole_word
		case_sensitive: args.case_sensitive
		include_ignored: args.include_ignored
	}
	if args.regex { return search.regex(value.clone(), options) }
	return search.text(value.clone(), options)
}

pub struct BenchmarkRemoteClient {}

// The SSH host handles terminal input, encryption and one-shot delivery.
pub interface PasswordPrompt {
mut:
	prompt_and_send_encrypted(prompt &string) !
}

pub fn (_ BenchmarkRemoteClient) ask_password(prompt &string, mut sender PasswordPrompt) ! {
	eprintln('SSH asking for password: ${*prompt}')
	sender.prompt_and_send_encrypted(prompt)!
}

pub fn (_ BenchmarkRemoteClient) get_download_url() !string {
	return error('benchmark remote server URL lookup is unsupported')
}

pub fn (_ BenchmarkRemoteClient) download_server_binary_locally() !string {
	return error('benchmark remote server download is unsupported')
}

pub fn (_ BenchmarkRemoteClient) set_status(status ?string) {
	if text := status { println('SSH status: ${text}') }
}

pub enum EventKind {
	buffer
	waiting_for_scan
	searching
	limit_reached
	closed
}

pub struct SearchEvent implements Copy {
pub:
	kind EventKind
	ranges int
}

pub struct Report implements Copy {
pub:
	first_match ?time.Duration
	elapsed time.Duration
	matched_files int
	matched_chunks int
}

pub struct Worktree implements Copy {
pub:
	id int
	local bool
}

// Project hosts own the executor, clients, filesystem and result receiver.
// Start all worktree requests before joining them in input order.
pub interface Host {
mut:
	askpass(socket &string) !
	open_local(init_worktree_trust bool) !
	open_remote(target &string, delegate BenchmarkRemoteClient) !
	begin_worktree(path &string, visible bool) !
	join_worktrees(include_ignored bool) ![]Worktree
	scan_complete(tree Worktree) !
	wait(duration time.Duration)
	now() time.Duration
	start_search(query search.SearchQuery) !
	receive() !SearchEvent
	write_line(line string)
	drop_project()
	quit()
}

pub fn main_benchmark(argv &[]string, mut host Host) !Report {
	args := parse_args(argv)!
	if socket := args.askpass {
		host.askpass(&socket)!
		return Report{}
	}
	query := args.search_query()!
	defer { host.quit() }
	if target := args.ssh {
		host.write_line('Setting up SSH connection for ${target}')
		host.open_remote(&target, BenchmarkRemoteClient{})!
	} else {
		host.write_line('Setting up local project')
		host.open_local(false)!
	}
	defer { host.drop_project() }
	host.write_line('Loading worktrees')
	for path in args.worktrees { host.begin_worktree(&path, true)! }
	trees := host.join_worktrees(args.include_ignored)!
	for tree in trees {
		if tree.local {
			host.scan_complete(tree)!
		} else {
			host.wait(10 * time.second)
		}
	}
	host.write_line('Worktrees loaded')
	host.write_line('Starting a project search')
	start := host.now()
	host.start_search(query)!
	mut first := ?time.Duration(none)
	mut files := 0
	mut chunks := 0
	for {
		event := host.receive()!
		if event.kind == .closed { break }
		// Upstream records the first delivery, including progress events.
		if first == none {
			delay := host.now() - start
			first = delay
			host.write_line('First match found after ${delay}')
		}
		match event.kind {
			.buffer {
				files++
				chunks += event.ranges
			}
			.limit_reached, .closed { break }
			.waiting_for_scan, .searching { continue }
		}
	}
	elapsed := host.now() - start
	host.write_line('Finished project search after ${elapsed}. Matched ${files} files and ${chunks} excerpts')
	return Report{first, elapsed, files, chunks}
}
