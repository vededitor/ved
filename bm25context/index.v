module bm25context

import math
import os
import encoding.utf8

pub fn query_terms(query &Query) map[string]f64 {
 mut terms := map[string]f64{}
 add_query_terms(mut terms, &query.active_path, 3.0)
 add_query_terms(mut terms, &query.cursor_excerpt, 1.0)
 for excerpt in query.edit_history_excerpts { add_query_terms(mut terms, &excerpt, 2.0) }
 return terms
}
pub fn add_query_terms(mut terms map[string]f64, text &string, weight f64) {
 for token in tokenize(text) { terms[token] = terms[token] + weight }
}
pub fn add_term_frequencies(mut terms map[string]int, tokens []string, weight int) {
 for token in tokens { terms[token] = terms[token] + weight }
}

pub fn git_ls_files(path &string, mut disk DiskApi) ![]string {
 output := disk.run_git_ls_files(path) or { return error('failed to run git ls-files in ${*path}: ${err.msg()}') }
 if !output.succeeded { return error('git ls-files failed in ${*path} with status ${output.status}: ${output.stderr.trim(rust_whitespace)}') }
 if !utf8.validate_str(output.stdout) { return error('git ls-files output was not valid UTF-8') }
 mut paths := []string{cap: output.stdout.count('\x00') + 1}
 for item in output.stdout.split('\x00') { if item.len > 0 { paths << item.clone() } }
 return paths
}

pub fn documents_for_file(root &string, relative_path string, mut disk DiskApi) ?DocumentsForFile {
 absolute_path := os.join_path(*root, relative_path)
 metadata := disk.metadata(&absolute_path) or { return none }
 if metadata.is_symlink || !metadata.is_file || metadata.byte_len > max_file_bytes { return none }
 text := disk.read_utf8(&absolute_path) or { return none }
 if text.len == 0 || !utf8.validate_str(text) { return none }
 values := lines(&text)
 path_tokens := tokenize(&relative_path)
 mut documents := []Document{}
 for row_range in chunk_line_ranges(&values, chunk_line_count, chunk_overlap_line_count) {
  chunk_text := text_for_line_range(&text, row_range)
  mut frequencies := map[string]int{}
  add_term_frequencies(mut frequencies, tokenize(&chunk_text), 1)
  add_term_frequencies(mut frequencies, path_tokens.clone(), 2)
  mut length := 0
  for _, frequency in frequencies { length += frequency }
  if length == 0 { continue }
  documents << Document{relative_path: relative_path.clone(), row_range: row_range, term_frequencies: frequencies, len: length}
 }
 if documents.len == 0 { return none }
 return DocumentsForFile{documents: documents, byte_len: metadata.byte_len}
}

pub fn build_index(root &string, mut disk DiskApi) !Index {
 paths := git_ls_files(root, mut disk)!
 mut stats := IndexStats{candidate_file_count: paths.len}
 mut documents := []Document{}
 for path in paths {
  if file := documents_for_file(root, path.clone(), mut disk) {
   stats.indexed_file_count++
   stats.indexed_bytes += file.byte_len
   for document in file.documents {
    documents << clone_document(&document)
   }
  }
 }
 return index_with_stats(documents, stats)
}

pub fn index_from_documents(documents []Document) Index {
 return index_with_stats(documents, IndexStats{})
}
fn index_with_stats(documents []Document, initial_stats IndexStats) Index {
 mut frequencies := map[string]int{}
 mut total_length := 0
 for document in documents {
  total_length += document.len
  for term, _ in document.term_frequencies { frequencies[term] = frequencies[term] + 1 }
 }
 average := if documents.len == 0 { 0.0 } else { f64(total_length) / f64(documents.len) }
 mut stats := initial_stats
 stats.document_count = documents.len
 stats.term_count = frequencies.len
 return Index{documents:documents,document_frequencies:frequencies,average_document_len:average,stats:stats}
}
fn clone_document(document &Document) Document {
 return Document{document.relative_path.clone(), document.row_range, document.term_frequencies.clone(), document.len}
}

pub fn (index &Index) score_document(document &Document, terms &map[string]f64) f64 {
 mut score := 0.0
 for term, weight in terms {
  frequency := document.term_frequencies[term] or { continue }
  document_frequency := index.document_frequencies[term] or { 0 }
  if document_frequency == 0 { continue }
  inverse_frequency := math.log((f64(index.documents.len - document_frequency) + 0.5) / (f64(document_frequency) + 0.5) + 1.0)
  denominator := f64(frequency) + k1 * (1.0 - b + b * f64(document.len) / math.max(index.average_document_len, 1.0))
  score += *weight * inverse_frequency * f64(frequency) * (k1 + 1.0) / denominator
 }
 return score
}

fn score_before(left ScoredDocument, right ScoredDocument, index &Index) bool {
 if !math.is_nan(left.score) && !math.is_nan(right.score) && left.score != right.score { return left.score > right.score }
 left_document := &index.documents[left.document_index]
 right_document := &index.documents[right.document_index]
 if left_document.relative_path != right_document.relative_path { return path_before(&left_document.relative_path, &right_document.relative_path) }
 return left_document.row_range.start < right_document.row_range.start
}
pub fn (index &Index) search(terms &map[string]f64, root_name &string, next_order int) []Candidate {
 if index.documents.len == 0 || index.average_document_len == 0.0 { return []Candidate{} }
 mut scored := []ScoredDocument{cap: index.documents.len}
 for position, document in index.documents {
  score := index.score_document(&document, terms)
  if score > 0.0 { scored << ScoredDocument{position, score} }
 }
 // Stable insertion sort keeps Rust's tie behavior after score/path/start keys.
 for position in 1 .. scored.len {
  value := scored[position]
  mut cursor := position
  for cursor > 0 && score_before(value, scored[cursor-1], index) { scored[cursor] = scored[cursor-1]; cursor-- }
  scored[cursor] = value
 }
 mut selected := []Candidate{cap: chunk_count}
 mut counts := map[string]int{}
 for item in scored {
  document := &index.documents[item.document_index]
  count := counts[document.relative_path]
  if count >= max_chunks_per_file { continue }
  counts[document.relative_path] = count + 1
  selected << Candidate{path: '${*root_name}/${document.relative_path}', row_range: document.row_range, order: next_order + selected.len}
  if selected.len >= chunk_count { break }
 }
 return selected
}

pub fn collect_bm25_context_from_disk(query Query, next_order int, mut disk DiskApi) ![]Candidate {
 terms := query_terms(&query)
 if terms.len == 0 { return []Candidate{} }
 started := disk.monotonic_nanos()
 index := build_index(&query.worktree_abs_path, mut disk)!
 elapsed := disk.monotonic_nanos() - started
 elapsed_text := duration_debug(elapsed)
 message := 'built BM25 context index: candidate_files:${index.stats.candidate_file_count}, indexed_files:${index.stats.indexed_file_count}, indexed_bytes:${index.stats.indexed_bytes}, chunks:${index.stats.document_count}, terms:${index.stats.term_count}, latency:${elapsed_text}'
 disk.debug(&message)
 result := index.search(&terms, &query.worktree_root_name, next_order)
 selected_message := 'selected ${result.len} BM25 context chunks'
 disk.debug(&selected_message)
 return result
}

// Git returns normalized relative paths. Rust Path compares their components,
// so a/b sorts before a.c even though the raw separator byte sorts after '.'.
fn path_before(left &string, right &string) bool {
 left_parts := left.split('/')
 right_parts := right.split('/')
 for index in 0 .. int_min(left_parts.len, right_parts.len) {
  if left_parts[index] != right_parts[index] { return left_parts[index] < right_parts[index] }
 }
 return left_parts.len < right_parts.len
}
fn duration_debug(nanos u64) string {
 if nanos < 1000 { return '${nanos}ns' }
 divisor := if nanos >= 1000000000 { u64(1000000000) } else if nanos >= 1000000 { u64(1000000) } else { u64(1000) }
 width := if divisor == 1000000000 { 9 } else if divisor == 1000000 { 6 } else { 3 }
 unit := if divisor == 1000000000 { 's' } else if divisor == 1000000 { 'ms' } else { 'µs' }
 remainder := nanos % divisor
 if remainder == 0 { return '${nanos / divisor}${unit}' }
 digits := remainder.str()
 fraction := ('0'.repeat(width - digits.len) + digits).trim_right('0')
 return '${nanos / divisor}.${fraction}${unit}'
}
