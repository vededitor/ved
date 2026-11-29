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


def inventory(path):
    original=Path(path).read_text()
    marker=re.search(r'^#\[cfg\(test\)\]\s*\n(?:pub(?:\([^)]*\))?\s+)?mod tests\b', original, re.M)
    production=original[:marker.start()] if marker else original
    code,comments=mask_rust(production)
    stack=[];pairs={}
    for pos,c in enumerate(code):
        if c=='{':stack.append(pos)
        elif c=='}':
            begin=stack.pop();pairs[begin]=pos
    # A source may contain an inline test module before its final `mod tests`.
    # Its helper methods inherit the module's cfg even without their own attr.
    test_modules=[]
    test_cfg=r'#\[cfg\((?:test|feature = "test-support"|any\(test, feature = "test-support"\))\)\]\s*$'
    for m in re.finditer(r'^\s*(?:pub(?:\([^)]*\))?\s+)?mod\s+\w+\s*\{',code,re.M):
        prefix=production[max(0,m.start()-200):m.start()]
        if re.search(test_cfg,prefix):
            begin=code.index('{',m.start())
            test_modules.append((begin,pairs[begin]))
    impls=[]
    for m in re.finditer(r'^(?:impl(?:\s|<)|(?:pub(?:\([^)]*\))?\s+)?trait\s+)',code,re.M):
        begin=code.index('{',m.end())
        header=production[m.start():begin].strip()
        prefix=production[max(0,m.start()-160):m.start()]
        test_only=bool(re.search(r'#\[cfg\((?:test|feature = "test-support"|any\(test, feature = "test-support"\))\)\]\s*$',prefix))
        impls.append((m.start(),pairs[begin],header,test_only))
    records=[]
    pattern=r'^\s*(?:pub(?:\([^)]*\))?\s+)?(?:async\s+)?fn\s+(\w+)'
    for match in re.finditer(pattern,code,re.M):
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
        test_only=owner_record[1] or bool(re.search(test_cfg,prefix)) or any(a<match.start()<b for a,b in test_modules)
        record={'rust_owner':owner,'rust_name':name,'source_line':line,'end_line':production.count('\n',0,end)+1,'test_only':test_only,'body_comments':[] if declaration_only else [c['text'] for c in comments if begin<c['start']<end]}
        if declaration_only:record['declaration_only']=True
        records.append(record)
    for c in comments:
        c['line']=production.count('\n',0,c['start'])+1
        del c['start'];del c['end']
    return {'file':str(path),'production_last_line':production.count('\n'),'functions':records,'comments':comments}

if __name__=='__main__':
    print(json.dumps(inventory(sys.argv[1]),indent=2,ensure_ascii=False))
