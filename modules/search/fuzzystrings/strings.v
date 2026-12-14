// SPDX-License-Identifier: GPL-3.0-or-later
module fuzzystrings

import modules.search.fuzzymatcher
import sync.arc

pub type StringMatchCandidate = fuzzymatcher.StringCandidate

pub fn new_candidate(id int, text &string) StringMatchCandidate {
 return fuzzymatcher.string_candidate(id, text.clone())
}

pub struct StringMatch implements IClone {
pub:
 candidate_id int
 score f64
 positions []int
 string string
}
pub struct ByteRange {
pub:
 start int
 end int
}

// Gets the byte length of a UTF-8 character at a byte offset. If the
// index is out of range or not on a UTF-8 boundary, return none.
fn (m &StringMatch) char_len_at_index(ix int) ?int {
 if ix < 0 || ix >= m.string.len { return none }
 byte := m.string[ix]
 n := if byte < 128 { 1 } else if byte >= 194 && byte <= 223 { 2 } else if byte >= 224 && byte <= 239 { 3 } else if byte >= 240 && byte <= 244 { 4 } else { return none }
 if ix + n > m.string.len { return none }
 for i in ix + 1 .. ix + n {
  if m.string[i] & 192 != 128 { return none }
 }
 return n
}
pub fn (m &StringMatch) ranges() []ByteRange {
 mut ranges := []ByteRange{}
 mut i := 0
 for i < m.positions.len {
  start := m.positions[i]
  i++
  length := m.char_len_at_index(start) or {
   eprintln('Invariant violation: Index ${start} out of range or not on a utf-8 boundary in string ${m.string}')
   break
  }
  mut end := start + length
  mut invalid := false
  for i < m.positions.len && m.positions[i] == end {
   next := m.char_len_at_index(end) or {
    eprintln('Invariant violation: Index ${end} out of range or not on a utf-8 boundary in string ${m.string}')
    invalid = true
    break
   }
   end += next
   i++
  }
  if invalid { break }
  ranges << ByteRange{start:start,end:end}
 }
 return ranges
}

pub fn (m &StringMatch) cmp(other &StringMatch) int {
 if m.score < other.score { return -1 }
 if m.score > other.score { return 1 }
 if m.candidate_id < other.candidate_id { return -1 }
 if m.candidate_id > other.candidate_id { return 1 }
 return 0
}
pub fn (m &StringMatch) equals(other &StringMatch) bool { return m.cmp(other) == 0 }
fn reverse_compare(a &StringMatch,b &StringMatch) int { return b.cmp(a) }

fn make_match(candidate &fuzzymatcher.StringCandidate, score f64, positions &[]int) StringMatch {
 return StringMatch{candidate_id:candidate.id,score:score,positions:positions.clone(),string:candidate.text.clone()}
}

pub struct SegmentJob implements Owned {
pub:
 candidates []fuzzymatcher.StringCandidate
 query string
 smart_case bool
 penalize_length bool
 cancellation arc.Atomic[bool]
}

pub fn (job SegmentJob) run() []StringMatch {
 mut matcher := fuzzymatcher.from_query(&job.query,job.smart_case,job.penalize_length)
 mut results := []StringMatch{}
 empty := []rune{}
 matcher.match_candidates(&empty,&empty,&job.candidates,mut results,&job.cancellation,make_match)
 return results
}

// Native background executor owns each segment job and joins every worker.
// The atomic cancellation flag is shared, not a borrowed stack reference.
pub interface Executor {
 num_cpus() int
 run_segments([]SegmentJob) ![][]StringMatch
}

// A synchronous executor is useful for focused tests of ranking.
pub struct SerialExecutor {}
pub fn (_ &SerialExecutor) num_cpus() int { return 1 }
pub fn (_ &SerialExecutor) run_segments(jobs []SegmentJob) ![][]StringMatch {
 mut results := [][]StringMatch{}
 mut pending := jobs
 pending.reverse_in_place()
 for pending.len > 0 { results << pending.pop().run() }
 return results
}
pub fn match_strings(candidates &[]fuzzymatcher.StringCandidate,query &string,smart_case bool,penalize_length bool,max_results int,cancel_flag &arc.Atomic[bool],executor &Executor) ![]StringMatch {
 if candidates.len == 0 || max_results <= 0 { return []StringMatch{} }
 if query.len == 0 {
  mut values := []StringMatch{}
  for i in 0 .. candidates.len { values << StringMatch{candidate_id:candidates[i].id,string:candidates[i].text.clone()} }
  return values
 }
 cpus := min(max(executor.num_cpus(),1),candidates.len)
 segment_size := (candidates.len + cpus - 1) / cpus
 mut jobs := []SegmentJob{}
 for segment in 0 .. cpus {
  start := min(segment * segment_size,candidates.len)
  end := min(start + segment_size,candidates.len)
  mut copied := []fuzzymatcher.StringCandidate{}
  for i in start .. end {
   copied << fuzzymatcher.string_candidate(candidates[i].id,candidates[i].text.clone())
  }
  jobs << SegmentJob{candidates:copied,query:query.clone(),smart_case:smart_case,penalize_length:penalize_length,cancellation:cancel_flag.clone()}
 }
 mut segments := executor.run_segments(jobs)!
 if cancel_flag.load() { return []StringMatch{} }
 mut results := []StringMatch{}
 for segments.len > 0 {
  mut segment := segments.pop()
  for segment.len > 0 { results << segment.pop() }
 }
 rank_matches(mut results,max_results)
 return results
}

fn rank_matches(mut matches []StringMatch,max_results int) {
 matches.sort_with_compare(reverse_compare)
 for matches.len > max_results { drop_owned(matches.pop()) }
}
