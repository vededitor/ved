#!/usr/bin/env python3
"""Generate exact Rust 1.100.0 / Unicode 18 completion-sort predicates.
Usage: python3 modules/editor/codecontextmenus/generate_sort_unicode.py /path/to/unicode_data.rs
The shared decoder evaluates Rust's generated lookup encoding independently.
"""
import hashlib,importlib.util,json,re,sys
from pathlib import Path
ROOT=next(parent for parent in Path(__file__).resolve().parents if (parent / "v.mod").is_file())
spec=importlib.util.spec_from_file_location('rust_data',ROOT/'scripts/generate_language_buffer_unicode.py');data=importlib.util.module_from_spec(spec);spec.loader.exec_module(data)
raw=Path(sys.argv[1]).read_bytes();text=raw.decode()
assert hashlib.sha256(raw).hexdigest()=='4050b23877087d7c86e78f0f0be4f24cbc6500257d03b5244b46ad07de49ba27'
def uppercase_lookup(source):
 body=re.search(r"pub mod uppercase \{(.*?)\n\}",source,re.S)[1]
 def array(name):return re.search(r"static "+name+r":.*?= \[(.*?)\];",body,re.S)[1]
 chunks=[int(x) for x in re.findall(r"\d+",array('BITSET_CHUNKS_MAP'))]
 indices=[[int(x) for x in re.findall(r"\d+",part)] for part in re.findall(r"\[([^\[\]]+)\]",array('BITSET_INDEX_CHUNKS'))]
 canonical=[int(x,2) for x in re.findall(r"0b[01]+",array('BITSET_CANONICAL'))]
 mapping=[(int(a,0),int(b,0)) for a,b in re.findall(r"\((0b[01]+|\d+), (0b[01]+|\d+)\)",array('BITSET_MAPPING'))]
 assert len(chunks)==125 and len(indices)==19 and len(canonical)==46 and len(mapping)==25
 mask=(1<<64)-1
 def lookup(value):
  if value<0xc0:return False
  bucket=value//64;chunk=bucket//16
  if chunk>=len(chunks):return False
  index=indices[chunks[chunk]][bucket%16]
  if index<len(canonical):word=canonical[index]
  else:
   real,change=mapping[index-len(canonical)];word=canonical[real]
   if change&64:word=(~word)&mask
   shift=change&63
   word=word>>shift if change&128 else ((word<<shift)|(word>>(64-shift)))&mask
  return bool(word & (1<<(value%64)))
 return lookup
alpha=data.skip_lookup(text,'alphabetic');numeric=data.skip_lookup(text,'n');upper=uppercase_lookup(text);lower=data.lowercase_map(text)
functions={
 'sort_uppercase':lambda n:65<=n<=90 if n<128 else upper(n),
 'sort_alphanumeric':lambda n:48<=n<=57 or 65<=n<=90 or 97<=n<=122 if n<128 else alpha(n) or numeric(n)}
lines=['// SPDX-License-Identifier: MIT OR Apache-2.0','// Derived from Rust1.100.0 Unicode18 generated character data.','// Copyright the Rust Project Developers; see LICENSES/rust_unicode_LICENSE-MIT.txt.','// Regenerate with modules/editor/codecontextmenus/generate_sort_unicode.py.','module codecontextmenus','']
counts={}
for name,fn in functions.items():
 ranges=[];start=None;count=0
 for n in range(0x110000):
  yes=bool(fn(n));count+=yes
  if yes and start is None:start=n
  if not yes and start is not None:ranges.append((start,n));start=None
 if start is not None:ranges.append((start,0x110000))
 counts[name]={'members':count,'ranges':len(ranges)}
 lines.append('const '+name+'_ranges = [')
 for i,(a,b) in enumerate(ranges):lines.append(('\tu32' if i==0 else '\t')+(f'(0x{a:x})' if i==0 else f'0x{a:x}')+f', 0x{b:x},')
 lines+= [']','',f'pub fn {name}(character rune) bool {{',f' return sort_in_ranges(u32(character), &{name}_ranges)','}','']
lines+=['fn sort_in_ranges(value u32,ranges &[]u32)bool {',' mut lo:=0;mut hi:=ranges.len/2',' for lo<hi{mid:=lo+(hi-lo)/2;if value<ranges[2*mid]{hi=mid}else if value>=ranges[2*mid+1]{lo=mid+1}else{return true}}',' return false','}','', 'const sort_lowercase_pairs = [']
for i,(a,values) in enumerate(sorted(lower.items())):lines.append(('\tu32' if i==0 else '\t')+(f'(0x{a:x})' if i==0 else f'0x{a:x}')+f', 0x{values[0]:x},')
lines+= [']','','// Only the first scalar of Rust char::to_lowercase is read by this source.','pub fn sort_first_lowercase(character rune)rune {',' value:=u32(character);mut lo:=0;mut hi:=sort_lowercase_pairs.len/2',' for lo<hi{mid:=lo+(hi-lo)/2;key:=sort_lowercase_pairs[mid*2];if value<key{hi=mid}else if value>key{lo=mid+1}else{return rune(sort_lowercase_pairs[mid*2+1])}}',' return character','}']
(Path(__file__).resolve().with_name('sort_unicode.v')).write_text('\n'.join(lines)+'\n')
record={'rust_toolchain':'1.100.0','unicode_version':'18.0.0','unicode_data_url':data.SOURCE_URL,'unicode_data_sha256':hashlib.sha256(raw).hexdigest(),'generator':'modules/editor/codecontextmenus/generate_sort_unicode.py','lookup_decoder':'scripts/generate_language_buffer_unicode.py','lookup_decoder_sha256':hashlib.sha256((ROOT/'scripts/generate_language_buffer_unicode.py').read_bytes()).hexdigest(),'lowercase_first_mappings':len(lower),'properties':counts,'evaluated_codepoints':0x110000,'source_license':'MIT OR Apache-2.0','license_notice':'LICENSES/rust_unicode_LICENSE-MIT.txt','split_words_source':'crates/editor/src/completions.rs:1560-1579','source_revision':'1ee5d079e0c70319134f3579db345be210b808bb'}
digest=2166136261
for value in range(0x110000):
 flags=int(functions['sort_uppercase'](value)) | (int(functions['sort_alphanumeric'](value))<<1)
 for byte in bytes([flags])+lower.get(value,(value,))[0].to_bytes(4,'little'):
  digest=((digest^byte)*16777619)&0xffffffff
record['native_equivalence_fnv1a32']=digest
(Path(__file__).resolve().with_name('sort_unicode_provenance.json')).write_text(json.dumps(record,indent=2)+'\n');print(json.dumps(record))
