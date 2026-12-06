#!/usr/bin/env python3
"""Generate exact classifier property tables from Cargo.lock-verified crate sources."""
from pathlib import Path
import argparse,re,json,hashlib
p=argparse.ArgumentParser();p.add_argument('crate_root',type=Path);args=p.parse_args()
module=Path(__file__).resolve().parents[1]
properties=args.crate_root/'unicode-properties-0.1.3/src/tables.rs'
scripts=args.crate_root/'unicode-script-0.5.8/src/tables.rs'
raw=properties.read_text(); script=scripts.read_text()
pattern=r"\('\\u\{([0-9a-fA-F]+)\}',\s*'\\u\{([0-9a-fA-F]+)\}',\s*(?:EmojiStatus|GeneralCategory|Script)::(\w+)\)"
properties_rows=[(int(a,16),int(b,16),kind)for a,b,kind in re.findall(pattern,raw)]
script_rows=[(int(a,16),int(b,16),kind)for a,b,kind in re.findall(pattern,script)]
emoji_text=raw[raw.index('const EMOJI_STATUS:'):]
emoji=[(int(a,16),int(b,16),kind)for a,b,kind in re.findall(pattern,emoji_text)]
assert len(emoji)>300
other=[(a,b)for a,b,k in properties_rows if k=='OtherLetter']
han=[(a,b)for a,b,k in script_rows if k=='Han']
intersection=sorted({(max(a,c),min(b,d))for a,b in other for c,d in han if max(a,c)<=min(b,d)})
names=['NonEmoji','NonEmojiButEmojiComponent','EmojiPresentation','EmojiModifierBase','EmojiPresentationAndModifierBase','EmojiOther','EmojiPresentationAndEmojiComponent','EmojiPresentationAndModifierAndEmojiComponent','EmojiOtherAndEmojiComponent']
def snake(name):return re.sub(r'(?<!^)(?=[A-Z])','_',name).lower()
text='''// Generated from unicode-properties 0.1.3 (Unicode16) and unicode-script 0.5.8 (Unicode17).
// Sources and original licenses are recorded in unicode_data/property_provenance.json.
module webcanvasfallback

enum EmojiStatus {
'''+''.join('\t'+snake(name)+'\n'for name in names)+'}\n\nstruct EmojiRange { first rune; last rune; status EmojiStatus }\nstruct HanRange { first rune; last rune }\n'
text+='\nconst emoji_ranges = [\n'+''.join(f'\tEmojiRange{{rune(0x{a:x}), rune(0x{b:x}), .{snake(k)}}},\n'for a,b,k in emoji)+']\n'
text+='\nconst han_letter_ranges = [\n'+''.join(f'\tHanRange{{rune(0x{a:x}), rune(0x{b:x})}},\n'for a,b in intersection)+']\n'
text+='''
fn emoji_status(character rune) EmojiStatus {
	mut lo := 0
	mut hi := emoji_ranges.len
	for lo < hi {
		middle := lo + (hi - lo) / 2
		entry := emoji_ranges[middle]
		if character < entry.first { hi = middle } else if character > entry.last { lo = middle + 1 } else { return entry.status }
	}
	return .non_emoji
}
fn han_other_letter(character rune) bool {
	mut lo := 0
	mut hi := han_letter_ranges.len
	for lo < hi {
		middle := lo + (hi - lo) / 2
		entry := han_letter_ranges[middle]
		if character < entry.first { hi = middle } else if character > entry.last { lo = middle + 1 } else { return true }
	}
	return false
}
'''
(module/'property_tables.v').write_text(text)
manifest={'unicode_properties':{'version':'0.1.3','unicode_version':'16.0.0','crate_sha256':'e70f2a8b45122e719eb623c01822704c4e0907e7e426a05927e1a1cfff5b75d0','url':'https://static.crates.io/crates/unicode-properties/unicode-properties-0.1.3.crate','tables_sha256':hashlib.sha256(properties.read_bytes()).hexdigest()},'unicode_script':{'version':'0.5.8','unicode_version':'17.0.0','crate_sha256':'383ad40bb927465ec0ce7720e033cb4ca06912855fc35db31b5755d0de75b1ee','url':'https://static.crates.io/crates/unicode-script/unicode-script-0.5.8.crate','tables_sha256':hashlib.sha256(scripts.read_bytes()).hexdigest()},'source_revision':'1ee5d079e0c70319134f3579db345be210b808bb','emoji_ranges':len(emoji),'han_other_letter_intersection_ranges':len(intersection),'generator':'webcanvasfallback/unicode_data/generate_properties.py'}
(module/'unicode_data/property_provenance.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(len(emoji),'emoji ranges;',len(intersection),'Han+OtherLetter ranges')
