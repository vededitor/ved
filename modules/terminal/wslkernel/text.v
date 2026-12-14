module wslkernel

fn rust_space(ch rune) bool { return (ch>=9 && ch<=13) || ch in [rune(0x20),0x85,0xa0,0x1680,0x2028,0x2029,0x202f,0x205f,0x3000] || (ch>=0x2000 && ch<=0x200a) }
fn rust_trim(text &string) string {
	chars:=text.runes();mut first:=0;mut last:=chars.len
	for first<last && rust_space(chars[first]) { first++ }
	for last>first && rust_space(chars[last-1]) { last-- }
	return chars[first..last].string()
}

pub fn utf8_lossy(input &[]u8) string {
	mut output:=[]u8{}
	mut i:=0
	for i<input.len {
		first:=input[i]
		if first<0x80 { output<<first;i++;continue }
		length:=if first>=0xc2 && first<=0xdf {2} else if first>=0xe0 && first<=0xef {3} else if first>=0xf0 && first<=0xf4 {4} else {0}
		if length==0 { output<<[u8(0xef),0xbf,0xbd];i++;continue }
		mut valid:=1
		for valid<length && i+valid<input.len {
			byte:=input[i+valid]
			if byte<0x80 || byte>0xbf { break }
			if valid==1 && ((first==0xe0 && byte<0xa0) || (first==0xed && byte>0x9f) || (first==0xf0 && byte<0x90) || (first==0xf4 && byte>0x8f)) { break }
			valid++
		}
		if valid==length { output<<input[i..i+length].clone();i+=length }
		else { output<<[u8(0xef),0xbf,0xbd];i+=valid }
	}
	return output.bytestr()
}

pub fn distro_output(input &[]u8) string {
	if input.len>=2 && input[1]==0 {
		mut runes:=[]rune{}
		mut i:=0
		for i+1<input.len {
			word:=u16(input[i]) | (u16(input[i+1])<<8);i+=2
			if word>=0xd800 && word<=0xdbff {
				if i+1<input.len {
					low:=u16(input[i]) | (u16(input[i+1])<<8)
					if low>=0xdc00 && low<=0xdfff { runes<<rune(0x10000+(u32(word)-0xd800)*0x400+u32(low)-0xdc00);i+=2;continue }
				}
				runes<<rune(0xfffd)
			} else if word>=0xdc00 && word<=0xdfff { runes<<rune(0xfffd) }
			else { runes<<rune(word) }
		}
		return runes.string()
	}
	return utf8_lossy(input)
}
