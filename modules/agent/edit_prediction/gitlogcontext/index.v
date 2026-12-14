// SPDX-License-Identifier: GPL-3.0-or-later
module gitlogcontext

import encoding.utf8
import os
import modules.foundation.pathcore

// Goal:
// - Build an index that finds files that are frequently edited in the same git commit
// - Lookup by path and get a list of related files, sorted by most frequently edited together
//
// Path => Path => usize
//
// This is a symmetric relationship, so for a => (b, 1), also add b => (a, 1)
pub struct GitLogIndex {
mut:
    index map[string]map[string]int
}

pub fn new_index() GitLogIndex { return GitLogIndex{} }

fn (mut index GitLogIndex) increment(path &string, related &string) {
    if *path !in index.index { index.index[path.clone()] = map[string]int{} }
    index.index[*path][*related] = index.index[*path][*related] + 1
}

pub fn (mut index GitLogIndex) add_related(path string, related string) {
    index.increment(&path, &related)
    // add the reverse mapping
    index.increment(&related, &path)
}

pub struct Related {
pub:
    path string
    count int
}

fn compare_related(left &Related, right &Related) int {
    if left.count != right.count { return right.count - left.count }
    if left.path < right.path { return -1 }
    if left.path > right.path { return 1 }
    return 0
}

pub fn (index &GitLogIndex) get_related_with_counts(path &string, n int) []Related {
    counts := index.index[*path] or { return []Related{} }
    mut result := []Related{}
    for key, count in counts { result << Related{path: key.clone(), count: count} }
    result.sort_with_compare(compare_related)
    if n < result.len { result.trim(if n < 0 { 0 } else { n }) }
    return result
}

pub fn (index &GitLogIndex) get_related(path &string, n int) []string {
    related := index.get_related_with_counts(path, n)
    mut result := []string{}
    for i in 0 .. related.len { result << related[i].path.clone() }
    return result
}

pub struct CommandOutput {
pub:
    status int
    stdout []u8
    stderr []u8
}

// Missing asynchronous util::command host. Arguments are argv entries, not shell text.
pub interface GitLogHost {
mut:
    run_git(cwd &string, args &[]string) !CommandOutput
}

pub fn build_git_log_index(mut host GitLogHost, worktree_dir &string) !GitLogIndex {
    args := ['log', '-5000', '--pretty=tformat:@@COMMIT %H', '--name-only']
    output := host.run_git(worktree_dir, &args) or {
        return error('failed to run git log in ${*worktree_dir}: ${err.msg()}')
    }
    if output.status != 0 {
        return error('git log failed in ${*worktree_dir} with status ${output.status}: ${output.stderr.bytestr().trim_space()}')
    }
    if !utf8.validate(output.stdout.data, output.stdout.len) {
        return error('git log output was not valid UTF-8')
    }
    log := output.stdout.bytestr()
    return index_log(&log)
}

pub fn index_log(log &string) GitLogIndex {
    mut index := new_index()
    commits := parse_git_log(log)
    for c in 0 .. commits.len {
        for i in 0 .. commits[c].len {
            for j in i + 1 .. commits[c].len {
                index.add_related(commits[c][i].clone(), commits[c][j].clone())
            }
        }
    }
    return index
}

pub fn parse_git_log(log &string) [][]string {
    lines := log.split_into_lines()
    mut commits := [][]string{}
    mut i := 0
    for i < lines.len {
        if !lines[i].starts_with('@@COMMIT ') { i++; continue }
        i++
        // skip blank line
        if i < lines.len { i++ }
        mut files := []string{}
        for i < lines.len && !lines[i].starts_with('@@COMMIT ') {
            if lines[i].len != 0 { files << lines[i].clone() }
            i++
        }
        commits << files
    }
    return commits
}

pub fn normalize_query_path(worktree_dir &string, query_path &string) string {
    style := pathcore.local()
    if style.is_absolute(query_path) {
        buffer := pathcore.new_path(query_path.clone())
        if relative := buffer.strip_prefix(style, worktree_dir) {
            text := relative.text()
            return style.normalize_separators(&text)
        }
    }
    return style.normalize_separators(query_path)
}

pub fn print_usage(program_name &string) {
    eprintln('Usage: ${*program_name} <worktree-path> <query-path>')
}

// CLI adapter for the Rust source's standalone main/run.
pub fn run(args &[]string, mut host GitLogHost) ! {
    program_name := if args.len > 0 { os.file_name((*args)[0]) } else { 'git_log_context' }
    if args.len < 2 { print_usage(&program_name); return error('missing worktree path') }
    if args.len < 3 { print_usage(&program_name); return error('missing query path') }
    if args.len > 3 { print_usage(&program_name); return error('too many arguments') }
    query_path := normalize_query_path(&(*args)[1], &(*args)[2])
    index := build_git_log_index(mut host, &(*args)[1])!
    for item in index.get_related_with_counts(&query_path, 10) {
        println('${item.count}\t${item.path}')
    }
}

pub fn cli_main(args &[]string, mut host GitLogHost) int {
    run(args, mut host) or { eprintln(err.msg()); return 1 }
    return 0
}
