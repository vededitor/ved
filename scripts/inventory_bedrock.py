#!/usr/bin/env python3
"""Rebuild the rank-32 provenance and exact source/comment inventory."""
from pathlib import Path
import hashlib,json,sys
from source_inventory import inventory
from check_translation import declarations
root=Path(__file__).resolve().parent.parent
source=Path(sys.argv[1])
source_path='crates/language_models/src/provider/bedrock.rs'
commit='1ee5d079e0c70319134f3579db345be210b808bb'
inv=inventory(source,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True)
inv['file']=source_path
(root/'translations/inventories/bedrock_source_inventory.json').write_text(json.dumps(inv,indent=2)+'\n')
found=declarations('bedrock')
functions=[]
for entry in inv['functions']:
    name=entry['rust_name'];owner=entry['rust_owner'];symbols=[]
    if owner=='impl BedrockCredentials':symbols=['Credentials.into_auth']
    elif owner.startswith('impl From<settings::BedrockAuthMethodContent>'):symbols=['auth_method_from_settings']
    elif owner=='impl BedrockRequestAuth':symbols=['RequestAuth.apply']
    elif owner=='impl State':symbols=['State.'+name]
    elif 'BedrockLanguageModelProvider' in owner:
        symbols=[{'new':'new_provider','new_with_cache':'new_provider_with_cache'}.get(name,'BedrockLanguageModelProvider.'+name)]
    elif owner=='impl MantleResponseEventMapper':symbols=[('new_mantle_response_event_mapper' if name=='new' else 'MantleResponseEventMapper.'+name)]
    elif 'ConfigurationView' in owner:symbols=[('new_configuration_view' if name=='new' else 'ConfigurationView.'+name)]
    elif name=='resolve_cached_request_auth':symbols=['State.resolve_cached_request_auth','State.complete_request_auth','State.tick']
    elif name=='fetch_capability_catalog':symbols=['State.request_catalog_fetch','State.complete_capability_fetch']
    else:symbols=[name]
    assert all(s in found for s in symbols),(entry,symbols)
    functions.append({**{k:entry[k] for k in ['source_line','end_line','rust_owner','rust_name']},'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
(root/'translations/mappings/llm/bedrock_translation_map.json').write_text(json.dumps({'source':source_path,'source_commit':commit,'module':'bedrock','scope':'All 101 production functions in lines 1–3620; trailing Rust test module excluded. External SDK, catalog, OpenAI, keychain, filesystem and GPUI calls use typed native adapters.','functions':functions},indent=2)+'\n')
comments=[];ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Exact source comment ledger; adapted ownership notes accompany executable V logic.','module bedrock','']
for index,comment in enumerate(inv['comments'],1):
    marker=f"bedrock.rs:L{comment['line']}:C{index:03d}"
    comments.append({'source_line':comment['line'],'marker':marker,'text':comment['text'],'v_file':'bedrock/source_comments.v'})
    ledger.extend(['// '+marker,*['// '+line for line in comment['text'].splitlines()],''])
(root/'modules/llm/providers/bedrock/source_comments.v').write_text('\n'.join(ledger))
(root/'translations/mappings/llm/bedrock_comment_preservation.json').write_text(json.dumps({'source':source_path,'source_commit':commit,'comments':comments},indent=2)+'\n')
raw=source.read_bytes();blob=hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()
provenance={'repository':'https://github.com/zed-industries/zed','commit':commit,'path':source_path,'rank':32,'rank_file':'top 200.txt','blob_sha':blob,'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_lines':inv['production_lines'],'production_bytes':inv['production_bytes'],'production_function_entries':len(functions),'production_bodies':len(functions),'excluded_test_helpers':0,'comments':len(comments),'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_evidence':f'https://github.com/zed-industries/zed/blob/{commit}/crates/language_models/Cargo.toml','inventory_options':['--include-production-suffix','--include-const-fns','--classify-nested-test-cfg']}
(root/'translations/upstream/bedrock_upstream.json').write_text(json.dumps(provenance,indent=2)+'\n')
print(f"bedrock: {len(functions)} functions and {len(comments)} exact comments inventoried")
