// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/benchmarks/benches/markdown_renderer.rs, Zed 1ee5d079e0c70319134f3579db345be210b808bb.
module markdownrendererbench

import os
import encoding.utf8.validate
import strings
import sync.arc

pub const seed = u64(1)

// The default runner uses seeded_random. Tests can inject a scripted stream.
pub interface RandomSource {
mut:
 range(lower int, upper_exclusive int) int
 boolean() bool
 rust_file(lines int) []string
}
pub type SeededRandom = fn (u64) RandomSource
pub struct LanguageRegistry { pub: languages []string }
pub struct Markdown {
pub:
 source string
 registry arc.Arc[LanguageRegistry]
 render_metadata_blocks bool
 render_mermaid bool
 render_embedded_resources bool
}
pub struct MarkdownBenchView { pub: markdown arc.Arc[Markdown] }
pub struct Ui2MarkdownNode {
pub:
 document arc.Arc[Markdown]
 font string = 'preview'
 full_width bool = true
 full_height bool = true
 copy_button string = 'visible_on_hover'
 wrap_button string = 'visible_on_hover'
 border bool
}
pub interface Ui2BenchHost {
mut:
 install_test_settings()
 load_test_fonts()
 load_base_theme()
 render_benchmark(view Ui2MarkdownNode, group string, input_size int, samples int) !
}
pub struct MissingUi2BenchHost {}
pub fn (mut _ MissingUi2BenchHost) install_test_settings() {}
pub fn (mut _ MissingUi2BenchHost) load_test_fonts() {}
pub fn (mut _ MissingUi2BenchHost) load_base_theme() {}
pub fn (mut _ MissingUi2BenchHost) render_benchmark(_ Ui2MarkdownNode, _ string, _ int, _ int) ! {
 return error('UI2 markdown benchmark renderer is not attached')
}
pub fn init_context(mut host Ui2BenchHost) {
 host.install_test_settings()
 host.load_test_fonts()
 host.load_base_theme()
}
pub fn markdown_language_registry() arc.Arc[LanguageRegistry] {
 return arc.new(LanguageRegistry{languages: ['rust']})
}
pub fn build_markdown(source string, registry arc.Arc[LanguageRegistry]) Markdown {
 // Mermaid and embedded resources need their own focused benchmarks.
 return Markdown{source: source, registry: registry, render_metadata_blocks: true}
}
pub fn (view &MarkdownBenchView) render() Ui2MarkdownNode {
 return Ui2MarkdownNode{document: view.markdown.clone()}
}
// Match std::env::var, including an empty value and excluding invalid UTF-8.
pub fn run_benchmarks(mut host Ui2BenchHost) ! {
	huge := if value := os.getenv_opt('ZED_BENCH_HUGE') {
		validate.utf8_data(value.str, value.len)
	} else {
		false
	}
	for target_size in markdown_sizes(huge) {
		markdown_render(target_size, seeded_random, mut host)!
	}
}

pub fn markdown_render(target_size int, factory SeededRandom, mut host Ui2BenchHost) ! {
 init_context(mut host)
 source := generate_markdown(seed, target_size, factory)
 registry := markdown_language_registry()
 view := MarkdownBenchView{markdown: arc.new(build_markdown(source, registry))}
 host.render_benchmark(view.render(), 'Markdown render', target_size, 10)!
}
pub fn generate_markdown(random_seed u64, target_size int, factory SeededRandom) string {
 mut rng := factory(random_seed)
 return generate_with_random(target_size, mut rng)
}
pub fn generate_with_random(target_size int, mut rng RandomSource) string {
 mut markdown := strings.new_builder(if target_size > 0 { target_size } else { 80 })
 markdown.write_string('---\ntitle: Markdown renderer benchmark\nauthor: Zed benchmark\n---\n\n')
 for markdown.len < target_size { push_mixed_block(mut markdown, mut rng) }
 return markdown.str()
}
pub fn push_mixed_block(mut markdown strings.Builder, mut rng RandomSource) {
 match rng.range(0, 10) {
  0 { push_heading(mut markdown, mut rng) }
  1, 2 { push_paragraph(mut markdown, mut rng) }
  3 { push_list(mut markdown, mut rng) }
  4 { push_task_list(mut markdown, mut rng) }
  5 { push_table(mut markdown, mut rng) }
  6, 7 { push_code_block(mut markdown, mut rng) }
  8 { push_block_quote(mut markdown, mut rng) }
  else { push_rule(mut markdown) }
 }
}
pub fn push_heading(mut markdown strings.Builder, mut rng RandomSource) {
 level := rng.range(1, 5)
 markdown.write_string('#'.repeat(level))
 markdown.write_u8(` `)
 word_count := rng.range(3, 8)
 push_words(mut markdown, mut rng, word_count)
 markdown.write_string('\n\n')
}
pub fn push_paragraph(mut markdown strings.Builder, mut rng RandomSource) {
 sentence_count := rng.range(2, 7)
 for sentence_index in 0 .. sentence_count {
  if sentence_index > 0 { markdown.write_u8(` `) }
  push_sentence(mut markdown, mut rng)
 }
 markdown.write_string('\n\n')
}
pub fn push_sentence(mut markdown strings.Builder, mut rng RandomSource) {
 word_count := rng.range(8, 24)
 for word_index in 0 .. word_count {
  if word_index > 0 { markdown.write_u8(` `) }
  match rng.range(0, 18) {
   0 { markdown.write_string('**'); markdown.write_string(random_word(mut rng)); markdown.write_string('**') }
   1 { markdown.write_u8(`*`); markdown.write_string(random_word(mut rng)); markdown.write_u8(`*`) }
   2 { markdown.write_u8(`\``); markdown.write_string(random_identifier(mut rng)); markdown.write_u8(`\``) }
   3 { markdown.write_u8(`[`); markdown.write_string(random_word(mut rng)); markdown.write_string('](https://example.com/'); markdown.write_string(random_identifier(mut rng)); markdown.write_u8(`)`) }
   4 { markdown.write_string('https://zed.dev/'); markdown.write_string(random_identifier(mut rng)) }
   else { markdown.write_string(random_word(mut rng)) }
  }
 }
 markdown.write_u8(`.`)
}
pub fn push_list(mut markdown strings.Builder, mut rng RandomSource) {
 item_count := rng.range(3, 9)
 ordered := rng.boolean()
 for item_index in 0 .. item_count {
  if ordered { markdown.write_string('${item_index + 1}. ') } else { markdown.write_string('- ') }
  word_count := rng.range(5, 14)
  push_words(mut markdown, mut rng, word_count)
  markdown.write_u8(`\n`)
 }
 markdown.write_u8(`\n`)
}
pub fn push_task_list(mut markdown strings.Builder, mut rng RandomSource) {
 item_count := rng.range(3, 8)
 for _ in 0 .. item_count {
  markdown.write_string(if rng.boolean() { '- [x] ' } else { '- [ ] ' })
  word_count := rng.range(4, 12)
  push_words(mut markdown, mut rng, word_count)
  markdown.write_u8(`\n`)
 }
 markdown.write_u8(`\n`)
}
pub fn push_table(mut markdown strings.Builder, mut rng RandomSource) {
 column_count := rng.range(3, 7)
 row_count := rng.range(3, 9)
 for column_index in 0 .. column_count {
  if column_index == 0 { markdown.write_u8(`|`) }
  markdown.write_u8(` `)
  markdown.write_string(random_word(mut rng))
  markdown.write_string(' |')
 }
 markdown.write_u8(`\n`)
 for column_index in 0 .. column_count {
  if column_index == 0 { markdown.write_u8(`|`) }
  markdown.write_string(' --- |')
 }
 markdown.write_u8(`\n`)
 for _ in 0 .. row_count {
  for column_index in 0 .. column_count {
   if column_index == 0 { markdown.write_u8(`|`) }
   markdown.write_u8(` `)
   word_count := rng.range(2, 6)
   push_words(mut markdown, mut rng, word_count)
   markdown.write_string(' |')
  }
  markdown.write_u8(`\n`)
 }
 markdown.write_u8(`\n`)
}
pub fn push_code_block(mut markdown strings.Builder, mut rng RandomSource) {
 line_count := rng.range(24, 80)
 rust := rng.rust_file(line_count)
 markdown.write_string('```rust\n')
 markdown.write_string(rust.join('\n'))
 markdown.write_string('\n```\n\n')
}
pub fn push_block_quote(mut markdown strings.Builder, mut rng RandomSource) {
 line_count := rng.range(2, 6)
 for _ in 0 .. line_count {
  markdown.write_string('> ')
  push_sentence(mut markdown, mut rng)
  markdown.write_u8(`\n`)
 }
 markdown.write_u8(`\n`)
}
pub fn push_rule(mut markdown strings.Builder) { markdown.write_string('---\n\n') }
pub fn push_words(mut markdown strings.Builder, mut rng RandomSource, word_count int) {
 for word_index in 0 .. word_count {
  if word_index > 0 { markdown.write_u8(` `) }
  markdown.write_string(random_word(mut rng))
 }
}
const words = ['renderer', 'layout', 'markdown', 'paragraph', 'heading', 'table', 'selection', 'syntax', 'highlight', 'window', 'element', 'callback', 'benchmark', 'profile', 'latency', 'throughput', 'scroll', 'wrapping', 'theme', 'language', 'fenced', 'blockquote', 'inline', 'content']

pub fn random_word(mut rng RandomSource) string {
 return choose(mut rng, &words)
}
const identifiers = ['markdown_renderer', 'layout_cache', 'rendered_text', 'source_range', 'bench_input', 'window_state', 'code_block', 'table_row', 'link_target', 'scroll_handle', 'text_style', 'root_block']

pub fn random_identifier(mut rng RandomSource) string {
 return choose(mut rng, &identifiers)
}
pub fn choose(mut rng RandomSource, items &[]string) string {
 index := rng.range(0, items.len)
 if index < 0 || index >= items.len { return 'markdown' }
 return items[index].clone()
}
// Presence, rather than truthiness, of ZED_BENCH_HUGE adds the million-byte case.
pub fn markdown_sizes(huge_environment_variable_present bool) []int {
 mut sizes := [5000, 10000, 50000, 250000]
 if huge_environment_variable_present { sizes << 1000000 }
 return sizes
}
