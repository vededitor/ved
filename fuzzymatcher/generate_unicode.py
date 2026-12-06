#!/usr/bin/env python3
"""Expand Rust 1.100.0's exact Unicode 18 tables into portable V ranges.
Input: library/core/src/unicode/unicode_data.rs, Git blob
7eba224224d1d86bafd67e9a5233428031ab4739 from rust-lang/rust tag 1.100.0.
"""
import ast, bisect, hashlib, re, sys
from pathlib import Path
raw=Path(sys.argv[1]).read_bytes()
assert hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()=='7eba224224d1d86bafd67e9a5233428031ab4739'
text=raw.decode()
def module(name): return text.split('pub mod '+name+' {',1)[1].split('\npub mod ',1)[0]
def array(name, section): return ast.literal_eval(re.search(r'static '+name+r':[^=]+?= (\[.*?\]);',section,re.S).group(1))
def bit_values(name):
 s=module(name); index=array('BITSET_CHUNKS_MAP',s); chunks=array('BITSET_INDEX_CHUNKS',s); canonical=array('BITSET_CANONICAL',s); derived=array('BITSET_MAPPING',s); size=len(chunks[0]); mask=(1<<64)-1
 def lookup(cp):
  bucket=cp//64; outer=bucket//size
  if outer>=len(index): return False
  i=chunks[index[outer]][bucket%size]
  if i<len(canonical):word=canonical[i]
  else:
   real,mapping=derived[i-len(canonical)];word=canonical[real]
   if mapping&64:word=(~word)&mask
   q=mapping&63
   word=word>>q if mapping&128 else ((word<<q)|(word>>(64-q)))&mask
  return bool(word&(1<<(cp%64)))
 return [cp for cp in range(128,0x110000) if lookup(cp)]
def numbers():
 s=module('n');runs=[tuple(map(int,p)) for p in re.findall(r'ShortOffsetRunHeader::new\((\d+), (\d+)\)',s)];offsets=array('OFFSETS',s);prefix=[x[1] for x in runs]
 def lookup(cp):
  last=bisect.bisect_right(prefix,cp);offset_index=runs[last][0];length=(runs[last+1][0] if last+1<len(runs) else len(offsets))-offset_index;total=cp-(prefix[last-1] if last else 0);acc=0
  for _ in range(length-1):
   acc+=offsets[offset_index]
   if acc>total:break
   offset_index+=1
  return offset_index%2==1
 return [cp for cp in range(128,0x110000) if lookup(cp)]
def ranges(points):
 result=[]
 for cp in points:
  if result and result[-1][1]+1==cp:result[-1][1]=cp
  else:result.append([cp,cp])
 return result
out=['// SPDX-License-Identifier: MIT OR Apache-2.0','// Generated from rust-lang/rust 1.100.0, Unicode 18.0.0.','// Source Git blob: 7eba224224d1d86bafd67e9a5233428031ab4739.','// Run generate_unicode.py with the pinned upstream unicode_data.rs to reproduce.','module fuzzymatcher','','struct RuneRange { first rune; last rune }','struct LowerMapping { first rune; last rune; step int; delta int }','']
for name,points,expected,ascii_start in [('lowercase',bit_values('lowercase'),2714,97),('uppercase',bit_values('uppercase'),2000,65),('numeric',numbers(),2237,48)]:
 assert len(points)==expected,(name,len(points))
 points=list(range(ascii_start,ascii_start+(10 if name=='numeric' else 26)))+points
 out+=['const '+name+'_ranges = [']+['\tRuneRange{0x%x,0x%x},'%(a,b) for a,b in ranges(points)]+[']','']
section=text.split('static LOWERCASE_LUT:',1)[1].split('static UPPERCASE_LUT:',1)[0]
all_maps=[];count=0
for plane,part in enumerate(section.split('L2Lut {')[1:]):
 for kind,start,end,delta in re.findall(r'\(Range::(singleton|step_by_[12])\((0x[0-9a-f]+)(?:\.\.=([0-9a-fx]+))?\), (-?\d+)\)',part):
  a=int(start,16);b=int(end,16) if end else a;step=2 if kind=='step_by_2' else 1;d=int(delta)
  for c in range(a,b+1,step):all_maps.append(((plane<<16)|c,(plane<<16)|((c+d)&65535)));count+=1
 # The sole multi-codepoint lowercase mapping is U+0130 -> i + dot above.
 multis=re.search(r'multis: &\[(.*?)\],\s*exceptions:',part,re.S).group(1)
 for key,first in re.findall(r'\((0x[0-9a-f]+), \[(0x[0-9a-f]+),',multis):all_maps.append(((plane<<16)|int(key,16),(plane<<16)|int(first,16)));count+=1
 exceptions=re.search(r'exceptions: &\[(.*?)\]',part,re.S).group(1)
 assert not re.search(r'\(0x',exceptions)
assert count==1482,count
all_maps=sorted([(i,i+32) for i in range(65,91)]+all_maps)
# Coalesce equal deltas at distance one or two; preserve exact parity.
spans=[];i=0
while i<len(all_maps):
 a,b=all_maps[i];delta=b-a;step=(all_maps[i+1][0]-a if i+1<len(all_maps) and all_maps[i+1][1]-all_maps[i+1][0]==delta else 1)
 if step not in (1,2):step=1
 end=a;j=i+1
 while j<len(all_maps) and all_maps[j][0]==end+step and all_maps[j][1]-all_maps[j][0]==delta:end=all_maps[j][0];j+=1
 spans.append((a,end,step,delta));i=j
out+=['const lowercase_mappings = [']+['\tLowerMapping{0x%x,0x%x,%d,%d},'%v for v in spans]+[']','']
out+=['fn property_contains(c rune, ranges &[]RuneRange) bool {','\tmut low := 0','\tmut high := ranges.len','\tfor low < high {','\t\tmiddle := low+(high-low)/2','\t\tif c < ranges[middle].first { high=middle } else if c > ranges[middle].last { low=middle+1 } else { return true }','\t}','\treturn false','}','fn is_lowercase(c rune) bool { return property_contains(c,&lowercase_ranges) }','fn is_uppercase(c rune) bool { return property_contains(c,&uppercase_ranges) }','fn is_numeric(c rune) bool { return property_contains(c,&numeric_ranges) }','pub fn simple_lowercase(c rune) rune {','\tmut low := 0','\tmut high := lowercase_mappings.len','\tfor low < high {','\t\tmiddle := low+(high-low)/2','\t\tentry := lowercase_mappings[middle]','\t\tif c < entry.first { high=middle } else if c > entry.last { low=middle+1 } else {','\t\t\treturn if (int(c)-int(entry.first))%entry.step==0 { rune(int(c)+entry.delta) } else { c }','\t\t}','\t}','\treturn c','}']
Path(__file__).with_name('unicode_properties.v').write_text('\n'.join(out)+'\n')
print('Generated exact Unicode 18 properties and 1508 simple lowercase mappings from pinned Rust 1.100.0.')
