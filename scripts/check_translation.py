#!/usr/bin/env python3
"""Verify the recorded production-function inventory against V declarations."""
from repository_layout import repo_path
from pathlib import Path
import json,re,sys
ROOT=Path(__file__).resolve().parent.parent

def declarations(module='acpthread'):
    found={}
    rx=re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(',re.M)
    for path in (repo_path(ROOT, module)).glob('*.v'):
        for m in rx.finditer(path.read_text()):
            # Explicit V lifetimes belong to the receiver type, not its mapped
            # source symbol: Cursor['a].next still maps to Cursor.next.
            receiver=(m[1].split('[',1)[0].split()[-1].lstrip('&') if m[1] else m[2])
            symbol=(receiver+'.' if receiver else '')+m[3]
            found[symbol]=str(path.relative_to(ROOT))
        # Bodyless Rust trait declarations map to either adapter methods or
        # V interface signatures; verify the latter as real declarations too.
        for interface in re.finditer(r'^(?:pub\s+)?interface\s+(\w+)\s*\{([^}]+)\}',path.read_text(),re.M):
            for method in re.finditer(r'^\s*(\w+)\(',interface[2],re.M):
                found[interface[1]+'.'+method[1]]=str(path.relative_to(ROOT))
    return found

def check(module, map_name, inventory_name, expected_production_count=None, label=None):
    display=label or module
    found=declarations(module)
    source_map=json.loads((repo_path(ROOT, Path("docs") / (map_name))).read_text())
    inventory=json.loads((repo_path(ROOT, Path("docs") / (inventory_name))).read_text())
    key=lambda item:(item['source_line'],item['rust_owner'],item['rust_name'])
    expected={key(item) for item in inventory['functions']}
    mapped=[key(item) for item in source_map['functions']]
    if expected != set(mapped) or len(mapped) != len(set(mapped)):
        print(f'{display}: source coverage differs from inventory; missing={expected-set(mapped)}, extra={set(mapped)-expected}')
        return False
    missing=[]
    for item in source_map['functions']:
        if item['status']=='excluded_test':continue
        for symbol in item['v_symbols']:
            if symbol.endswith('{}') or item.get('mapping_kind')=='field':continue
            if symbol not in found:missing.append(symbol)
    if missing:
        print(f'{display}: missing translated symbols:',', '.join(missing));return False
    total=sum(f['status']!='excluded_test' for f in source_map['functions'])
    excluded=sum(f['status']=='excluded_test' for f in source_map['functions'])
    if expected_production_count is not None and total != expected_production_count:
        print(f'{display}: expected {expected_production_count} production entries, found {total}')
        return False
    declarations_count=sum(f.get('declaration_only',False) and not f.get('test_only',False) for f in inventory['functions'])
    if declarations_count:
        print(f'{display}: {total-declarations_count} production function mappings and {declarations_count} interface declarations present; {excluded} test helpers excluded.')
    else:
        print(f'{display}: {total} production function mappings present; {excluded} test helpers excluded.')
    return True

def check_gitpanel_comments():
    """Every source comment must survive in the indexed V comment ledger."""
    inventory=json.loads((ROOT/'translations/inventories/gitpanel_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/git/gitpanel_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if expected != actual:
        print('gitpanel: comment ledger differs from the source inventory');return False
    for comment in ledger['comments']:
        source=(repo_path(ROOT, comment['v_file'])).read_text()
        block='// '+comment['marker']+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if block not in source:
            print('gitpanel: missing comment',comment['marker']);return False
    print(f'gitpanel: all {len(actual)} production-prefix comments preserved.')
    return True

def check_lspstore_comments():
    """Verify the fourth source's comments against its indexed V ledgers."""
    inventory=json.loads((ROOT/'translations/inventories/lsp_store_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/project/lsp_store_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if expected != actual:
        print('lspstore: comment ledger differs from the source inventory');return False
    for comment in ledger['comments']:
        block='// lsp_store.rs:'+str(comment['source_line'])+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if not any(block in (repo_path(ROOT, path)).read_text() for path in comment['v_files']):
            print('lspstore: missing comment at source line',comment['source_line']);return False
    print(f'lspstore: all {len(actual)} production-prefix comments preserved.')
    return True

def check_thread_view_comments():
    """Verify all sixth-source comments, including the preserved test ledger."""
    inventory=json.loads((ROOT/'translations/inventories/thread_view_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/agent/thread_view_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if expected != actual:
        print('thread_view: comment ledger differs from the source inventory');return False
    for comment in ledger['comments']:
        marker=comment.get('marker','thread_view.rs:'+str(comment['source_line']))
        block='// '+marker+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        files=comment.get('v_files') or [comment['v_file']]
        if not any(block in (repo_path(ROOT, path)).read_text() for path in files):
            print('thread_view: missing comment at source line',comment['source_line']);return False
    print(f'thread_view: all {len(actual)} source-prefix comments preserved.')
    return True

def check_editorelement_comments():
    """Verify all seventh-source comments using the indexed V ledger markers."""
    inventory=json.loads((ROOT/'translations/inventories/editor_element_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/editor/editor_element_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected) != 262 or expected != actual:
        print('editorelement: expected all 262 source comments in the comment ledger');return False
    if ledger['source'] != 'crates/editor/src/element.rs':
        print('editorelement: comment ledger identifies a different source');return False
    for index,comment in enumerate(ledger['comments'],start=1):
        marker=f"element.rs:L{comment['source_line']}:C{index:03d}"
        if comment['marker'] != marker:
            print('editorelement: incorrect comment marker',comment['marker']);return False
        source=(repo_path(ROOT, comment['v_file'])).read_text()
        block='// '+marker+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if block not in source:
            print('editorelement: missing comment',marker);return False
    print(f'editorelement: all {len(actual)} production-prefix comments preserved.')
    return True

def check_agent_panel_comments():
    """Verify the eighth source's preserved comments without executing tests."""
    inventory=json.loads((ROOT/'translations/inventories/agent_panel_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/agent/agent_panel_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if expected != actual:
        print('agentpanel: comment ledger differs from the source inventory');return False
    for comment in ledger['comments']:
        block='// agent_panel.rs:'+str(comment['source_line'])+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if not any(block in (repo_path(ROOT, path)).read_text() for path in comment['v_files']):
            print('agentpanel: missing comment at source line',comment['source_line']);return False
    print(f'agentpanel: all {len(actual)} source-prefix comments preserved.')
    return True

def check_page_data_comments():
    """Verify the tenth source's comments and its local concatenation macro."""
    inventory=json.loads((ROOT/'translations/inventories/page_data_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/settings/page_data_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected) != 24 or expected != actual:
        print('settingspage: comment ledger differs from source inventory');return False
    for comment in ledger['comments']:
        block='// page_data.rs:'+str(comment['source_line'])+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if not any(block in (repo_path(ROOT, path)).read_text() for path in comment['v_files']):
            print('settingspage: missing comment at source line',comment['source_line']);return False
    mapping=json.loads((ROOT/'translations/mappings/shared/page_data_translation_map.json').read_text())
    found=declarations('settingspage')
    if not all(symbol in found for macro in mapping['macros'] for symbol in macro['v_symbols']):
        print('settingspage: missing translated macro');return False
    print('settingspage: all 24 production-prefix comments and concatenation macro preserved.')
    return True

def check_gitstore_comments():
    """The ninth source has production code after its inline test module."""
    inventory=json.loads((ROOT/'translations/inventories/git_store_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/project/git_store_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected)!=304 or expected!=actual:
        print('gitstore: expected all 304 production comments');return False
    suffix={'compute_snapshot','status_from_proto','status_to_proto','unmerged_status_to_proto','tracked_status_to_proto'}
    actual_suffix={f['rust_name'] for f in inventory['functions'] if f['source_line']>13863 and not f['test_only']}
    if suffix!=actual_suffix:
        print('gitstore: production functions after the inline test module are missing');return False
    for index,comment in enumerate(ledger['comments'],start=1):
        marker=f"git_store.rs:L{comment['source_line']}:C{index:03d}"
        block='// '+marker+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if comment['marker']!=marker or block not in (repo_path(ROOT, comment['v_file'])).read_text():
            print('gitstore: missing comment',marker);return False
    print('gitstore: all 304 production comments preserved, including the production suffix.')
    return True

def check_editor_comments():
    inventory=json.loads((ROOT/'translations/inventories/editor_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/editor/editor_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if expected != actual:
        print('editorcore: comment ledger differs from the source inventory');return False
    for comment in ledger['comments']:
        block='// editor.rs:'+str(comment['source_line'])+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if not any(block in (repo_path(ROOT, path)).read_text() for path in comment['v_files']):
            print('editorcore: missing comment at source line',comment['source_line']);return False
    print('editorcore: all 349 source comments preserved.')
    return True

def check_outlinepanel_comments():
    """Verify every eleventh-source comment and the action registration macro."""
    inventory=json.loads((ROOT/'translations/inventories/outline_panel_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/editor/outline_panel_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected)!=31 or expected!=actual:
        print('outlinepanel: expected all 31 production comments');return False
    if ledger['source']!='crates/outline_panel/src/outline_panel.rs':
        print('outlinepanel: comment ledger identifies a different source');return False
    for index,comment in enumerate(ledger['comments'],start=1):
        marker=f"outline_panel.rs:L{comment['source_line']}:C{index:03d}"
        block='// '+marker+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if comment['marker']!=marker or block not in (repo_path(ROOT, comment['v_file'])).read_text():
            print('outlinepanel: missing comment',marker);return False
    mapping=json.loads((ROOT/'translations/mappings/editor/outline_panel_translation_map.json').read_text())
    macros=mapping.get('macros',[])
    if len(macros)!=1 or macros[0]['rust_name']!='actions!' or macros[0]['source_line']!=65 or macros[0]['action_count']!=18:
        print('outlinepanel: expected the source action-registration macro');return False
    found=declarations('outlinepanel')
    if not all(symbol in found for macro in macros for symbol in macro['v_symbols']):
        print('outlinepanel: missing translated action-registration macro');return False
    print('outlinepanel: all 31 production comments and the 18-action macro preserved.')
    return True

def check_gpuiwindow_comments():
    """Include every rank-13 comment and explicitly exclude the const test helper."""
    inventory=json.loads((ROOT/'translations/inventories/window_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/gpui/window_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected)!=1124 or expected!=actual:
        print('gpuiwindow: expected all 1,124 production-prefix comments');return False
    if not inventory.get('includes_const_functions'):
        print('gpuiwindow: const test-support helpers must be inventoried');return False
    helpers=[f for f in inventory['functions'] if f['test_only']]
    if len(helpers)!=15 or not any(f['rust_name']=='placeholder' and f['rust_owner']=='impl HitboxId' for f in helpers):
        print('gpuiwindow: expected all 15 excluded test/test-support helpers');return False
    source=(ROOT/'modules/gpui/gpuiwindow/source_comments.v').read_text()
    for index,comment in enumerate(ledger['comments'],start=1):
        marker=f"window.rs:L{comment['source_line']}:C{index:04d}"
        block='// '+marker+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if comment['marker']!=marker or block not in source:
            print('gpuiwindow: missing comment',marker);return False
    print('gpuiwindow: all 1,124 production-prefix comments preserved.')
    return True

def check_native_agent_comments():
    """Include both production sections around the rank-14 inline test module."""
    inventory=json.loads((ROOT/'translations/inventories/native_agent_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/agent/native_agent_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected)!=342 or expected!=actual:
        print('nativeagent: expected all 342 production comments');return False
    suffix={f['rust_name'] for f in inventory['functions'] if f['source_line']>10956}
    if suffix!={'mcp_message_content_to_acp_content_block','mcp_annotations_to_acp'}:
        print('nativeagent: missing production functions after the inline test module');return False
    for comment in ledger['comments']:
        block='// agent.rs:'+str(comment['source_line'])+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if not any(block in (repo_path(ROOT, path)).read_text() for path in comment['v_files']):
            print('nativeagent: missing comment at source line',comment['source_line']);return False
    print('nativeagent: all 342 production comments preserved, including the production suffix.')
    return True

def check_devcontainer_comments():
    """Check rank-16 source/comment records without executing its inline tests."""
    inventory=json.loads((ROOT/'translations/inventories/devcontainer_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/project/devcontainer_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected)!=158 or expected!=actual:
        print('devcontainer: expected all 158 production comments');return False
    if inventory['production_sections']!=[{'start_line':1,'end_line':3438}]:
        print('devcontainer: incorrect production boundary');return False
    for comment in ledger['comments']:
        block='// devcontainer_manifest.rs:'+str(comment['source_line'])+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if not any(block in (repo_path(ROOT, path)).read_text() for path in comment['v_files']):
            print('devcontainer: missing comment at source line',comment['source_line']);return False
    print('devcontainer: all 158 production comments preserved; inline tests excluded.')
    return True

def check_acpv1_comments():
    """The rank-15 handler suffix follows both test_support and tests modules."""
    inventory=json.loads((ROOT/'translations/inventories/acpv1_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/agent/acpv1_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected)!=55 or expected!=actual:
        print('acpv1: expected all 55 source comments');return False
    if inventory['production_sections']!=[{'start_line':1,'end_line':1913},{'start_line':2543,'end_line':2543},{'start_line':10189,'end_line':10973}]:
        print('acpv1: incorrect production sections around inline test modules');return False
    helpers=[f['rust_name'] for f in inventory['functions'] if f['test_only']]
    if helpers!=['new_for_test']:
        print('acpv1: expected one excluded test-only constructor');return False
    source=(ROOT/'modules/agent/acp/acpv1/source_comments.v').read_text()
    for index,comment in enumerate(ledger['comments'],start=1):
        marker=f"acp/v1.rs:L{comment['source_line']}:C{index:03d}"
        block='// '+marker+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if comment['marker']!=marker or block not in source:
            print('acpv1: missing comment',marker);return False
    print('acpv1: all 55 comments preserved, including the production suffix.')
    return True

def check_zed_app_comments_and_actions():
    inventory=json.loads((ROOT/'translations/inventories/zed_app_source_inventory.json').read_text())
    ledger=json.loads((ROOT/'translations/mappings/application/zed_app_comment_preservation.json').read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected)!=89 or expected!=actual:
        print('zedapp: expected all 89 production comments');return False
    if inventory['production_sections']!=[{'start_line':1,'end_line':2884}]:
        print('zedapp: incorrect production boundary');return False
    for comment in ledger['comments']:
        block='// zed.rs:'+str(comment['source_line'])+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if not any(block in (repo_path(ROOT, path)).read_text() for path in comment['v_files']):
            print('zedapp: missing comment at source line',comment['source_line']);return False
    mapping=json.loads((ROOT/'translations/mappings/application/zed_app_translation_map.json').read_text())
    if [m['action_count'] for m in mapping['macros']]!=[13,3,1]:
        print('zedapp: expected 17 action declarations in three macros');return False
    found=declarations('zedapp')
    if not all(symbol in found for macro in mapping['macros'] for symbol in macro['v_symbols']):
        print('zedapp: missing action definition functions');return False
    action_source=(ROOT/'modules/application/zedapp/actions_definitions.v').read_text()
    names=re.findall(r"name:\s*'([^']+)'",action_source)
    expected_names=[action['name'] for macro in mapping['macros'] for action in macro['actions']]
    if names!=expected_names:
        print('zedapp: action type names differ from source macros');return False
    print('zedapp: all 89 production comments and 17 action declarations preserved.')
    return True

def check_ranked_comments_and_macros(module, prefix, source_name, comment_count, last_line, minimum_macros=0, production_sections=None):
    """Check the next parallel ports' exact source ledgers without running tests."""
    inventory=json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_source_inventory.json'))).read_text())
    ledger=json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_comment_preservation.json'))).read_text())
    mapping=json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_translation_map.json'))).read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected)!=comment_count or expected!=actual:
        print(f'{module}: expected all {comment_count} source comments in order');return False
    expected_sections=production_sections if production_sections is not None else [{'start_line':1,'end_line':last_line}]
    if inventory['production_sections']!=expected_sections:
        print(f'{module}: incorrect production boundary');return False
    for comment in ledger['comments']:
        marker=comment.get('marker',f"{source_name}:{comment['source_line']}")
        files=comment.get('v_files') or [comment['v_file']]
        block='// '+marker+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if not any(block in (repo_path(ROOT, path)).read_text() for path in files):
            print(f'{module}: missing preserved comment {marker}');return False
    source_by_line={f['source_line']:f for f in inventory['functions']}
    for item in mapping['functions']:
        original=source_by_line[item['source_line']]
        if bool(original.get('test_only'))!=(item['status']=='excluded_test'):
            print(f"{module}: incorrect test exclusion at {item['source_line']}");return False
        if item['status']!='excluded_test' and not item.get('v_symbols'):
            print(f"{module}: production function lacks a V mapping at {item['source_line']}");return False
    macros=mapping.get('macros',[])
    # A complete source-site ledger also records macros in excluded test-only
    # helpers. They must not be mistaken for production implementations, and
    # an exclusion is valid only inside a source-inventoried test helper.
    excluded_macros=[macro for macro in macros if macro.get('status')=='excluded_test']
    for macro in excluded_macros:
        line=macro.get('source_line',0)
        if macro.get('v_symbols') or not any(
            function.get('test_only') and function['source_line']<=line<=function['end_line']
            for function in inventory['functions']
        ):
            print(f'{module}: invalid test-only macro exclusion at {line}');return False
    macros=[macro for macro in macros if macro.get('status')!='excluded_test']
    found=declarations(module)
    if len(macros)<minimum_macros or any(not macro.get('v_symbols') for macro in macros):
        print(f'{module}: missing production macro mappings');return False
    if any(symbol not in found for macro in macros for symbol in macro['v_symbols']):
        print(f'{module}: missing translated macro symbols');return False
    print(f'{module}: all {comment_count} source comments, test exclusions and {len(macros)} macro mappings preserved.')
    return True

def check_parallel_port_comments(module, prefix, expected_comments, production_end, excluded_helpers):
    """Audit pinned ranks 17, 19 and 21 independently of their regeneration scripts."""
    inventory=json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_source_inventory.json'))).read_text())
    ledger=json.loads((repo_path(ROOT, Path("docs") / (f'{prefix}_comment_preservation.json'))).read_text())
    expected=[(c['line'],c['text']) for c in inventory['comments']]
    actual=[(c['source_line'],c['text']) for c in ledger['comments']]
    if len(expected)!=expected_comments or expected!=actual:
        print(f'{module}: expected all {expected_comments} source comments');return False
    if inventory['production_sections']!=[{'start_line':1,'end_line':production_end}]:
        print(f'{module}: incorrect production boundary');return False
    if sum(bool(f['test_only']) for f in inventory['functions'])!=excluded_helpers:
        print(f'{module}: incorrect test/test-support exclusions');return False
    for comment in ledger['comments']:
        marker=comment.get('marker')
        files=comment.get('v_files') or [comment.get('v_file')]
        if not marker or not all(files):
            print(f'{module}: comment lacks a destination marker');return False
        block='// '+marker+'\n'+'\n'.join('// '+line for line in comment['text'].splitlines())
        if not any(block in (repo_path(ROOT, path)).read_text() for path in files):
            print(f'{module}: missing comment {marker}');return False
    print(f'{module}: all {expected_comments} source comments preserved; inline tests excluded.')
    return True

if __name__=='__main__':
    results=[
        check('acpthread','translation_map.json','source_inventory.json'),
        check('conversation','conversation_translation_map.json','conversation_source_inventory.json'),
        check('workspace','workspace_translation_map.json','workspace_source_inventory.json'),
        check('lspstore','lsp_store_translation_map.json','lsp_store_source_inventory.json'),
        check_lspstore_comments(),
        check('gitpanel','gitpanel_translation_map.json','gitpanel_source_inventory.json'),
        check_gitpanel_comments(),
        check('conversation','thread_view_translation_map.json','thread_view_source_inventory.json',label='thread_view'),
        check_thread_view_comments(),
        check('agentpanel','agent_panel_translation_map.json','agent_panel_source_inventory.json'),
        check_agent_panel_comments(),
        check('editorelement','editor_element_translation_map.json','editor_element_source_inventory.json',expected_production_count=168),
        check_editorelement_comments(),
        check('settingspage','page_data_translation_map.json','page_data_source_inventory.json',expected_production_count=124),
        check_page_data_comments(),
        check('gitstore','git_store_translation_map.json','git_store_source_inventory.json',expected_production_count=386),
        check_gitstore_comments(),
        check('outlinepanel','outline_panel_translation_map.json','outline_panel_source_inventory.json',expected_production_count=143),
        check_outlinepanel_comments(),
        check('editorcore','editor_translation_map.json','editor_source_inventory.json',expected_production_count=517),
        check_editor_comments(),
        check('gpuiwindow','window_translation_map.json','window_source_inventory.json',expected_production_count=433),
        check_gpuiwindow_comments(),
        check('nativeagent','native_agent_translation_map.json','native_agent_source_inventory.json',expected_production_count=145),
        check_native_agent_comments(),
        check('acpv1','acpv1_translation_map.json','acpv1_source_inventory.json',expected_production_count=93),
        check_acpv1_comments(),
        check('devcontainer','devcontainer_translation_map.json','devcontainer_source_inventory.json',expected_production_count=80),
        check_devcontainer_comments(),
        check('zedapp','zed_app_translation_map.json','zed_app_source_inventory.json',expected_production_count=59),
        check_zed_app_comments_and_actions(),
        check('workspacepane','workspace_pane_translation_map.json','workspace_pane_source_inventory.json',expected_production_count=165),
        check_ranked_comments_and_macros('workspacepane','workspace_pane','pane.rs',148,5112,minimum_macros=2),
        check('acpv2','acpv2_translation_map.json','acpv2_source_inventory.json',expected_production_count=84),
        check_ranked_comments_and_macros('acpv2','acpv2','v2.rs',30,2118),
        check('gitgraph','git_graph_translation_map.json','git_graph_source_inventory.json',expected_production_count=151),
        check_ranked_comments_and_macros('gitgraph','git_graph','git_graph.rs',109,5439,minimum_macros=1),
        check('agentthread','agent_thread_translation_map.json','agent_thread_source_inventory.json',expected_production_count=291),
        check_parallel_port_comments('agentthread','agent_thread',569,7345,18),
        check('markdownview','markdown_translation_map.json','markdown_source_inventory.json',expected_production_count=210),
        check_parallel_port_comments('markdownview','markdown',176,5422,3),
        check('projectsearch','project_search_translation_map.json','project_search_source_inventory.json',expected_production_count=127),
        check_parallel_port_comments('projectsearch','project_search',63,3547,2),
        check('projectpanel','project_panel_translation_map.json','project_panel_source_inventory.json',expected_production_count=198),
        check_ranked_comments_and_macros('projectpanel','project_panel','project_panel.rs',249,8461,minimum_macros=1),
        check('sidebar','sidebar_translation_map.json','sidebar_source_inventory.json',expected_production_count=204),
        check_ranked_comments_and_macros('sidebar','sidebar','sidebar.rs',260,8692,minimum_macros=2),
        check('multibuffer','multi_buffer_translation_map.json','multi_buffer_source_inventory.json',expected_production_count=421),
        check_ranked_comments_and_macros('multibuffer','multi_buffer','multi_buffer.rs',187,8564),
        check('worktree','worktree_translation_map.json','worktree_source_inventory.json',expected_production_count=304),
        check_ranked_comments_and_macros('worktree','worktree','worktree.rs',450,7915),
        check('settingsui','settings_ui_translation_map.json','settings_ui_source_inventory.json',expected_production_count=144),
        check_ranked_comments_and_macros('settingsui','settings_ui','settings_ui.rs',189,5448,minimum_macros=2,production_sections=[{'start_line':1,'end_line':5448},{'start_line':7796,'end_line':7796}]),
        check('workspacepersistence','workspace_persistence_translation_map.json','workspace_persistence_source_inventory.json',expected_production_count=92),
        check_ranked_comments_and_macros('workspacepersistence','workspace_persistence','persistence.rs',97,3044,minimum_macros=90),
        check('bedrock','bedrock_translation_map.json','bedrock_source_inventory.json',expected_production_count=101),
        check_ranked_comments_and_macros('bedrock','bedrock','bedrock.rs',190,3620),
        check('zetaprompt','zeta_prompt_translation_map.json','zeta_prompt_source_inventory.json',expected_production_count=104),
        check_ranked_comments_and_macros('zetaprompt','zeta_prompt','zeta_prompt.rs',284,5521,production_sections=[{'start_line':1,'end_line':3149},{'start_line':4038,'end_line':4663},{'start_line':5316,'end_line':5521}]),
        check('blockmap','block_map_translation_map.json','block_map_source_inventory.json',expected_production_count=97),
        check_ranked_comments_and_macros('blockmap','block_map','block_map.rs',83,2948,minimum_macros=1),
        check('languagebuffer','language_buffer_translation_map.json','language_buffer_source_inventory.json',expected_production_count=263),
        check_ranked_comments_and_macros('languagebuffer','language_buffer','buffer.rs',535,6237),
        check('lspcommand','lsp_command_translation_map.json','lsp_command_source_inventory.json',expected_production_count=328),
        check_ranked_comments_and_macros('lspcommand','lsp_command','lsp_command.rs',40,6376),
        check('editorsplit','editor_split_translation_map.json','editor_split_source_inventory.json',expected_production_count=79),
        check_ranked_comments_and_macros('editorsplit','editor_split','split.rs',40,2350),
        check('buffersearch','buffer_search_translation_map.json','buffer_search_source_inventory.json',expected_production_count=71),
        check_ranked_comments_and_macros('buffersearch','buffer_search','buffer_search.rs',24,1914),
        check('displaymap','display_map_translation_map.json','display_map_source_inventory.json',expected_production_count=147),
        check_ranked_comments_and_macros('displaymap','display_map','display_map.rs',159,2772,minimum_macros=10),
        check('vimmotion','vim_motion_translation_map.json','vim_motion_source_inventory.json',expected_production_count=72),
        check_ranked_comments_and_macros('vimmotion','vim_motion','motion.rs',149,3398,minimum_macros=8),
        check('markdownpreview','markdown_preview_translation_map.json','markdown_preview_source_inventory.json',expected_production_count=97),
        check_ranked_comments_and_macros('markdownpreview','markdown_preview','markdown_preview_view.rs',38,2357,minimum_macros=17),
        check('openaicompletion','open_ai_completion_translation_map.json','open_ai_completion_source_inventory.json',expected_production_count=37),
        check_ranked_comments_and_macros('openaicompletion','open_ai_completion','completion.rs',29,1547),
        check('hoverpopover','hover_popover_translation_map.json','hover_popover_source_inventory.json',expected_production_count=43),
        check_ranked_comments_and_macros('hoverpopover','hover_popover','hover_popover.rs',35,1837,minimum_macros=13),
        check('vimhelix','vim_helix_translation_map.json','vim_helix_source_inventory.json',expected_production_count=50),
        check_ranked_comments_and_macros('vimhelix','vim_helix','helix.rs',117,1936,minimum_macros=4),
        check('keymapeditor','keymap_editor_translation_map.json','keymap_editor_source_inventory.json',expected_production_count=146),
        check_ranked_comments_and_macros('keymapeditor','keymap_editor','keymap_editor.rs',57,4054,minimum_macros=61),
        check('macoswindow','macos_window_translation_map.json','macos_window_source_inventory.json',expected_production_count=206),
        check_ranked_comments_and_macros('macoswindow','macos_window','window.rs',289,4337,minimum_macros=428),
        check('migrator','migrator_translation_map.json','migrator_source_inventory.json',expected_production_count=4),
        check_ranked_comments_and_macros('migrator','migrator','migrator.rs',19,390,minimum_macros=31),
        check('threadmetadatastore','thread_metadata_store_translation_map.json','thread_metadata_store_source_inventory.json',expected_production_count=78),
        check_ranked_comments_and_macros('threadmetadatastore','thread_metadata_store','thread_metadata_store.rs',144,1865,minimum_macros=20),
        check('collabpanel','collab_panel_translation_map.json','collab_panel_source_inventory.json',expected_production_count=118),
        check_ranked_comments_and_macros('collabpanel','collab_panel','collab_panel.rs',27,4346,minimum_macros=37),
        check('bufferdiff','buffer_diff_translation_map.json','buffer_diff_source_inventory.json',expected_production_count=89),
        check_ranked_comments_and_macros('bufferdiff','buffer_diff','buffer_diff.rs',105,2455,minimum_macros=23),
        check('contextmenu','context_menu_translation_map.json','context_menu_source_inventory.json',expected_production_count=93),
        check_ranked_comments_and_macros('contextmenu','context_menu','context_menu.rs',67,2546,minimum_macros=14),
        check('gpuilist','gpui_list_translation_map.json','gpui_list_source_inventory.json',expected_production_count=75),
        check_ranked_comments_and_macros('gpuilist','gpui_list','list.rs',184,1747,minimum_macros=7),
        check('gpuiapp','gpui_app_translation_map.json','gpui_app_source_inventory.json',expected_production_count=266),
        check_ranked_comments_and_macros('gpuiapp','gpui_app','app.rs',585,3836,minimum_macros=43),
        check('collabrpc','collab_rpc_translation_map.json','collab_rpc_source_inventory.json',expected_production_count=136),
        check_ranked_comments_and_macros('collabrpc','collab_rpc','rpc.rs',112,4256,minimum_macros=80),
        check('gpuiplatform','gpui_platform_translation_map.json','gpui_platform_source_inventory.json',expected_production_count=397),
        check_ranked_comments_and_macros('gpuiplatform','gpui_platform','platform.rs',897,3920,minimum_macros=21,production_sections=[{'start_line':1,'end_line':3687},{'start_line':3757,'end_line':3757},{'start_line':3875,'end_line':3875},{'start_line':3920,'end_line':3920}]),
        check('zedfs','fs_translation_map.json','fs_source_inventory.json',expected_production_count=127),
        check_ranked_comments_and_macros('zedfs','fs','fs.rs',212,4037,minimum_macros=43),
        check('terminaltool','terminal_tool_translation_map.json','terminal_tool_source_inventory.json',expected_production_count=23),
        check_ranked_comments_and_macros('terminaltool','terminal_tool','terminal_tool.rs',206,1108,minimum_macros=32),
        check('pythonlang','python_translation_map.json','python_source_inventory.json',expected_production_count=108),
        check_ranked_comments_and_macros('pythonlang','python','python.rs',77,3023,minimum_macros=137),
        check('vimobject','vim_object_translation_map.json','vim_object_source_inventory.json',expected_production_count=44),
        check_ranked_comments_and_macros('vimobject','vim_object','object.rs',100,1944,minimum_macros=19),
        check('editprediction','edit_prediction_translation_map.json','edit_prediction_source_inventory.json',expected_production_count=100),
        check_ranked_comments_and_macros('editprediction','edit_prediction','edit_prediction.rs',66,3640,minimum_macros=39),
        check('terminalview','terminal_view_translation_map.json','terminal_view_source_inventory.json',expected_production_count=107),
        check_ranked_comments_and_macros('terminalview','terminal_view','terminal_view.rs',84,2302,minimum_macros=19),
        check('utilpaths','util_paths_translation_map.json','util_paths_source_inventory.json',expected_production_count=74),
        check_ranked_comments_and_macros('utilpaths','util_paths','paths.rs',294,1604,minimum_macros=25),
        check('vimcommand','vim_command_translation_map.json','vim_command_source_inventory.json',expected_production_count=43),
        check_ranked_comments_and_macros('vimcommand','vim_command','command.rs',46,2620,minimum_macros=33),
        check('waylandclient','wayland_client_translation_map.json','wayland_client_source_inventory.json',expected_production_count=101),
        check_ranked_comments_and_macros('waylandclient','wayland_client','client.rs',86,3199,minimum_macros=47),
        check('terminalpanel','terminal_panel_translation_map.json','terminal_panel_source_inventory.json',expected_production_count=63),
        check_ranked_comments_and_macros('terminalpanel','terminal_panel','terminal_panel.rs',18,1887,minimum_macros=10),
        check('randomizedelementtree','randomized_element_tree_translation_map.json','randomized_element_tree_source_inventory.json',expected_production_count=113),
        check_ranked_comments_and_macros('randomizedelementtree','randomized_element_tree','randomized_element_tree.rs',206,2979,minimum_macros=7),
        check('remoteservers','remote_servers_translation_map.json','remote_servers_source_inventory.json',expected_production_count=92),
        check_ranked_comments_and_macros('remoteservers','remote_servers','remote_servers.rs',38,3152,minimum_macros=32,production_sections=[{'start_line': 1, 'end_line': 3116}, {'start_line': 3152, 'end_line': 3152}]),
        check('x11client','x11_client_translation_map.json','x11_client_source_inventory.json',expected_production_count=79),
        check_ranked_comments_and_macros('x11client','x11_client','client.rs',92,2902,minimum_macros=47),
        check('editfiletool','edit_file_tool_translation_map.json','edit_file_tool_source_inventory.json',expected_production_count=7),
        check_ranked_comments_and_macros('editfiletool','edit_file_tool','edit_file_tool.rs',35,285,minimum_macros=6),
        check('terminalelement','terminal_element_translation_map.json','terminal_element_source_inventory.json',expected_production_count=61),
        check_ranked_comments_and_macros('terminalelement','terminal_element','terminal_element.rs',163,2019,minimum_macros=8),
        check('debuggersession','debugger_session_translation_map.json','debugger_session_source_inventory.json',expected_production_count=147),
        check_ranked_comments_and_macros('debuggersession','debugger_session','session.rs',44,3381,minimum_macros=63),
        check('editorgit','editor_git_translation_map.json','editor_git_source_inventory.json',expected_production_count=118),
        check_ranked_comments_and_macros('editorgit','editor_git','git.rs',146,3255,minimum_macros=20),
        check('semantictokens','semantic_tokens_translation_map.json','semantic_tokens_source_inventory.json',expected_production_count=13),
        check_ranked_comments_and_macros('semantictokens','semantic_tokens','semantic_tokens.rs',3,507,minimum_macros=8),
        check('openlistener','open_listener_translation_map.json','open_listener_source_inventory.json',expected_production_count=25),
        check_ranked_comments_and_macros('openlistener','open_listener','open_listener.rs',43,1163,minimum_macros=36),
        check('hyperlinks','hyperlinks_translation_map.json','hyperlinks_source_inventory.json',expected_production_count=11),
        check_ranked_comments_and_macros('hyperlinks','hyperlinks','hyperlinks.rs',28,481,minimum_macros=9),
        check('contextserveroauth','oauth_translation_map.json','oauth_source_inventory.json',expected_production_count=40),
        check_ranked_comments_and_macros('contextserveroauth','oauth','oauth.rs',201,1294,minimum_macros=43),
        check('cloudmodels','cloud_models_translation_map.json','cloud_models_source_inventory.json',expected_production_count=39),
        check_ranked_comments_and_macros('cloudmodels','cloud_models','language_models_cloud.rs',51,1399),
        check('columnarselection','columnar_selection_translation_map.json','columnar_selection_source_inventory.json',expected_production_count=22),
        check_ranked_comments_and_macros('columnarselection','columnar_selection','columnar_selection.rs',0,600),
        check('editorselection','editor_selection_translation_map.json','editor_selection_source_inventory.json',expected_production_count=67),
        check_ranked_comments_and_macros('editorselection','editor_selection','selection.rs',73,2822),
        check('gpuijournal','journal_translation_map.json','journal_source_inventory.json',expected_production_count=93),
        check_parallel_port_comments('gpuijournal','journal',281,1513,5),
        check('actionlog','action_log_translation_map.json','action_log_source_inventory.json',expected_production_count=43),
        check_parallel_port_comments('actionlog','action_log',56,1305,1),
        check('buffercodegen','buffer_codegen_translation_map.json','buffer_codegen_source_inventory.json',expected_production_count=43),
        check_parallel_port_comments('buffercodegen','buffer_codegen',26,1640,2),
        check('inlayhints','inlay_hints_translation_map.json','inlay_hints_source_inventory.json',expected_production_count=39),
        check_ranked_comments_and_macros('inlayhints','inlay_hints','inlay_hints.rs',55,1723),
        check('projectcore','project_core_translation_map.json','project_core_source_inventory.json',expected_production_count=346),
        check_ranked_comments_and_macros('projectcore','project_core','project.rs',244,7483),
        check('gitrepository','git_repository_translation_map.json','git_repository_source_inventory.json',expected_production_count=214),
        check_ranked_comments_and_macros('gitrepository','git_repository','repository.rs',222,4275),
        check('messageeditor','message_editor_translation_map.json','message_editor_source_inventory.json',expected_production_count=85),
        check_ranked_comments_and_macros('messageeditor','message_editor','message_editor.rs',74,2344),
        check('worktreepicker','worktree_picker_translation_map.json','worktree_picker_source_inventory.json',expected_production_count=67),
        check_ranked_comments_and_macros('worktreepicker','worktree_picker','worktree_picker.rs',8,2820),
        check('hoverlinks','hover_links_translation_map.json','hover_links_source_inventory.json',expected_production_count=21),
        check_ranked_comments_and_macros('hoverlinks','hover_links','hover_links.rs',84,1199),
        check('terminalcore','terminal_core_translation_map.json','terminal_core_source_inventory.json',expected_production_count=161),
        check_ranked_comments_and_macros('terminalcore','terminal_core','terminal.rs',255,3673,production_sections=[{'start_line':1,'end_line':554},{'start_line':609,'end_line':3673}]),
        check('gpuidiv','gpui_div_translation_map.json','gpui_div_source_inventory.json',expected_production_count=211),
        check_ranked_comments_and_macros('gpuidiv','gpui_div','div.rs',688,4538),
        check('textbuffer','text_buffer_translation_map.json','text_buffer_source_inventory.json',expected_production_count=274),
        check_ranked_comments_and_macros('textbuffer','text_buffer','text.rs',95,3885),
        check('branchpicker','branch_picker_translation_map.json','branch_picker_source_inventory.json',expected_production_count=67),
        check_ranked_comments_and_macros('branchpicker','branch_picker','branch_picker.rs',31,2187,minimum_macros=29),
        check('settingsstore','settings_store_translation_map.json','settings_store_source_inventory.json',expected_production_count=90),
        check_ranked_comments_and_macros('settingsstore','settings_store','settings_store.rs',114,1707,minimum_macros=29),
        check('agentserverstore','agent_server_store_translation_map.json','agent_server_store_source_inventory.json',expected_production_count=96),
        check_ranked_comments_and_macros('agentserverstore','agent_server_store','agent_server_store.rs',123,2032,minimum_macros=46),
        check('recentprojects','recent_projects_translation_map.json','recent_projects_source_inventory.json',expected_production_count=49),
        check_ranked_comments_and_macros('recentprojects','recent_projects','recent_projects.rs',43,2424,minimum_macros=18),
        check('editorinput','editor_input_translation_map.json','editor_input_source_inventory.json',expected_production_count=52),
        check_ranked_comments_and_macros('editorinput','editor_input','input.rs',116,3134,minimum_macros=11),
        check('editoritems','editor_items_translation_map.json','editor_items_source_inventory.json',expected_production_count=98),
        check_ranked_comments_and_macros('editoritems','editor_items','items.rs',62,2604,minimum_macros=19),
        check('completionprovider','completion_provider_translation_map.json','completion_provider_source_inventory.json',expected_production_count=79),
        check_ranked_comments_and_macros('completionprovider','completion_provider','completion_provider.rs',87,2843,minimum_macros=40),
        check('geometry','geometry_translation_map.json','geometry_source_inventory.json',expected_production_count=267),
        check_ranked_comments_and_macros('geometry','geometry','geometry.rs',1555,4081,minimum_macros=30),
        check('visualtestrunner','visual_test_runner_translation_map.json','visual_test_runner_source_inventory.json',expected_production_count=30),
        check_ranked_comments_and_macros('visualtestrunner','visual_test_runner','visual_test_runner.rs',352,3601,minimum_macros=101),
        check('wgpurenderer','wgpu_renderer_translation_map.json','wgpu_renderer_source_inventory.json',expected_production_count=61),
        check_ranked_comments_and_macros('wgpurenderer','wgpu_renderer','wgpu_renderer.rs',141,2573,minimum_macros=62),
        check('remotessh','ssh_translation_map.json','ssh_source_inventory.json',expected_production_count=75),
        check_ranked_comments_and_macros('remotessh','ssh','ssh.rs',108,2332,minimum_macros=115),
        check('inlaymap','inlay_map_translation_map.json','inlay_map_source_inventory.json',expected_production_count=57),
        check_ranked_comments_and_macros('inlaymap','inlay_map','inlay_map.rs',42,1489,minimum_macros=5),
        check('filefinder','file_finder_translation_map.json','file_finder_source_inventory.json',expected_production_count=86),
        check_ranked_comments_and_macros('filefinder','file_finder','file_finder.rs',83,2666,minimum_macros=20),
        check('keymapfile','keymap_file_translation_map.json','keymap_file_source_inventory.json',expected_production_count=56),
        check_ranked_comments_and_macros('keymapfile','keymap_file','keymap_file.rs',98,1578,minimum_macros=67),
        check('elicitation','elicitation_translation_map.json','elicitation_source_inventory.json',expected_production_count=48),
        check_ranked_comments_and_macros('elicitation','elicitation','elicitation.rs',4,2537,minimum_macros=48,production_sections=[{'start_line':1,'end_line':409},{'start_line':1395,'end_line':2537}]),
        check('editoreditprediction','editor_edit_prediction_translation_map.json','editor_edit_prediction_source_inventory.json',expected_production_count=60),
        check_ranked_comments_and_macros('editoreditprediction','editor_edit_prediction','edit_prediction.rs',26,2612,minimum_macros=15),
        check('sandbox','sandbox_translation_map.json','sandbox_source_inventory.json',expected_production_count=52),
        check_ranked_comments_and_macros('sandbox','sandbox','sandbox.rs',355,2347,production_sections=[{'start_line':1,'end_line':1487},{'start_line':2217,'end_line':2347}]),
        check('rustlang','rust_language_translation_map.json','rust_language_source_inventory.json',expected_production_count=35),
        check_ranked_comments_and_macros('rustlang','rust_language','rust.rs',36,1436),
        check('gpuigestures','gpui_gestures_translation_map.json','gpui_gestures_source_inventory.json',expected_production_count=36),
        check_ranked_comments_and_macros('gpuigestures','gpui_gestures','gestures.rs',221,1184),
    ]
    sys.exit(0 if all(results) else 1)
