#!/usr/bin/env python3
"""Record exact rank-55 provenance, production bodies, comments, and macros."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/collab_ui/src/collab_panel.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '0561ede87df79f95eac8353ac85c38fd6e213fa740b0573d29732db00d54cc05'
BLOB = '7a2dc03df1e8d0565c223782bd2a0147ce8a2627'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256
    assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == BLOB
    assert len(raw) == 164693 and len(raw.splitlines()) == 4346
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 119 and sum(not f['test_only'] for f in inv['functions']) == 118
    assert len(inv['comments']) == 27
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 4346}]
    write('collab_panel_source_inventory.json', inv)
    supplemental = [
        {'path': 'crates/zed/src/main.rs', 'blob_sha': 'b9eb541d878915ce04e6dc9f65eab77516ae276f',
         'lines': [391, 395], 'purpose': 'Production session IDs originate as Uuid::new_v4().to_string().'},
        {'path': 'crates/session/src/session.rs', 'blob_sha': '2c9d340913e4d951a55f0a66fec5d9b203ed56cc',
         'lines': [[58, 60], [117, 119]], 'purpose': 'Session/AppSession return unchanged IDs; Session::new itself accepts arbitrary strings.'},
        {'path': 'crates/workspace/src/workspace.rs', 'blob_sha': '07517c27a66c9c0045fb613804dddc4decfb06de',
         'lines': [[2057, 2057], [7818, 7820]], 'purpose': 'Workspace copies and returns the session ID.'},
        {'path': 'crates/ui/src/styles/units.rs', 'blob_sha': 'e5e22c4a4921c4299cd8d014911d88191d451e71',
         'sha256': '4e41d37c8071f55975f57b23ff7ba4f4cf0b9f9a4a987a0ce4944817e83af591',
         'lines': [[4, 4], [13, 15]], 'purpose': 'rems_from_px divides by a 16px base rem size.'},
        {'path': 'crates/gpui/src/platform/scap_screen_capture.rs', 'blob_sha': '797e19ba23f715c372d76fd349577dde16a66f6f',
         'sha256': 'b6492678395e5a9a3335fd6babaa60192dc5b971efd32f896e33fb8fbbd7e484',
         'lines': [18, 20], 'purpose': 'Screen capture enumeration returns native Rc<dyn ScreenCaptureSource> owners.'},
        {'path': 'crates/gpui/src/app/context.rs', 'blob_sha': 'aba73617e38c094b09fe21e5b9fce6f449b48bc3',
         'sha256': '66f967fb132e67ab415ee2d05f09a9a953533d185dd6e13cfef5ce1015d1d090',
         'lines': [[225, 234], [649, 656]], 'purpose': 'spawn/spawn_in pass WeakEntity<T> to asynchronous closures.'},
    ]
    for item in supplemental:
        item['commit'] = COMMIT
        item['url'] = f"https://github.com/zed-industries/zed/blob/{COMMIT}/{item['path']}"
    write('collab_panel_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'path': SOURCE,
        'rank': 55, 'rank_file': 'top 200.txt',
        'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'blob_sha': BLOB, 'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'], 'production_lines': inv['production_lines'],
        'production_bytes': inv['production_bytes'], 'production_function_entries': 118,
        'production_functions': 118, 'excluded_test_helpers': 1, 'production_comments': 27,
        'production_macros': 37, 'excluded_test_macros': 11,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'license': 'GPL-3.0-or-later',
        'license_evidence': f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/collab_ui/Cargo.toml',
        'supplemental_sources': supplemental,
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Exact comments from the pinned rank-55 production scope.',
             '// Executable V translations carry adapted explanations where useful.',
             'module collabpanel', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"collab_panel.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'marker': marker, 'text': comment['text'],
                         'v_file': 'collabpanel/source_comments.v'})
    (ROOT / 'modules/collaboration/collabpanel/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('collab_panel_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})
    found = declarations('collabpanel')
    special = {
        ('free', 'panel_row_height'): ['panel_row_height', 'panel_row_height_pixels'],
        ('free', 'init'): ['init', 'workspace_action', 'workspace_open_notes', 'execute_deferred_work', 'complete_capture_sources', 'resume_detached'],
        ('impl CollabPanel', 'new'): ['new_panel', 'filter_edited', 'name_editor_blurred', 'stores_changed', 'channel_created_or_renamed'],
        ('impl CollabPanel', 'load'): ['load', 'validate_session_id'],
        ('impl CollabPanel', 'update_entries'): ['update_entries', 'matches_for_users', 'matches_for_channels', 'add_participant', 'find_entry'],
        ('impl CollabPanel', 'confirm'): ['confirm', 'join_project', 'open_screen', 'follow'],
        ('impl CollabPanel', 'confirm_channel_edit'): ['confirm_channel_edit', 'complete_work'],
        ('impl CollabPanel', 'deploy_participant_context_menu'): ['deploy_participant_context_menu', 'show_menu', 'dismiss_menu', 'invoke_callback', 'work_error_detail'],
        ('impl CollabPanel', 'deploy_channel_context_menu'): ['deploy_channel_context_menu', 'show_menu', 'dismiss_menu', 'invoke_callback'],
        ('impl CollabPanel', 'deploy_contact_context_menu'): ['deploy_contact_context_menu', 'show_menu', 'dismiss_menu', 'invoke_callback'],
        ('impl CollabPanel', 'set_channel_visibility'): ['set_channel_visibility', 'work_error_detail'],
        ('impl CollabPanel', 'move_channel'): ['move_channel', 'work_error_detail'],
        ('impl CollabPanel', 'leave_channel'): ['leave_channel', 'complete_work'],
        ('impl CollabPanel', 'remove_channel'): ['remove_channel', 'complete_work', 'resume_detached'],
        ('impl CollabPanel', 'remove_contact'): ['remove_contact', 'resume_detached'],
        ('impl CollabPanel', 'render_signed_in'): ['render_signed_in', 'compute_indents'],
        ('impl CollabPanel', 'render_contact'): ['render_contact', 'contact_tooltip', 'invoke_callback'],
        ('impl CollabPanel', 'render_channel'): ['render_channel', 'invoke_callback'],
        ('impl CollabPanel', 'add_toast'): ['add_toast', 'complete_work'],
        ('impl CollabPanel', 'mark_notification_read'): ['mark_notification_read', 'complete_work'],
        ('impl Render for CollabPanel', 'render'): ['render_panel', 'invoke_action'],
        ('impl PartialEq for ListEntry', 'eq'): ['entries_equal'],
        ('impl Render for DraggedChannelView', 'render'): ['render_dragged_channel'],
        ('impl Render for JoinChannelTooltip', 'render'): ['render_join_channel_tooltip'],
        ('impl Focusable for CollabNotificationToast', 'focus_handle'): ['toast_focus_handle'],
        ('impl CollabNotificationToast', 'focus_collab_panel'): ['toast_focus_collab_panel'],
        ('impl CollabNotificationToast', 'respond'): ['toast_respond'],
        ('impl Render for CollabNotificationToast', 'render'): ['render_toast', 'invoke_toast_callback'],
    }
    entries = []
    for source in inv['functions']:
        entry = {key: source[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        if source['test_only']:
            entry.update(status='excluded_test', reason='Test-support helper excluded by top 200.txt.', v_symbols=[], v_files=[])
        else:
            symbols = special.get((source['rust_owner'], source['rust_name']), [source['rust_name']])
            for symbol in symbols:
                assert symbol in found, (entry, symbol)
            entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[s] for s in symbols}))
        entries.append(entry)
    masked, _ = mask_rust(raw.decode())
    macros, excluded = [], []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        enclosing = next((item for item in entries if item['source_line'] <= line <= item['end_line']), None)
        if enclosing and enclosing['status'] == 'excluded_test':
            excluded.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'excluded_test',
                             'reason': 'Inside excluded entries_as_strings helper.'})
            continue
        symbols = ['init', 'workspace_action', 'invoke_action'] if line == 62 else enclosing['v_symbols']
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated',
                       'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})})
    assert len(macros) == 37 and len(excluded) == 11
    write('collab_panel_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'collabpanel',
        'scope': 'All 118 production function bodies, 27 comments and 37 macros in the complete 4346-line file; one test-support helper and its 11 macros are excluded.',
        'production_function_bodies': 118, 'functions': entries, 'macros': macros, 'excluded_macros': excluded,
        'ownership_adaptations': {
            'Entity/Arc/Rc': 'NativeHandle retains sync.arc.Arc with one typed final-release callback; source strong closure captures remain strong.',
            'WeakEntity': 'WeakHandle retains sync.arc.Weak. Detached requests and errors continue independently of the panel; source weak callbacks reject expired entities.',
            'Task handles': 'TaskGuard cancellation is shared with TaskReceiver. Replacing tasks or dropping a panel cancels pending work; completion marks it before releasing guards.',
            'Owned captures': 'Work, Callback, MenuModel, RowModel, Toast and ScreenSources own their captured resources and strings. Consuming public boundaries have exact-diagnostic probes.',
            'Selected getters': 'ChannelSelection and ContactSelection own independent copies, avoiding unchecked returned views.',
            'ScreenCaptureSource': 'ScreenSources consumes the native source vector. The first source moves into Work.sources; unselected owners are released during completion. Asynchronous source enumeration retains only a weak room and rejects/reclaims results after its expiration.',
            'Workspace and AppState arguments': 'ChannelView::open retains the owned workspace; join helpers retain a cloned AppState while preserving the separate weak workspace capture.',
            'window.defer': 'execute_deferred_work resolves fresh sharing state at the deferred turn; explicit deferred effects preserve focus/dismiss ordering.',
            'Workspace IDs': 'Native load/serialize boundaries enforce canonical UUID session IDs or numeric DB IDs, preserving quoted Rust Debug keys within the pinned production domain.',
            'UI units': 'panel_row_height and RowModel.height use 1.625 rems; tree canvas height uses the current rem size.',
            'Compiler lowering': 'Ownership-sensitive logic uses ordinary functions and thin Clone/Drop wrappers; explicit owned collection wrappers and append helpers avoid observed lowering gaps.',
        },
        'native_boundaries': ['GPUI effects, resources, subscriptions and realization', 'fuzzy::match_strings',
                              'KeyValueStore', 'collaboration channel/user/notification stores', 'ActiveCall and room protocols',
                              'workspace navigation/settings', 'native screen capture sources'],
    })
    print('collabpanel: recorded 118 production functions, 27 comments, 37 production macros and 11 excluded test macros')


if __name__ == '__main__':
    record(Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT.parent / 'upstream-zed' / SOURCE)
