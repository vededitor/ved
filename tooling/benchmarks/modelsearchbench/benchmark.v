// SPDX-License-Identifier: GPL-3.0-or-later
module modelsearchbench

import modules.search.fuzzymatcher
import modules.search.fuzzynucleo
import time

// Compile the production search without pulling in the rest of agent_ui.
// Its executor and search callback are supplied by the benchmark harness.
pub struct OptionValue implements IClone {
pub mut:
 value string
 name string
 description ?string
 group ?string
}
pub struct SearchInput {
pub:
 options int
 description_bytes int
 query_name string
 query string
}
pub fn (input &SearchInput) str() string {
 return '${input.options}-options-${input.description_bytes}-byte-descriptions-${input.query_name}'
}
pub fn inputs() []SearchInput {
 mut result := []SearchInput{}
 for options in [100,1000,10000] {
  for length in [128,1024] {
   if length == 1024 && options != 10000 { continue }
   for i, query in ['gpt','GPT 5.6 000042','openai reasoning','nonexistent-zzzzzz','high'] {
    names := ['broad','selective','combined','missing','name-ranking']
    result << SearchInput{options: options, description_bytes: length, query_name: names[i].clone(), query: query.clone()}
   }
  }
 }
 return result
}
pub fn options(input &SearchInput) []OptionValue {
 phrase := 'Flagship reasoning model for coding, analysis, and complex tasks. '
 repeated := phrase.repeat((input.description_bytes + phrase.len - 1) / phrase.len)
 description := repeated[..input.description_bytes].clone()
 mut values := []OptionValue{cap: input.options}
 for index in 0 .. input.options {
  k := index % 4
  names := ['Claude Sonnet 4','Gemini 2.5 Pro','GPT-5.6 Sol','DeepSeek V3']
  groups := ['Anthropic','Google','OpenAI','OpenRouter']
  identifiers := ['anthropic/claude-sonnet-4','google/gemini-2.5-pro','openai/gpt-5.6-sol','openrouter/deepseek-v3']
  mut option := OptionValue{value: '${identifiers[k]}/${index:06d}', name: '${names[k]} ${index:06d}', description: description.clone(), group: groups[k].clone()}
  match index {
   0 { option.name = 'High'; option.description = 'High effort with advanced reasoning for complex tasks.' }
   1 { option.name = 'Extra High'; option.description = none }
   2 { option.name = 'Reasoner'; option.description = 'High reasoning effort' }
   else {}
  }
  values << option
 }
 return values
}
pub fn candidates(index int, option &OptionValue) (fuzzymatcher.StringCandidate, fuzzymatcher.StringCandidate) {
 group := option.group or { '' }
 desc := option.description or { '' }
 return fuzzymatcher.string_candidate(index, option.name.clone()),
  fuzzymatcher.string_candidate(index, '${option.name} ${group} ${desc} ${option.value}')
}
pub fn expected_values(options &[]OptionValue, query &string) []string {
 mut names := []fuzzymatcher.StringCandidate{}
 mut metadata := []fuzzymatcher.StringCandidate{}
 for i in 0 .. options.len {
  name, meta := candidates(i, &options[i])
  names << name
  metadata << meta
 }
 mut a := fuzzynucleo.match_strings(&names, query, .ignore, true, 0)
 mut b := fuzzynucleo.match_strings(&metadata, query, .ignore, true, 0)
 a.sort_with_compare(compare_match)
 b.sort_with_compare(compare_match)
 mut result := []string{}
 mut used := map[int]bool{}
 for matched in a {
  used[matched.candidate_id] = true
  result << options[matched.candidate_id].value.clone()
 }
 for matched in b {
  if matched.candidate_id !in used { result << options[matched.candidate_id].value.clone() }
 }
 return result
}
fn compare_match(a &fuzzynucleo.StringMatch, b &fuzzynucleo.StringMatch) int {
 if a.score > b.score { return -1 }
 if a.score < b.score { return 1 }
 return a.candidate_id - b.candidate_id
}
pub interface ProductionSearch {
 search([]OptionValue, string) ![]OptionValue
}
pub const target_fps = 120
pub const sample_size = 15
pub const warm_up_time_ms = 200
pub const measurement_time_ms = 500
pub fn run_case(input &SearchInput, search &ProductionSearch) ![]i64 {
 fixtures := options(input)
 expected := expected_values(&fixtures, &input.query)
 match input.query_name {
  'missing' { assert expected.len == 0 }
  'name-ranking' { assert expected[0] == fixtures[0].value; assert expected[1] == fixtures[1].value }
  else { assert expected.len != 0 }
 }
 mut measurements := []i64{}
 for _ in 0 .. sample_size {
  owned := fixtures.clone()
  query := input.query.clone()
  mut clock := time.new_stopwatch()
  results := search.search(owned, query)!
  elapsed := clock.elapsed().nanoseconds()
  // Validate after timing, so validation does not inflate latency.
  assert results.len == expected.len, 'search dropped or duplicated options'
  for i in 0 .. results.len { assert results[i].value == expected[i], 'search reordered options' }
  measurements << elapsed
 }
 return measurements
}
