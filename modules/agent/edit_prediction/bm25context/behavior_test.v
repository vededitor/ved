module bm25context

import math

#include "@VMODROOT/modules/agent/edit_prediction/bm25context/ownership_checks/native_counter.h"
fn C.bm25_counter_reset()
fn C.bm25_counter_release(u64)
fn C.bm25_counter_calls() int
fn C.bm25_counter_sum() u64
fn native_release_counter(id u64) { C.bm25_counter_release(id) }

struct FakeDisk {
mut:
 files map[string]string
 metadata_values map[string]FileMetadata
 output CommandOutput
 fail_command bool
 commands int
 reads int
 ticks u64
 logs []string
}
fn (mut disk FakeDisk) run_git_ls_files(_ &string) !CommandOutput {
 disk.commands++
 if disk.fail_command { return error('missing git') }
 return CommandOutput{disk.output.succeeded, disk.output.status.clone(), disk.output.stdout.clone(), disk.output.stderr.clone()}
}
fn (mut disk FakeDisk) metadata(path &string) !FileMetadata { return disk.metadata_values[*path] or { return error('missing metadata') } }
fn (mut disk FakeDisk) read_utf8(path &string) !string {
 disk.reads++
 return (disk.files[*path] or { return error('unreadable file') }).clone()
}
fn (mut disk FakeDisk) monotonic_nanos() u64 { disk.ticks += 100; return disk.ticks }
fn (mut disk FakeDisk) debug(message &string) { disk.logs << message.clone() }
fn fixture_disk() FakeDisk {
 return FakeDisk{
  output: CommandOutput{succeeded: true, stdout: 'src/network.rs\x00src/other.rs\x00'}
  files: {'/repo/src/network.rs': 'fn update_private_network_request_policy() {}\n', '/repo/src/other.rs': 'fn unrelated() {}\n'}
  metadata_values: {'/repo/src/network.rs': FileMetadata{is_file: true, byte_len: 45}, '/repo/src/other.rs': FileMetadata{is_file: true, byte_len: 19}}
 }
}

fn test_tokenize_source_identifiers_unicode_and_per_segment_deduplication() {
 text := 'PrivateNetworkRequestPolicy foo_bar config/reg_default_16M_retrieval.json'
 tokens := tokenize(&text)
 for value in ['privatenetworkrequestpolicy','private','network','request','policy','foo_bar','foo','bar','reg_default_16m_retrieval','retrieval'] { assert value in tokens }
 repeated := 'foo_foo foo_foo'
 assert tokenize(&repeated) == ['foo_foo','foo','foo_foo','foo']
 international := 'ÉcoleBerlin 東京 １２３ İΣ ΟΣ ΟΣΑ'
 result := tokenize(&international)
 assert 'écoleberlin' in result && 'école' in result && 'berlin' in result
 assert '東京' in result && '１２３' !in result
 assert 'i\u0307ς' in result && 'ος' in result && 'οσα' in result
 short := 'a 1 __ 12'
 assert tokenize(&short).len == 0
}

fn test_chunk_boundaries_empty_ranges_and_inclusive_lines() {
 text := 'a\nb\n\nc\nd\ne\nf\n\ng\nh\ni\nj\n'
 values := lines(&text)
 ranges := chunk_line_ranges(&values, 3, 1)
 assert ranges[0] == RowRange{0,3}
 assert ranges[1].start < ranges[0].end
 assert ranges.last().end == values.len
 assert chunk_line_ranges(&values, 0, 1).len == 0
 empty := ''
 assert lines(&empty).len == 0
 final_line := 'first\nlast'
 assert lines(&final_line) == ['first\n','last']
 assert text_for_line_range(&final_line, RowRange{1,9}) == 'last'
 assert text_for_line_range(&final_line, RowRange{1,0}) == ''
 tied := ['a','', 'x','', 'z']
 assert empty_line_boundary_near(&tied, 0, 2, 2) or { -1 } == 2
 unicode_lines := ['alpha','\u00a0\u3000','beta']
 assert empty_line_boundary_near(&unicode_lines, 0, 2, 1) or { -1 } == 2
 for range in chunk_line_ranges(&values, 1, 100) { assert range.end > range.start }
}

fn make_document(path string, row int, text string) Document {
 mut terms := map[string]int{}
 add_term_frequencies(mut terms, tokenize(&text), 1)
 mut length := 0
 for _, count in terms { length += count }
 return Document{path, RowRange{row,row+1},terms,length}
}
fn test_source_bm25_ranking_weights_and_owned_index_borrow() {
 index := index_from_documents([make_document('src/unrelated.rs',0,'fn unrelated'), make_document('src/network.rs',0,'fn update_private_network_request_policy')])
 mut query := map[string]f64{}
 text := 'PrivateNetworkRequestPolicy'
 add_query_terms(mut query, &text, 1)
 root := 'repo'
 candidates := index.search(&query,&root,9)
 assert candidates[0].path == 'repo/src/network.rs'
 assert candidates[0].row_range == RowRange{0,1}
 assert candidates[0].order == 9
 borrowed := index.document(1)
 assert borrowed.relative_path == 'src/network.rs'
 query_text := Query{active_path:'alpha',cursor_excerpt:'alpha',edit_history_excerpts:['alpha','beta']}
 weights := query_terms(&query_text)
 assert weights['alpha'] == 6 && weights['beta'] == 2
 solo := index_from_documents([make_document('only',0,'alpha')])
 single := {'alpha':1.0}
 assert math.abs(solo.score_document(solo.document(0),&single) - math.log(1.0 + 0.5/1.5)) < 1e-12
}

fn test_ties_file_caps_global_limit_and_nonpositive_scores() {
 mut documents := []Document{cap:20}
 for name in ['e','d','c','b','a'] { for row in [3,2,1,0] { documents << make_document(name.clone(),row,'alpha') } }
 index := index_from_documents(documents)
 query := {'alpha':1.0}
 root := 'root'
 matches := index.search(&query,&root,100)
 assert matches.len == 12
 assert matches[0].path == 'root/a' && matches[0].row_range.start == 0
 assert matches[2].path == 'root/a' && matches[2].row_range.start == 2
 assert matches[3].path == 'root/b'
 assert matches[11].order == 111
 negative := {'alpha':-1.0}
 assert index.search(&negative,&root,0).len == 0
 empty := index_from_documents([]Document{})
 assert empty.search(&query,&root,0).len == 0
}

fn test_disk_filtering_path_weighting_stats_and_git_error_paths() {
 mut disk := fixture_disk()
 disk.output = CommandOutput{succeeded:true,stdout:'src/network.rs\x00src/other.rs\x00link\x00directory\x00large\x00empty\x00invalid\x00missing\x00'}
 disk.metadata_values['/repo/link'] = FileMetadata{is_file:true,is_symlink:true,byte_len:10}
 disk.metadata_values['/repo/directory'] = FileMetadata{}
 disk.metadata_values['/repo/large'] = FileMetadata{is_file:true,byte_len:1000001}
 disk.metadata_values['/repo/empty'] = FileMetadata{is_file:true}
 disk.metadata_values['/repo/invalid'] = FileMetadata{is_file:true,byte_len:1}
 disk.files['/repo/empty'] = ''
 disk.files['/repo/invalid'] = '\xff'
 root := '/repo'
 index := build_index(&root,mut disk) or { panic(err) }
 assert index.stats.candidate_file_count == 8
 assert index.stats.indexed_file_count == 2 && index.stats.indexed_bytes == 64
 assert index.stats.document_count == 2 && index.average_document_len > 0
 assert index.document(0).term_frequencies['network'] == 3
 assert disk.reads == 4
 disk.output = CommandOutput{succeeded:false,status:'exit status: 3',stderr:'\u00a0refused\u3000'}
 if _ := git_ls_files(&root,mut disk) { assert false } else { assert err.msg().contains('exit status: 3: refused') }
 disk.output = CommandOutput{succeeded:true,stdout:'\xff'}
 if _ := git_ls_files(&root,mut disk) { assert false } else { assert err.msg() == 'git ls-files output was not valid UTF-8' }
 disk.fail_command = true
 if _ := git_ls_files(&root,mut disk) { assert false } else { assert err.msg().contains('failed to run git ls-files in /repo') }
}

struct FakeContext {
mut:
 local bool = true
 worktree_local bool = true
 has_file bool = true
 disk FakeDisk
 buffers map[u64]string
 reads []u64
 background_calls int
 last_history []string
 logs []string
 fail_background bool
}
fn (mut cx FakeContext) read_project(_ u64) ?ProjectSnapshot {
 return ProjectSnapshot{is_local:cx.local,worktrees:[WorktreeSnapshot{id:1,is_local:cx.worktree_local,absolute_path:'/repo',root_name:'repo'}]}
}
fn (mut cx FakeContext) read_buffer(id u64) ?BufferSnapshot {
 cx.reads << id
 text := cx.buffers[id] or { return none }
 if !cx.has_file { return BufferSnapshot{text:text.clone()} }
 return BufferSnapshot{text:text.clone(),file:BufferFile{worktree_id:1,path:'src/network.rs'}}
}
fn (mut cx FakeContext) background(job DiskJob) ![]Candidate {
 cx.background_calls++
 cx.last_history = job.query.edit_history_excerpts.clone()
 if cx.fail_background { return error('executor failure') }
 return job.execute(mut cx.disk)
}
fn (mut cx FakeContext) debug(message &string) { cx.logs << message.clone() }

fn test_query_expands_twenty_rows_preserves_newlines_and_limits_history() {
 mut text := ''
 for row in 0 .. 60 { text += 'line${row}\n' }
 mut cx := FakeContext{disk:fixture_disk(),buffers:{u64(1):text.clone(),u64(2):'history\n\n'}}
 project := entity(7)
 buffer := entity(1)
 mut history := []EditHistoryEntry{cap:10}
 for _ in 0 .. 10 { history << EditHistoryEntry{buffer:entity(2)} }
 query := build_query(&project,&buffer,Anchor{point:Point{row:25}},&history,mut cx) or { panic('missing query') }
 assert query.cursor_excerpt.starts_with('line5\n')
 assert query.cursor_excerpt.ends_with('line45')
 assert query.edit_history_excerpts.len == 8
 assert query.edit_history_excerpts[0] == 'history\n\n'
 assert cx.reads.len == 9
 cx.local = false
 assert build_query(&project,&buffer,Anchor{},&history,mut cx) == none
 cx.local = true; cx.worktree_local = false
 assert build_query(&project,&buffer,Anchor{},&history,mut cx) == none
 cx.worktree_local = true; cx.has_file = false
 assert build_query(&project,&buffer,Anchor{},&history,mut cx) == none
}

fn test_collection_executes_owned_background_job_logs_and_empty_query_shortcut() {
 mut cx := FakeContext{disk:fixture_disk(),buffers:{u64(1):'private network policy\n'}}
 history := []EditHistoryEntry{}
 matches := collect_bm25_context(entity(7),entity(1),Anchor{},&history,4,mut cx)
 assert matches.len > 0 && matches[0].order == 4
 assert cx.background_calls == 1 && cx.disk.commands == 1 && cx.disk.logs.len == 2
 cx.fail_background = true
 assert collect_bm25_context(entity(7),entity(1),Anchor{},&history,0,mut cx).len == 0
 assert cx.logs.last().contains('failed to collect BM25 context: executor failure')
 mut disk := fixture_disk()
 assert collect_bm25_context_from_disk(Query{},0,mut disk) or { panic(err) }.len == 0
 assert disk.commands == 0
}

fn test_entity_shared_identity_moves_and_weak_expiration() {
 mut first := entity(44)
 mut second := first.clone()
 mut weak := first.downgrade()
 assert first.strong_count() == 2 && second.id() == 44
 first.drop()
 assert second.strong_count() == 1 && second.id() == 44
 second.drop()
 assert weak.upgrade() == none
 weak.drop()
}

fn test_native_entity_drop_once_and_path_component_duration_formatting() {
 C.bm25_counter_reset()
 mut owner := unsafe { native_entity(31, native_release_counter) }
 mut retained := owner.clone()
 owner.drop()
 assert C.bm25_counter_calls() == 0
 retained.drop()
 assert C.bm25_counter_calls() == 1 && C.bm25_counter_sum() == 31
 index := index_from_documents([make_document('a.c',0,'alpha'),make_document('a/b',0,'alpha')])
 query := {'alpha':1.0}
 root := 'repo'
 assert index.search(&query,&root,0)[0].path == 'repo/a/b'
 assert duration_debug(0) == '0ns'
 assert duration_debug(1234) == '1.234µs'
 assert duration_debug(1234000) == '1.234ms'
 assert duration_debug(1000000001) == '1.000000001s'
}
