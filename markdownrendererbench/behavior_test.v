// vtest vflags: -ownership
module markdownrendererbench

import strings

struct ScriptedRandom { mut: values []int at int }
fn (mut rng ScriptedRandom) range(lower int, upper int) int {
 assert upper > lower
 raw := if rng.values.len == 0 { 0 } else { rng.values[rng.at % rng.values.len] }
 rng.at++
 return lower + raw % (upper - lower)
}
fn (mut rng ScriptedRandom) boolean() bool { return rng.range(0,2)==1 }
fn (mut _ ScriptedRandom) rust_file(lines int) []string { return []string{len:lines,init:'fn sample() {}'} }
fn factory(value u64) RandomSource { return ScriptedRandom{values:[int(value),3,4,5,6,7,8,9]} }
fn test_seed_sizes_and_minimum_size() {
 assert markdown_sizes(false) == [5000,10000,50000,250000]
 assert markdown_sizes(true).last() == 1000000
 a := generate_markdown(1,5000,factory)
 b := generate_markdown(1,5000,factory)
 assert a == b
 assert a.len >= 5000
 assert a.starts_with('---\ntitle: Markdown renderer benchmark\nauthor: Zed benchmark\n---\n\n')
 assert generate_markdown(1,0,factory).ends_with('---\n\n')
}
fn test_block_shapes_and_code_fixture_length() {
 mut rng := ScriptedRandom{}
 mut text := strings.new_builder(100)
 push_heading(mut text,mut rng)
 assert text.str() == '# renderer renderer renderer\n\n'
 mut table := strings.new_builder(100)
 push_table(mut table,mut rng)
 result := table.str()
 assert result.contains('| --- | --- | --- |\n')
 assert result.split_into_lines().len == 6
 mut code := strings.new_builder(100)
 push_code_block(mut code,mut rng)
 c := code.str()
 assert c.starts_with('```rust\n') && c.ends_with('\n```\n\n')
 assert c.count('fn sample() {}') == 24
}
fn test_lists_quotes_rules_and_inline_styles() {
 mut rng := ScriptedRandom{}
 mut list := strings.new_builder(100)
 push_list(mut list,mut rng)
 assert list.str().starts_with('- renderer ')
 mut tasks := strings.new_builder(100)
 push_task_list(mut tasks,mut rng)
 assert tasks.str().count('- [ ] ') == 3
 mut quote := strings.new_builder(100)
 push_block_quote(mut quote,mut rng)
 assert quote.str().count('> ') == 2
 mut inline_rng := ScriptedRandom{values:[0,2,0,3,0,0,4,0,1,0,0,0]}
 mut sentence := strings.new_builder(100)
 push_sentence(mut sentence,mut inline_rng)
 assert sentence.str().ends_with('.')
 mut rule := strings.new_builder(10)
 push_rule(mut rule)
 assert rule.str() == '---\n\n'
}
struct BenchHost { mut: events []string }
fn (mut host BenchHost) install_test_settings() { host.events << 'settings' }
fn (mut host BenchHost) load_test_fonts() { host.events << 'fonts' }
fn (mut host BenchHost) load_base_theme() { host.events << 'theme' }
fn (mut host BenchHost) render_benchmark(view Ui2MarkdownNode, group string, input int, samples int) ! {
 assert group == 'Markdown render' && input == 5000 && samples == 10
 assert view.document.get().source.len >= input
 assert view.document.get().render_metadata_blocks
 assert !view.document.get().render_mermaid && !view.document.get().render_embedded_resources
 assert view.copy_button == 'visible_on_hover' && !view.border
 host.events << 'render'
}
fn test_ui2_benchmark_configuration() {
 mut host := BenchHost{}
 markdown_render(5000,factory,mut host)!
 assert host.events == ['settings','fonts','theme','render']
}
