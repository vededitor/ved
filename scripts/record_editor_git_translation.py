#!/usr/bin/env python3
"""Record rank90, including the production suffix and explicit test exclusions."""
from repository_layout import repo_path
from pathlib import Path
import hashlib, json, re, sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check, check_ranked_comments_and_macros
from check_editor_git_comments import check as check_inline_comments

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/editor/src/git.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '89635c7591437138076012b4d4dba579686fec7f128a076c90ddfc74c20f85c7'
PRIMARY = {26: 'DiffHunkRenderer.render_hunk_controls', 38: 'render_hunk_as_staged', 46: 'default_render_hunk_controls', 73: 'hidden_render_hunk_controls', 91: 'hidden_unstaged_render_hunk_controls', 105: 'hidden_unstaged_render_hunk_as_staged', 206: 'drag_row_range', 218: 'stored_review_comment_new'}
HELPERS = {
 46: ['DefaultDiffHunkRenderer.render_hunk_controls', 'render_diff_hunk_controls'],
 73: ['HiddenDiffHunkRenderer.render_hunk_controls'],
 91: ['HiddenUnstagedDiffHunkRenderer.render_hunk_controls'],
 229: ['hunk_query', 'anchor_point', 'query'],
 259: ['clone_native', 'query'],
 337: ['update_uncommitted_diff_for_buffer', 'spawn_task', 'poll_uncommitted'],
 449: ['prepare_timer', 'poll_task', 'complete_task'],
 556: ['overlay_callback', 'subscribe', 'dispatch_callback', 'render_diff_review_overlay'],
 694: ['rust_trim', 'rust_whitespace', 'is_focused', 'editor_text'],
 789: ['dispatch_editor_callback', 'show_blame_hover_popover'],
 856: ['query'],
 1024: ['opacity', 'dispatch_editor_callback'],
 1280: ['key_for_comment', 'text_for_comment', 'subscribe', 'dispatch_editor_callback'],
 1365: ['remove_inline_editor', 'rust_trim'],
 1419: ['remove_inline_editor'],
 1510: ['get_permalink_to_line', 'detach', 'poll_task', 'finish_permalink', 'try_command'],
 1551: ['get_permalink_to_line', 'detach', 'poll_task', 'finish_permalink', 'try_command'],
 1587: ['save_buffers_for_ranges_if_needed', 'detach', 'poll_task'],
 1629: ['redirect_groups'],
 1650: ['group_operations', 'group_ranges', 'operate_group'],
 1682: ['redirect_groups'],
 1704: ['operate_group'],
 1732: ['redirect_groups'],
 1753: ['restore_diff_hunks'],
 1823: ['command'],
 1829: ['save_editor', 'detach'],
 1861: ['save_editor', 'detach'],
 1969: ['prepare_timer', 'poll_task', 'complete_task'],
 1986: ['prepare_timer', 'finish_show_popover', 'poll_task', 'complete_task'],
 2084: ['save_buffers_for_ranges_if_needed', 'poll_task'],
 2114: ['subscribe', 'dispatch_editor_callback'],
 2126: ['subscribe', 'dispatch_editor_callback'],
 2200: ['stage_or_unstage_diff_hunks', 'equal_anchor'],
 2426: ['overlay_callback'],
 2484: ['build_review_overlay', 'avatar_node', 'input_node', 'action_button', 'action_callback'],
 2666: ['action_callback', 'render_comment_row'],
 2733: ['avatar_node', 'input_node', 'action_button'],
 2835: ['failed_task', 'create'],
 2919: ['is_created_file', 'point_to_display', 'display_to_point'],
 3016: ['render_diff_hunk_controls_local', 'hunk_button', 'dispatch_editor_callback'],
 3222: ['poll_uncommitted', 'complete_task'],
}
OWNERSHIP = {
 26: 'Real bodyless V interface declaration. Concrete renderer methods forward through ordinary owning helpers.',
 38: 'Copy status predicate preserves the source trait default. Hidden renderer inherits this default; HiddenUnstaged overrides it.',
 229: 'Borrowed immutable native snapshot and owned anchor-range wrapper. Each range preserves duplicate iterator results, end-excerpt-first short circuit and one-row peek.',
 259: 'Consecutive buffer chunks retain diff/buffer Arc owners. Main-buffer fallback and first exact base-range match remain local, with Deleted winning the empty/empty case.',
 337: 'Renderer absence/presence controls cancellation. Reload uses a real shared cancellation ticket and strong editor/buffer captures through join completion.',
 380: 'BlameEntry retains its complete sibling-owned payload, rather than reducing author/path/revision metadata to display text.',
 449: 'Show cancellation always occurs first. Delayed hide is an owning resumable weak-editor task; immediate hide updates synchronously.',
 498: 'An ordered owning addon enumeration retains each native addon. V queries one addon at a time and stops at the first present override; only complete absence reaches the distinct project fallback.',
 512: 'The caller supplies the captured snapshot used for both hunk query and original point. Native unfold flags and center autoscroll stay distinct.',
 556: 'Prompt and subscription are real native Arc leases. Block render callback owns prompt/path and a true WeakEditor; native editor owns block registrations.',
 694: 'Focused prompt uses is_focused. Rust Unicode whitespace is trimmed locally, then the distinct Editor::clear operation preserves selection/undo semantics.',
 755: 'Stored comments independently own UTF-8 strings and complete anchors. Keys compare normalized path contents and resolved anchor points, not timestamp identity.',
 921: 'Collects all buffer edits before mutating. Only exact base0..0 plus text AnchorMin..Max is skipped; all remaining base text/ranges remain owned through edits.',
 1216: 'Stable filtering checks hunk and comment anchor validity only, faithfully preserving the implementation despite its stronger source documentation.',
 1280: 'Inline editor creation, select-all, Newline registration, focus, and subscription retention are local; blank confirmation still removes editor/subscription and clears editing.',
 1510: 'Permalink task owns native receiver and optional workspace. Errors log before a type-specific toast; successful app-update failures are ignored.',
 1587: 'Save receivers start synchronously; owning task retains ranges and weak editor, awaits save, then obtains a fresh snapshot before applying toggle.',
 1629: 'A present expired action target logs and returns; it never falls back to the source editor. Reentrant self-target mimics an entity-borrow error.',
 1650: 'Toggle prioritizes stage when unstaging is unavailable, including the neither-capability case. Explicit stage/unstage has separate capability guards.',
 1753: 'Unstaging occurs before the transaction. A retained native snapshot carries the complete source selection set including IDs, direction and goals for reselect.',
 1829: 'Editor::save and Project::save_buffers are distinct typed leaves. Editor save owns editor/project and exact format/force-format/autosave options.',
 1969: 'Timers are created on executor polling, not on task construction. Cancellation drops captures before the callback service; expired inline target is logged.',
 1986: 'Even ignore_timeout schedules a task. Existing popover only cancels hide; it retains its entry, position and keyboard grace.',
 2126: 'Static blame is retained; singleton missing/historic files suppress creation. contains_focused is distinct from prompt is_focused.',
 2169: 'Buffer-ID dedup, dirty/existing-file filtering, entity dedup and exact external HashSet iteration primitive precede Project::save_buffers.',
 2200: 'Any nonempty disjoint selection suppresses navigation. Otherwise navigation happens immediately after scheduling, before save completion.',
 2233: 'Global renderer and repository/blame owners are retained; workspace is downgraded to a real native Weak. The source helper intentionally returns None after action.',
 2484: 'Render tree owns children, prompt and callbacks. Weak editor upgrade supplies a retained snapshot; dead target still renders the prompt with source defaults.',
 2733: 'Inline-editor presence selects edit mode. Display uses raw string, not Label; its action row is the source Empty node.',
 2835: 'Explicit newest selection determines direction independently of all-selection document order; first/last excerpt and both base-point conversions remain local.',
 2919: 'Both input display endpoints use BiasLeft. Folded/start-column, empty-hunk expansion and final display-row increment remain local.',
 3016: 'UI visibility and styles remain local. Button callbacks own strong editor and focus leases; stage/restore use zero-length start ranges, next uses end and previous start.',
 3222: 'The explicit project is borrowed and the supplied buffer iterator is an owned Buffers aggregate; neither is replaced by current editor state. All eligible child tasks are constructed before join. Completion slots preserve original order across out-of-order readiness; failures flatten away. Captures release at completion even if a shared ticket survives.',
}
def write(name, data):
 (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False)+'\n')

def record(path):
 raw = path.read_bytes()
 assert hashlib.sha256(raw).hexdigest() == SHA256
 inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True, include_qualified_fns=True)
 inv['file'] = SOURCE
 inv['production_last_line'] = 3255
 assert len(inv['functions']) == 120 and sum(f['test_only'] for f in inv['functions']) == 2
 assert len(inv['comments']) == 146 and inv['production_sections'] == [{'start_line': 1, 'end_line': 3255}]
 write('editor_git_source_inventory.json', inv)
 inline_comments = check_inline_comments()
 ledger = 'editorgit/source_comments.v'
 lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Copyright Zed Industries, Inc. Original indexed comments retained verbatim.', 'module editorgit', '']
 comments = []
 for i, comment in enumerate(inv['comments'], 1):
  marker = f"git.rs:L{comment['line']}:C{i:03d}"
  lines += ['// '+marker] + ['// '+line for line in comment['text'].splitlines()] + ['']
  translated = inline_comments.get(comment['line'])
  comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': [ledger] + ([translated['v_file']] if translated else []), 'translated_comment': translated})
 (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
 write('editor_git_comment_preservation.json', {'source': SOURCE, 'comments': comments})
 found = {symbol: file for symbol, file in declarations('editorgit').items() if not file.endswith('_test.v')}
 def mapped(symbols):
  assert all(s in found for s in symbols), [s for s in symbols if s not in found]
  return {'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})}
 functions = []
 for f in inv['functions']:
  excluded = f['test_only']
  symbols = [] if excluded else [PRIMARY.get(f['source_line'], f['rust_name']), *HELPERS.get(f['source_line'], [])]
  functions.append({key: f[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']} | {'status': 'excluded_test' if excluded else 'translated', 'declaration_only': bool(f.get('declaration_only'))} | mapped(symbols))
 def owner(line):
  candidates = [f for f in functions if f['source_line'] <= line <= f['end_line']]
  assert candidates, line
  return min(candidates, key=lambda f: f['end_line']-f['source_line'])
 source = raw.decode()
 masked, _ = mask_rust(source)
 macros = []
 excluded_macros = []
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
  line = masked[:m.start()].count('\n')+1
  f = owner(line)
  item = {'source_line': line, 'rust_name': m[1]+'!', 'status': f['status']} | mapped(f['v_symbols'])
  (excluded_macros if f['status'] == 'excluded_test' else macros).append(item)
 assert len(macros) == 20 and not excluded_macros
 closures = []
 closing = set()
 for m in re.finditer(r'\|', masked):
  start = m.start()
  if start in closing or (start > 0 and masked[start-1] == '|'): continue
  before = masked[max(0, start-120):start]
  if not re.search(r'(?:\b(?:async\s+)?move\s*|[(,=:]\s*|\breturn\s*|=>\s*)$', before): continue
  end = masked.find('|', start+1)
  if end < 0 or re.search(r'[;{}]', masked[start+1:end]): continue
  closing.add(end)
  line = masked[:start].count('\n')+1
  f = owner(line)
  closures.append({'source_line': line, 'source_parameters': source[start:end+1], 'status': f['status'], 'ownership': 'Explicit cfg(test) helper; no production implementation.' if f['status'] == 'excluded_test' else OWNERSHIP.get(f['source_line'], 'Local iterator/UI closure is translated inside the mapped ordinary functions; Copy values copy, owning results clone before consumed aggregates are cleaned, and asynchronous/native captures retain their service context.')} | mapped(f['v_symbols']))
 assert len(closures) == 183 and sum(c['status'] == 'excluded_test' for c in closures) == 2
 derive_symbols = [
  ['clone_resolved_diff_hunk'], ['clone_resolved_diff_hunks'],
  ['clone_display_diff_hunk', 'equal_display_diff_hunk', 'debug_display_diff_hunk', 'debug_folded_hunk', 'debug_display_diff_hunk_options', 'debug_unfolded_hunk_pretty', 'debug_folded_hunk_pretty', 'pretty_debug_struct'],
  ['clone_inline_blame_popover_state'],
  ['clone_phantom_diff_review_indicator', 'equal_phantom_diff_review_indicator', 'debug_phantom_diff_review_indicator', 'debug_phantom_diff_review_indicator_options'],
  ['clone_diff_review_drag_state', 'debug_diff_review_drag_state', 'debug_diff_review_drag_state_options'],
  ['clone_diff_hunk_key', 'debug_diff_hunk_key', 'debug_diff_hunk_key_options'], ['clone_stored_review_comment'],
 ]
 derives = []
 for i, m in enumerate(re.finditer(r'#\[derive\(([^]]*)\)\]', masked)):
  line = masked[:m.start()].count('\n')+1
  derives.append({'source_line': line, 'rust_derive': m[1], 'status': 'translated', 'contract': 'Clone retains native Arc identity and independently owns strings/arrays. Copy types preserve complete anchor payloads. Equality checks active enum/optional payloads only. Local compact/alternate-pretty Debug composes exact Rust type/field names, nested indentation and trailing commas in source order; standard/sibling Debug uses typed native leaves.'} | mapped(derive_symbols[i]))
 assert len(derives) == 8
 write('editor_git_translation_map.json', {'source': SOURCE, 'commit': COMMIT, 'module': 'editorgit', 'functions': functions, 'macros': macros, 'excluded_macros': excluded_macros, 'closures': closures, 'derives': derives, 'async_blocks': [], 'ownership_adaptations': OWNERSHIP, 'support_symbols': mapped(sorted(found)), 'macro_contracts': {'vec!': 'Owning V array/wrapper construction; no source-side effects omitted.', 'format!': 'Local exact labels and error message templates.', 'matches!': 'Historic-file discriminator guard.', 'maybe!': 'Explicit early-error Task results preserving original diagnostics.', 'anyhow!': 'Exact source error strings returned through resumable task result.', 'log::error!': 'Exact source failure message via typed logger command.'}})
 dependencies = json.loads((ROOT/'build/editor_git/dependencies/provenance.json').read_text())
 write('editor_git_upstream.json', {'rank': 90, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}', 'sha256': SHA256, 'git_blob': 'e15d981553e0f44c1bfb899d8694502ee55eb6f7', 'bytes': len(raw), 'lines': raw.count(b'\n'), 'production_prefix_lines': 3255, 'production_prefix_bytes': len(raw), 'production_bodies': 117, 'interface_declarations': 1, 'production_entries': 118, 'production_comments': 146, 'production_macros': 20, 'closure_records': 183, 'production_closures': 181, 'excluded_test_closures': 2, 'derive_sites': 8, 'async_blocks': 0, 'excluded_helpers': 2, 'excluded_inline_test_modules': [], 'license': 'GPL-3.0-or-later', 'license_source': 'crates/editor/Cargo.toml', 'cargo_git_blob': '4aeb91daea2fa983ff38c281d55885e783920ff9', 'cargo_sha256': 'd1933150887c22c215c7e5afc2031de89a584d4673a05dee0c42acb6aa5fe0d0', 'additional_dependencies': dependencies, 'tests': 'Only cfg(test/test-support) helpers diff_review_line_range and take_all_review_comments are excluded; all suffix functions through3255 remain production. Documentary comments within helpers remain indexed.'})
 assert check('editorgit', 'editor_git_translation_map.json', 'editor_git_source_inventory.json', 118)
 assert check_ranked_comments_and_macros('editorgit', 'editor_git', 'git.rs', 146, 3255, 20)
 print('Recorded117 bodies,1 interface,146 comments,20 macros,181 production/2 excluded closures and8 derives.')

if __name__ == '__main__': record(Path(sys.argv[1]))
