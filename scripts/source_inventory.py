#!/usr/bin/env python3
"""Inventory only: this does not translate or execute Rust.
Usage: python scripts/source_inventory.py PATH/TO/source.rs > inventory.json
"""
from pathlib import Path
import json, re, sys


def mask_rust(text):
    chars=list(text); comments=[]; i=0
    def hide(a,b):
        for k in range(a,b):
            if chars[k]!='\n': chars[k]=' '
    raw_re=re.compile(r'(?:b?r)(#+)?"')
    char_re=re.compile(r"'(?:\\(?:u\{[0-9a-fA-F]+\}|x[0-9a-fA-F]{2}|.)|[^'\\\n])'")
    while i<len(text):
        start=i
        if text.startswith('//',i):
            end=text.find('\n',i)
            if end<0: end=len(text)
            comments.append({'start':i,'end':end,'text':text[i:end]})
            hide(i,end);i=end;continue
        if text.startswith('/*',i):
            depth=1;i+=2
            while i<len(text) and depth:
                if text.startswith('/*',i):depth+=1;i+=2
                elif text.startswith('*/',i):depth-=1;i+=2
                else:i+=1
            comments.append({'start':start,'end':i,'text':text[start:i]})
            hide(start,i);continue
        raw=raw_re.match(text,i)
        if raw:
            marker='"'+(raw[1] or '')
            end=text.find(marker,raw.end());i=len(text) if end<0 else end+len(marker)
            hide(start,i);continue
        if text[i]=='"':
            i+=1
            while i<len(text):
                if text[i]=='\\':i+=2
                elif text[i]=='"':i+=1;break
                else:i+=1
            hide(start,i);continue
        if text[i]=="'":
            char=char_re.match(text,i)
            if char:i=char.end();hide(start,i);continue
        i+=1
    return ''.join(chars),comments


def inventory(path, include_production_suffix=False, include_const_fns=False, classify_nested_test_cfg=False, include_qualified_fns=False, classify_test_attributes=False, classify_multiline_test_attributes=False, classify_test_macros=False):
    original=Path(path).read_text()
    marker=re.search(r'^#\[cfg\(test\)\]\s*\n(?:pub(?:\([^)]*\))?\s+)?mod tests\b', original, re.M)
    production=original if include_production_suffix else (original[:marker.start()] if marker else original)
    code,comments=mask_rust(production)
    stack=[];pairs={}
    for pos,c in enumerate(code):
        if c=='{':stack.append(pos)
        elif c=='}':
            begin=stack.pop();pairs[begin]=pos
    # A source may contain an inline test module before its final `mod tests`.
    # Its helper methods inherit the module's cfg even without their own attr.
    test_modules=[]
    test_module_spans=[]
    test_function_spans=[]
    test_macro_spans=[]
    test_cfg=r'#\[cfg\((?:test|feature = "test-support"|any\(test, feature = "test-support"\))\)\]\s*$'
    if classify_nested_test_cfg:
        # A cfg guard still applies when another item attribute follows it,
        # e.g. block_map.rs has #[cfg(test)] then #[ztracing::instrument].
        test_cfg=r'#\[cfg\((?:test|feature = "test-support"|any\(test, feature = "test-support"\)|all\(test,[^\]]*\))\)\](?:\s*#\[[^\n]*\])*\s*$'
    if classify_multiline_test_attributes:
        # Attributes between cfg(test) and the item may span several lines,
        # as in remote_server/tcp.rs. Keep this opt-in for historical inventories.
        test_cfg=r'#\[cfg\((?:test|feature = "test-support"|any\(test, feature = "test-support"\)|all\(test,[^\]]*\))\)\](?:\s*#\[[^\]]*\])*\s*$'
    for m in re.finditer(r'^\s*(?:pub(?:\([^)]*\))?\s+)?mod\s+\w+\s*\{',code,re.M):
        prefix=production[max(0,m.start()-200):m.start()]
        cfg_match=re.search(test_cfg,prefix)
        if cfg_match:
            begin=code.index('{',m.start())
            test_modules.append((begin,pairs[begin]))
            span_end=pairs[begin]+1
            if span_end<len(production) and production[span_end]=='\n':span_end+=1
            test_module_spans.append((max(0,m.start()-200)+cfg_match.start(),span_end))
    if include_production_suffix:
        comments=[c for c in comments if not any(a<=c['start']<b for a,b in test_module_spans)]
    if classify_test_macros:
        # Functions declared inside query! (and similar brace-delimited macros)
        # inherit the invocation's cfg(test), just as functions in test modules do.
        for m in re.finditer(r'^\s*(?:\w+::)*\w+!\s*\{',code,re.M):
            prefix=production[max(0,m.start()-200):m.start()]
            cfg_match=re.search(test_cfg,prefix)
            if cfg_match:
                begin=code.index('{',m.start())
                span_end=pairs[begin]+1
                if span_end<len(production) and production[span_end]=='\n':span_end+=1
                test_macro_spans.append((max(0,m.start()-200)+cfg_match.start(),span_end))
        if include_production_suffix:
            comments=[c for c in comments if not any(a<=c['start']<b for a,b in test_macro_spans)]
    impls=[]
    for m in re.finditer(r'^(?:impl(?:\s|<)|(?:pub(?:\([^)]*\))?\s+)?trait\s+)',code,re.M):
        begin=code.index('{',m.end())
        header=production[m.start():begin].strip()
        prefix=production[max(0,m.start()-160):m.start()]
        test_only=bool(re.search(test_cfg,prefix))
        impls.append((m.start(),pairs[begin],header,test_only))
    records=[]
    qualifier=r'(?:const\s+)?' if include_const_fns else ''
    if include_qualified_fns:
        # ABI string literals have already been masked to whitespace. Keep
        # qualifiers in place so source lines, owners and comments are exact.
        qualifiers=['async','unsafe','safe','extern']
        if include_const_fns:qualifiers.append('const')
        qualifier=r'(?:(?:'+'|'.join(qualifiers)+r')\s+)*'
        pattern=r'^\s*(?:pub(?:\([^)]*\))?\s+)?'+qualifier+r'fn\s+(\w+)'
    else:
        pattern=r'^\s*(?:pub(?:\([^)]*\))?\s+)?(?:async\s+)?'+qualifier+r'fn\s+(\w+)'
    for match in re.finditer(pattern,code,re.M):
        if include_production_suffix and any(a<match.start()<b for a,b in test_modules):continue
        # Semicolons inside array return types, e.g. [&Dock; 3], are not
        # trait-declaration terminators. Scan the signature's bracket depth.
        nesting=[]
        begin=match.end()
        for begin in range(match.end(),len(code)):
            token=code[begin]
            if token in '([':nesting.append(token)
            elif token in ')]' and nesting:nesting.pop()
            elif not nesting and token in '{;':break
        declaration_only=code[begin]==';'
        end=begin if declaration_only else pairs[begin]
        owner_record=next(((head,test) for a,b,head,test in reversed(impls) if a<match.start()<b),('free',False))
        owner=owner_record[0]
        name=match[1]
        line=production.count('\n',0,match.start())+1
        while line<=len(production.splitlines()) and not production.splitlines()[line-1].strip():line+=1
        prefix=production[max(0,match.start()-120):match.start()]
        test_attribute=None
        if classify_test_attributes:
            test_attribute=re.search(r'#\[(?:test|(?:\w+::)+test)(?:\([^\]]*\))?\](?:\s*#\[[^\n]*\])*\s*$',prefix)
        test_only=owner_record[1] or bool(re.search(test_cfg,prefix)) or bool(test_attribute) or any(a<match.start()<b for a,b in test_modules) or any(a<match.start()<b for a,b in test_macro_spans)
        if test_attribute and not any(a<match.start()<b for a,b in test_modules):
            span_end=end+1
            if span_end<len(production) and production[span_end]=='\n':span_end+=1
            test_function_spans.append((max(0,match.start()-120)+test_attribute.start(),span_end))
        record={'rust_owner':owner,'rust_name':name,'source_line':line,'end_line':production.count('\n',0,end)+1,'test_only':test_only,'body_comments':[] if declaration_only else [c['text'] for c in comments if begin<c['start']<end]}
        if declaration_only:record['declaration_only']=True
        records.append(record)
    if include_production_suffix and classify_test_attributes:
        comments=[c for c in comments if not any(a<=c['start']<b for a,b in test_function_spans)]
    for c in comments:
        c['line']=production.count('\n',0,c['start'])+1
        del c['start'];del c['end']
    result={'file':str(path),'production_last_line':production.count('\n'),'functions':records,'comments':comments}
    if include_const_fns:
        result['includes_const_functions']=True
    if classify_nested_test_cfg:
        result['classifies_nested_test_cfg']=True
    if include_qualified_fns:
        result['includes_qualified_functions']=True
    if classify_test_attributes:
        result['classifies_test_attributes']=True
    if classify_multiline_test_attributes:
        result['classifies_multiline_test_attributes']=True
    if classify_test_macros:
        result['classifies_test_macros']=True
    if include_production_suffix:
        spans=[];cursor=0
        for begin,end in sorted(test_module_spans+test_function_spans+test_macro_spans):
            if begin>cursor:spans.append((cursor,begin))
            cursor=max(cursor,end)
        if cursor<len(production):spans.append((cursor,len(production)))
        result['production_sections']=[{'start_line':production.count('\n',0,a)+1,'end_line':production.count('\n',0,b)} for a,b in spans]
        result['production_lines']=sum(production[a:b].count('\n') for a,b in spans)
        result['production_bytes']=sum(len(production[a:b].encode()) for a,b in spans)
        result['excluded_inline_test_modules']=[{'start_line':production.count('\n',0,a)+1,'end_line':production.count('\n',0,b)} for a,b in test_module_spans]
        if classify_test_attributes:
            result['excluded_test_functions']=[{'start_line':production.count('\n',0,a)+1,'end_line':production.count('\n',0,b)} for a,b in test_function_spans]
        if classify_test_macros:
            result['excluded_test_macros']=[{'start_line':production.count('\n',0,a)+1,'end_line':production.count('\n',0,b)} for a,b in test_macro_spans]
    return result

if __name__=='__main__':
    import argparse
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('path')
    parser.add_argument('--include-production-suffix',action='store_true',help='Exclude inline test modules in place and include production functions after them.')
    parser.add_argument('--include-const-fns',action='store_true',help='Also record const functions without changing older inventories by default.')
    parser.add_argument('--classify-nested-test-cfg',action='store_true',help='Recognize test-required cfg(all(test, ...)) guards without changing older inventories by default.')
    parser.add_argument('--include-qualified-fns',action='store_true',help='Also record unsafe and extern-ABI functions without changing older inventories by default.')
    parser.add_argument('--classify-test-attributes',action='store_true',help='Exclude standalone #[test] functions and their comments without changing older inventories by default.')
    parser.add_argument('--classify-multiline-test-attributes',action='store_true',help='Recognize multiline attributes following cfg(test), without changing older inventories by default.')
    parser.add_argument('--classify-test-macros',action='store_true',help='Exclude functions and comments inside cfg(test) brace-delimited macro invocations.')
    args=parser.parse_args()
    print(json.dumps(inventory(args.path,args.include_production_suffix,args.include_const_fns,args.classify_nested_test_cfg,args.include_qualified_fns,args.classify_test_attributes,args.classify_multiline_test_attributes,args.classify_test_macros),indent=2,ensure_ascii=False))
