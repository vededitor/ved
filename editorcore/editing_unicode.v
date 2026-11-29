// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import encoding.utf8

// Full Unicode case expansions supplement V’s simple case table.
// Expansion records generated from Unicode 15.0.0.
fn editing_upper(text string) string {
	chars := text.runes()
	mut result := ''
	for index, ch in chars {
		_ = index
		match ch {
			rune(0xdf) { result += rune(0x53).str() + rune(0x53).str() }
			rune(0x149) { result += rune(0x2bc).str() + rune(0x4e).str() }
			rune(0x1f0) { result += rune(0x4a).str() + rune(0x30c).str() }
			rune(0x390) { result += rune(0x399).str() + rune(0x308).str() + rune(0x301).str() }
			rune(0x3b0) { result += rune(0x3a5).str() + rune(0x308).str() + rune(0x301).str() }
			rune(0x587) { result += rune(0x535).str() + rune(0x552).str() }
			rune(0x1e96) { result += rune(0x48).str() + rune(0x331).str() }
			rune(0x1e97) { result += rune(0x54).str() + rune(0x308).str() }
			rune(0x1e98) { result += rune(0x57).str() + rune(0x30a).str() }
			rune(0x1e99) { result += rune(0x59).str() + rune(0x30a).str() }
			rune(0x1e9a) { result += rune(0x41).str() + rune(0x2be).str() }
			rune(0x1f50) { result += rune(0x3a5).str() + rune(0x313).str() }
			rune(0x1f52) { result += rune(0x3a5).str() + rune(0x313).str() + rune(0x300).str() }
			rune(0x1f54) { result += rune(0x3a5).str() + rune(0x313).str() + rune(0x301).str() }
			rune(0x1f56) { result += rune(0x3a5).str() + rune(0x313).str() + rune(0x342).str() }
			rune(0x1f80) { result += rune(0x1f08).str() + rune(0x399).str() }
			rune(0x1f81) { result += rune(0x1f09).str() + rune(0x399).str() }
			rune(0x1f82) { result += rune(0x1f0a).str() + rune(0x399).str() }
			rune(0x1f83) { result += rune(0x1f0b).str() + rune(0x399).str() }
			rune(0x1f84) { result += rune(0x1f0c).str() + rune(0x399).str() }
			rune(0x1f85) { result += rune(0x1f0d).str() + rune(0x399).str() }
			rune(0x1f86) { result += rune(0x1f0e).str() + rune(0x399).str() }
			rune(0x1f87) { result += rune(0x1f0f).str() + rune(0x399).str() }
			rune(0x1f88) { result += rune(0x1f08).str() + rune(0x399).str() }
			rune(0x1f89) { result += rune(0x1f09).str() + rune(0x399).str() }
			rune(0x1f8a) { result += rune(0x1f0a).str() + rune(0x399).str() }
			rune(0x1f8b) { result += rune(0x1f0b).str() + rune(0x399).str() }
			rune(0x1f8c) { result += rune(0x1f0c).str() + rune(0x399).str() }
			rune(0x1f8d) { result += rune(0x1f0d).str() + rune(0x399).str() }
			rune(0x1f8e) { result += rune(0x1f0e).str() + rune(0x399).str() }
			rune(0x1f8f) { result += rune(0x1f0f).str() + rune(0x399).str() }
			rune(0x1f90) { result += rune(0x1f28).str() + rune(0x399).str() }
			rune(0x1f91) { result += rune(0x1f29).str() + rune(0x399).str() }
			rune(0x1f92) { result += rune(0x1f2a).str() + rune(0x399).str() }
			rune(0x1f93) { result += rune(0x1f2b).str() + rune(0x399).str() }
			rune(0x1f94) { result += rune(0x1f2c).str() + rune(0x399).str() }
			rune(0x1f95) { result += rune(0x1f2d).str() + rune(0x399).str() }
			rune(0x1f96) { result += rune(0x1f2e).str() + rune(0x399).str() }
			rune(0x1f97) { result += rune(0x1f2f).str() + rune(0x399).str() }
			rune(0x1f98) { result += rune(0x1f28).str() + rune(0x399).str() }
			rune(0x1f99) { result += rune(0x1f29).str() + rune(0x399).str() }
			rune(0x1f9a) { result += rune(0x1f2a).str() + rune(0x399).str() }
			rune(0x1f9b) { result += rune(0x1f2b).str() + rune(0x399).str() }
			rune(0x1f9c) { result += rune(0x1f2c).str() + rune(0x399).str() }
			rune(0x1f9d) { result += rune(0x1f2d).str() + rune(0x399).str() }
			rune(0x1f9e) { result += rune(0x1f2e).str() + rune(0x399).str() }
			rune(0x1f9f) { result += rune(0x1f2f).str() + rune(0x399).str() }
			rune(0x1fa0) { result += rune(0x1f68).str() + rune(0x399).str() }
			rune(0x1fa1) { result += rune(0x1f69).str() + rune(0x399).str() }
			rune(0x1fa2) { result += rune(0x1f6a).str() + rune(0x399).str() }
			rune(0x1fa3) { result += rune(0x1f6b).str() + rune(0x399).str() }
			rune(0x1fa4) { result += rune(0x1f6c).str() + rune(0x399).str() }
			rune(0x1fa5) { result += rune(0x1f6d).str() + rune(0x399).str() }
			rune(0x1fa6) { result += rune(0x1f6e).str() + rune(0x399).str() }
			rune(0x1fa7) { result += rune(0x1f6f).str() + rune(0x399).str() }
			rune(0x1fa8) { result += rune(0x1f68).str() + rune(0x399).str() }
			rune(0x1fa9) { result += rune(0x1f69).str() + rune(0x399).str() }
			rune(0x1faa) { result += rune(0x1f6a).str() + rune(0x399).str() }
			rune(0x1fab) { result += rune(0x1f6b).str() + rune(0x399).str() }
			rune(0x1fac) { result += rune(0x1f6c).str() + rune(0x399).str() }
			rune(0x1fad) { result += rune(0x1f6d).str() + rune(0x399).str() }
			rune(0x1fae) { result += rune(0x1f6e).str() + rune(0x399).str() }
			rune(0x1faf) { result += rune(0x1f6f).str() + rune(0x399).str() }
			rune(0x1fb2) { result += rune(0x1fba).str() + rune(0x399).str() }
			rune(0x1fb3) { result += rune(0x391).str() + rune(0x399).str() }
			rune(0x1fb4) { result += rune(0x386).str() + rune(0x399).str() }
			rune(0x1fb6) { result += rune(0x391).str() + rune(0x342).str() }
			rune(0x1fb7) { result += rune(0x391).str() + rune(0x342).str() + rune(0x399).str() }
			rune(0x1fbc) { result += rune(0x391).str() + rune(0x399).str() }
			rune(0x1fc2) { result += rune(0x1fca).str() + rune(0x399).str() }
			rune(0x1fc3) { result += rune(0x397).str() + rune(0x399).str() }
			rune(0x1fc4) { result += rune(0x389).str() + rune(0x399).str() }
			rune(0x1fc6) { result += rune(0x397).str() + rune(0x342).str() }
			rune(0x1fc7) { result += rune(0x397).str() + rune(0x342).str() + rune(0x399).str() }
			rune(0x1fcc) { result += rune(0x397).str() + rune(0x399).str() }
			rune(0x1fd2) { result += rune(0x399).str() + rune(0x308).str() + rune(0x300).str() }
			rune(0x1fd3) { result += rune(0x399).str() + rune(0x308).str() + rune(0x301).str() }
			rune(0x1fd6) { result += rune(0x399).str() + rune(0x342).str() }
			rune(0x1fd7) { result += rune(0x399).str() + rune(0x308).str() + rune(0x342).str() }
			rune(0x1fe2) { result += rune(0x3a5).str() + rune(0x308).str() + rune(0x300).str() }
			rune(0x1fe3) { result += rune(0x3a5).str() + rune(0x308).str() + rune(0x301).str() }
			rune(0x1fe4) { result += rune(0x3a1).str() + rune(0x313).str() }
			rune(0x1fe6) { result += rune(0x3a5).str() + rune(0x342).str() }
			rune(0x1fe7) { result += rune(0x3a5).str() + rune(0x308).str() + rune(0x342).str() }
			rune(0x1ff2) { result += rune(0x1ffa).str() + rune(0x399).str() }
			rune(0x1ff3) { result += rune(0x3a9).str() + rune(0x399).str() }
			rune(0x1ff4) { result += rune(0x38f).str() + rune(0x399).str() }
			rune(0x1ff6) { result += rune(0x3a9).str() + rune(0x342).str() }
			rune(0x1ff7) { result += rune(0x3a9).str() + rune(0x342).str() + rune(0x399).str() }
			rune(0x1ffc) { result += rune(0x3a9).str() + rune(0x399).str() }
			rune(0xfb00) { result += rune(0x46).str() + rune(0x46).str() }
			rune(0xfb01) { result += rune(0x46).str() + rune(0x49).str() }
			rune(0xfb02) { result += rune(0x46).str() + rune(0x4c).str() }
			rune(0xfb03) { result += rune(0x46).str() + rune(0x46).str() + rune(0x49).str() }
			rune(0xfb04) { result += rune(0x46).str() + rune(0x46).str() + rune(0x4c).str() }
			rune(0xfb05) { result += rune(0x53).str() + rune(0x54).str() }
			rune(0xfb06) { result += rune(0x53).str() + rune(0x54).str() }
			rune(0xfb13) { result += rune(0x544).str() + rune(0x546).str() }
			rune(0xfb14) { result += rune(0x544).str() + rune(0x535).str() }
			rune(0xfb15) { result += rune(0x544).str() + rune(0x53b).str() }
			rune(0xfb16) { result += rune(0x54e).str() + rune(0x546).str() }
			rune(0xfb17) { result += rune(0x544).str() + rune(0x53d).str() }
			else { result += utf8.to_upper(ch.str()) }
		}
	}
	return result
}

fn editing_lower(text string) string {
	chars := text.runes()
	mut result := ''
	for index, ch in chars {
		if ch == rune(0x03a3) {
			mut before := false
			mut after := false
			for i := index - 1; i >= 0; i-- {
				if editing_case_ignorable(chars[i]) { continue }
				before = editing_cased_property(chars[i])
				break
			}
			for i := index + 1; i < chars.len; i++ {
				if editing_case_ignorable(chars[i]) { continue }
				after = editing_cased_property(chars[i])
				break
			}
			result += if before && !after { rune(0x03c2).str() } else { rune(0x03c3).str() }
			continue
		}
		match ch {
			rune(0x130) { result += rune(0x69).str() + rune(0x307).str() }
			else { result += utf8.to_lower(ch.str()) }
		}
	}
	return result
}

fn editing_case_ignorable(ch rune) bool {
	value := int(ch)
	return value == 0x27
		|| value == 0x2e
		|| value == 0x3a
		|| value == 0x5e
		|| value == 0x60
		|| value == 0xa8
		|| value == 0xad
		|| value == 0xaf
		|| value == 0xb4
		|| (value >= 0xb7 && value <= 0xb8)
		|| (value >= 0x2b0 && value <= 0x36f)
		|| (value >= 0x374 && value <= 0x375)
		|| value == 0x37a
		|| (value >= 0x384 && value <= 0x385)
		|| value == 0x387
		|| (value >= 0x483 && value <= 0x489)
		|| value == 0x559
		|| value == 0x55f
		|| (value >= 0x591 && value <= 0x5bd)
		|| value == 0x5bf
		|| (value >= 0x5c1 && value <= 0x5c2)
		|| (value >= 0x5c4 && value <= 0x5c5)
		|| value == 0x5c7
		|| value == 0x5f4
		|| (value >= 0x600 && value <= 0x605)
		|| (value >= 0x610 && value <= 0x61a)
		|| value == 0x61c
		|| value == 0x640
		|| (value >= 0x64b && value <= 0x65f)
		|| value == 0x670
		|| (value >= 0x6d6 && value <= 0x6dd)
		|| (value >= 0x6df && value <= 0x6e8)
		|| (value >= 0x6ea && value <= 0x6ed)
		|| value == 0x70f
		|| value == 0x711
		|| (value >= 0x730 && value <= 0x74a)
		|| (value >= 0x7a6 && value <= 0x7b0)
		|| (value >= 0x7eb && value <= 0x7f5)
		|| value == 0x7fa
		|| value == 0x7fd
		|| (value >= 0x816 && value <= 0x82d)
		|| (value >= 0x859 && value <= 0x85b)
		|| value == 0x888
		|| (value >= 0x890 && value <= 0x891)
		|| (value >= 0x898 && value <= 0x89f)
		|| (value >= 0x8c9 && value <= 0x902)
		|| value == 0x93a
		|| value == 0x93c
		|| (value >= 0x941 && value <= 0x948)
		|| value == 0x94d
		|| (value >= 0x951 && value <= 0x957)
		|| (value >= 0x962 && value <= 0x963)
		|| value == 0x971
		|| value == 0x981
		|| value == 0x9bc
		|| (value >= 0x9c1 && value <= 0x9c4)
		|| value == 0x9cd
		|| (value >= 0x9e2 && value <= 0x9e3)
		|| value == 0x9fe
		|| (value >= 0xa01 && value <= 0xa02)
		|| value == 0xa3c
		|| (value >= 0xa41 && value <= 0xa42)
		|| (value >= 0xa47 && value <= 0xa48)
		|| (value >= 0xa4b && value <= 0xa4d)
		|| value == 0xa51
		|| (value >= 0xa70 && value <= 0xa71)
		|| value == 0xa75
		|| (value >= 0xa81 && value <= 0xa82)
		|| value == 0xabc
		|| (value >= 0xac1 && value <= 0xac5)
		|| (value >= 0xac7 && value <= 0xac8)
		|| value == 0xacd
		|| (value >= 0xae2 && value <= 0xae3)
		|| (value >= 0xafa && value <= 0xaff)
		|| value == 0xb01
		|| value == 0xb3c
		|| value == 0xb3f
		|| (value >= 0xb41 && value <= 0xb44)
		|| value == 0xb4d
		|| (value >= 0xb55 && value <= 0xb56)
		|| (value >= 0xb62 && value <= 0xb63)
		|| value == 0xb82
		|| value == 0xbc0
		|| value == 0xbcd
		|| value == 0xc00
		|| value == 0xc04
		|| value == 0xc3c
		|| (value >= 0xc3e && value <= 0xc40)
		|| (value >= 0xc46 && value <= 0xc48)
		|| (value >= 0xc4a && value <= 0xc4d)
		|| (value >= 0xc55 && value <= 0xc56)
		|| (value >= 0xc62 && value <= 0xc63)
		|| value == 0xc81
		|| value == 0xcbc
		|| value == 0xcbf
		|| value == 0xcc6
		|| (value >= 0xccc && value <= 0xccd)
		|| (value >= 0xce2 && value <= 0xce3)
		|| (value >= 0xd00 && value <= 0xd01)
		|| (value >= 0xd3b && value <= 0xd3c)
		|| (value >= 0xd41 && value <= 0xd44)
		|| value == 0xd4d
		|| (value >= 0xd62 && value <= 0xd63)
		|| value == 0xd81
		|| value == 0xdca
		|| (value >= 0xdd2 && value <= 0xdd4)
		|| value == 0xdd6
		|| value == 0xe31
		|| (value >= 0xe34 && value <= 0xe3a)
		|| (value >= 0xe46 && value <= 0xe4e)
		|| value == 0xeb1
		|| (value >= 0xeb4 && value <= 0xebc)
		|| value == 0xec6
		|| (value >= 0xec8 && value <= 0xece)
		|| (value >= 0xf18 && value <= 0xf19)
		|| value == 0xf35
		|| value == 0xf37
		|| value == 0xf39
		|| (value >= 0xf71 && value <= 0xf7e)
		|| (value >= 0xf80 && value <= 0xf84)
		|| (value >= 0xf86 && value <= 0xf87)
		|| (value >= 0xf8d && value <= 0xf97)
		|| (value >= 0xf99 && value <= 0xfbc)
		|| value == 0xfc6
		|| (value >= 0x102d && value <= 0x1030)
		|| (value >= 0x1032 && value <= 0x1037)
		|| (value >= 0x1039 && value <= 0x103a)
		|| (value >= 0x103d && value <= 0x103e)
		|| (value >= 0x1058 && value <= 0x1059)
		|| (value >= 0x105e && value <= 0x1060)
		|| (value >= 0x1071 && value <= 0x1074)
		|| value == 0x1082
		|| (value >= 0x1085 && value <= 0x1086)
		|| value == 0x108d
		|| value == 0x109d
		|| value == 0x10fc
		|| (value >= 0x135d && value <= 0x135f)
		|| (value >= 0x1712 && value <= 0x1714)
		|| (value >= 0x1732 && value <= 0x1733)
		|| (value >= 0x1752 && value <= 0x1753)
		|| (value >= 0x1772 && value <= 0x1773)
		|| (value >= 0x17b4 && value <= 0x17b5)
		|| (value >= 0x17b7 && value <= 0x17bd)
		|| value == 0x17c6
		|| (value >= 0x17c9 && value <= 0x17d3)
		|| value == 0x17d7
		|| value == 0x17dd
		|| (value >= 0x180b && value <= 0x180f)
		|| value == 0x1843
		|| (value >= 0x1885 && value <= 0x1886)
		|| value == 0x18a9
		|| (value >= 0x1920 && value <= 0x1922)
		|| (value >= 0x1927 && value <= 0x1928)
		|| value == 0x1932
		|| (value >= 0x1939 && value <= 0x193b)
		|| (value >= 0x1a17 && value <= 0x1a18)
		|| value == 0x1a1b
		|| value == 0x1a56
		|| (value >= 0x1a58 && value <= 0x1a5e)
		|| value == 0x1a60
		|| value == 0x1a62
		|| (value >= 0x1a65 && value <= 0x1a6c)
		|| (value >= 0x1a73 && value <= 0x1a7c)
		|| value == 0x1a7f
		|| value == 0x1aa7
		|| (value >= 0x1ab0 && value <= 0x1ace)
		|| (value >= 0x1b00 && value <= 0x1b03)
		|| value == 0x1b34
		|| (value >= 0x1b36 && value <= 0x1b3a)
		|| value == 0x1b3c
		|| value == 0x1b42
		|| (value >= 0x1b6b && value <= 0x1b73)
		|| (value >= 0x1b80 && value <= 0x1b81)
		|| (value >= 0x1ba2 && value <= 0x1ba5)
		|| (value >= 0x1ba8 && value <= 0x1ba9)
		|| (value >= 0x1bab && value <= 0x1bad)
		|| value == 0x1be6
		|| (value >= 0x1be8 && value <= 0x1be9)
		|| value == 0x1bed
		|| (value >= 0x1bef && value <= 0x1bf1)
		|| (value >= 0x1c2c && value <= 0x1c33)
		|| (value >= 0x1c36 && value <= 0x1c37)
		|| (value >= 0x1c78 && value <= 0x1c7d)
		|| (value >= 0x1cd0 && value <= 0x1cd2)
		|| (value >= 0x1cd4 && value <= 0x1ce0)
		|| (value >= 0x1ce2 && value <= 0x1ce8)
		|| value == 0x1ced
		|| value == 0x1cf4
		|| (value >= 0x1cf8 && value <= 0x1cf9)
		|| (value >= 0x1d2c && value <= 0x1d6a)
		|| value == 0x1d78
		|| (value >= 0x1d9b && value <= 0x1dff)
		|| value == 0x1fbd
		|| (value >= 0x1fbf && value <= 0x1fc1)
		|| (value >= 0x1fcd && value <= 0x1fcf)
		|| (value >= 0x1fdd && value <= 0x1fdf)
		|| (value >= 0x1fed && value <= 0x1fef)
		|| (value >= 0x1ffd && value <= 0x1ffe)
		|| (value >= 0x200b && value <= 0x200f)
		|| value == 0x2019
		|| value == 0x2024
		|| value == 0x2027
		|| (value >= 0x202a && value <= 0x202e)
		|| (value >= 0x2060 && value <= 0x2064)
		|| (value >= 0x2066 && value <= 0x206f)
		|| value == 0x2071
		|| value == 0x207f
		|| (value >= 0x2090 && value <= 0x209c)
		|| (value >= 0x20d0 && value <= 0x20f0)
		|| (value >= 0x2c7c && value <= 0x2c7d)
		|| (value >= 0x2cef && value <= 0x2cf1)
		|| value == 0x2d6f
		|| value == 0x2d7f
		|| (value >= 0x2de0 && value <= 0x2dff)
		|| value == 0x2e2f
		|| value == 0x3005
		|| (value >= 0x302a && value <= 0x302d)
		|| (value >= 0x3031 && value <= 0x3035)
		|| value == 0x303b
		|| (value >= 0x3099 && value <= 0x309e)
		|| (value >= 0x30fc && value <= 0x30fe)
		|| value == 0xa015
		|| (value >= 0xa4f8 && value <= 0xa4fd)
		|| value == 0xa60c
		|| (value >= 0xa66f && value <= 0xa672)
		|| (value >= 0xa674 && value <= 0xa67d)
		|| value == 0xa67f
		|| (value >= 0xa69c && value <= 0xa69f)
		|| (value >= 0xa6f0 && value <= 0xa6f1)
		|| (value >= 0xa700 && value <= 0xa721)
		|| value == 0xa770
		|| (value >= 0xa788 && value <= 0xa78a)
		|| (value >= 0xa7f2 && value <= 0xa7f4)
		|| (value >= 0xa7f8 && value <= 0xa7f9)
		|| value == 0xa802
		|| value == 0xa806
		|| value == 0xa80b
		|| (value >= 0xa825 && value <= 0xa826)
		|| value == 0xa82c
		|| (value >= 0xa8c4 && value <= 0xa8c5)
		|| (value >= 0xa8e0 && value <= 0xa8f1)
		|| value == 0xa8ff
		|| (value >= 0xa926 && value <= 0xa92d)
		|| (value >= 0xa947 && value <= 0xa951)
		|| (value >= 0xa980 && value <= 0xa982)
		|| value == 0xa9b3
		|| (value >= 0xa9b6 && value <= 0xa9b9)
		|| (value >= 0xa9bc && value <= 0xa9bd)
		|| value == 0xa9cf
		|| (value >= 0xa9e5 && value <= 0xa9e6)
		|| (value >= 0xaa29 && value <= 0xaa2e)
		|| (value >= 0xaa31 && value <= 0xaa32)
		|| (value >= 0xaa35 && value <= 0xaa36)
		|| value == 0xaa43
		|| value == 0xaa4c
		|| value == 0xaa70
		|| value == 0xaa7c
		|| value == 0xaab0
		|| (value >= 0xaab2 && value <= 0xaab4)
		|| (value >= 0xaab7 && value <= 0xaab8)
		|| (value >= 0xaabe && value <= 0xaabf)
		|| value == 0xaac1
		|| value == 0xaadd
		|| (value >= 0xaaec && value <= 0xaaed)
		|| (value >= 0xaaf3 && value <= 0xaaf4)
		|| value == 0xaaf6
		|| (value >= 0xab5b && value <= 0xab5f)
		|| (value >= 0xab69 && value <= 0xab6b)
		|| value == 0xabe5
		|| value == 0xabe8
		|| value == 0xabed
		|| value == 0xfb1e
		|| (value >= 0xfbb2 && value <= 0xfbc2)
		|| (value >= 0xfe00 && value <= 0xfe0f)
		|| value == 0xfe13
		|| (value >= 0xfe20 && value <= 0xfe2f)
		|| value == 0xfe52
		|| value == 0xfe55
		|| value == 0xfeff
		|| value == 0xff07
		|| value == 0xff0e
		|| value == 0xff1a
		|| value == 0xff3e
		|| value == 0xff40
		|| value == 0xff70
		|| (value >= 0xff9e && value <= 0xff9f)
		|| value == 0xffe3
		|| (value >= 0xfff9 && value <= 0xfffb)
		|| value == 0x101fd
		|| value == 0x102e0
		|| (value >= 0x10376 && value <= 0x1037a)
		|| (value >= 0x10780 && value <= 0x10785)
		|| (value >= 0x10787 && value <= 0x107b0)
		|| (value >= 0x107b2 && value <= 0x107ba)
		|| (value >= 0x10a01 && value <= 0x10a03)
		|| (value >= 0x10a05 && value <= 0x10a06)
		|| (value >= 0x10a0c && value <= 0x10a0f)
		|| (value >= 0x10a38 && value <= 0x10a3a)
		|| value == 0x10a3f
		|| (value >= 0x10ae5 && value <= 0x10ae6)
		|| (value >= 0x10d24 && value <= 0x10d27)
		|| (value >= 0x10eab && value <= 0x10eac)
		|| (value >= 0x10efd && value <= 0x10eff)
		|| (value >= 0x10f46 && value <= 0x10f50)
		|| (value >= 0x10f82 && value <= 0x10f85)
		|| value == 0x11001
		|| (value >= 0x11038 && value <= 0x11046)
		|| value == 0x11070
		|| (value >= 0x11073 && value <= 0x11074)
		|| (value >= 0x1107f && value <= 0x11081)
		|| (value >= 0x110b3 && value <= 0x110b6)
		|| (value >= 0x110b9 && value <= 0x110ba)
		|| value == 0x110bd
		|| value == 0x110c2
		|| value == 0x110cd
		|| (value >= 0x11100 && value <= 0x11102)
		|| (value >= 0x11127 && value <= 0x1112b)
		|| (value >= 0x1112d && value <= 0x11134)
		|| value == 0x11173
		|| (value >= 0x11180 && value <= 0x11181)
		|| (value >= 0x111b6 && value <= 0x111be)
		|| (value >= 0x111c9 && value <= 0x111cc)
		|| value == 0x111cf
		|| (value >= 0x1122f && value <= 0x11231)
		|| value == 0x11234
		|| (value >= 0x11236 && value <= 0x11237)
		|| value == 0x1123e
		|| value == 0x11241
		|| value == 0x112df
		|| (value >= 0x112e3 && value <= 0x112ea)
		|| (value >= 0x11300 && value <= 0x11301)
		|| (value >= 0x1133b && value <= 0x1133c)
		|| value == 0x11340
		|| (value >= 0x11366 && value <= 0x1136c)
		|| (value >= 0x11370 && value <= 0x11374)
		|| (value >= 0x11438 && value <= 0x1143f)
		|| (value >= 0x11442 && value <= 0x11444)
		|| value == 0x11446
		|| value == 0x1145e
		|| (value >= 0x114b3 && value <= 0x114b8)
		|| value == 0x114ba
		|| (value >= 0x114bf && value <= 0x114c0)
		|| (value >= 0x114c2 && value <= 0x114c3)
		|| (value >= 0x115b2 && value <= 0x115b5)
		|| (value >= 0x115bc && value <= 0x115bd)
		|| (value >= 0x115bf && value <= 0x115c0)
		|| (value >= 0x115dc && value <= 0x115dd)
		|| (value >= 0x11633 && value <= 0x1163a)
		|| value == 0x1163d
		|| (value >= 0x1163f && value <= 0x11640)
		|| value == 0x116ab
		|| value == 0x116ad
		|| (value >= 0x116b0 && value <= 0x116b5)
		|| value == 0x116b7
		|| (value >= 0x1171d && value <= 0x1171f)
		|| (value >= 0x11722 && value <= 0x11725)
		|| (value >= 0x11727 && value <= 0x1172b)
		|| (value >= 0x1182f && value <= 0x11837)
		|| (value >= 0x11839 && value <= 0x1183a)
		|| (value >= 0x1193b && value <= 0x1193c)
		|| value == 0x1193e
		|| value == 0x11943
		|| (value >= 0x119d4 && value <= 0x119d7)
		|| (value >= 0x119da && value <= 0x119db)
		|| value == 0x119e0
		|| (value >= 0x11a01 && value <= 0x11a0a)
		|| (value >= 0x11a33 && value <= 0x11a38)
		|| (value >= 0x11a3b && value <= 0x11a3e)
		|| value == 0x11a47
		|| (value >= 0x11a51 && value <= 0x11a56)
		|| (value >= 0x11a59 && value <= 0x11a5b)
		|| (value >= 0x11a8a && value <= 0x11a96)
		|| (value >= 0x11a98 && value <= 0x11a99)
		|| (value >= 0x11c30 && value <= 0x11c36)
		|| (value >= 0x11c38 && value <= 0x11c3d)
		|| value == 0x11c3f
		|| (value >= 0x11c92 && value <= 0x11ca7)
		|| (value >= 0x11caa && value <= 0x11cb0)
		|| (value >= 0x11cb2 && value <= 0x11cb3)
		|| (value >= 0x11cb5 && value <= 0x11cb6)
		|| (value >= 0x11d31 && value <= 0x11d36)
		|| value == 0x11d3a
		|| (value >= 0x11d3c && value <= 0x11d3d)
		|| (value >= 0x11d3f && value <= 0x11d45)
		|| value == 0x11d47
		|| (value >= 0x11d90 && value <= 0x11d91)
		|| value == 0x11d95
		|| value == 0x11d97
		|| (value >= 0x11ef3 && value <= 0x11ef4)
		|| (value >= 0x11f00 && value <= 0x11f01)
		|| (value >= 0x11f36 && value <= 0x11f3a)
		|| value == 0x11f40
		|| value == 0x11f42
		|| (value >= 0x13430 && value <= 0x13440)
		|| (value >= 0x13447 && value <= 0x13455)
		|| (value >= 0x16af0 && value <= 0x16af4)
		|| (value >= 0x16b30 && value <= 0x16b36)
		|| (value >= 0x16b40 && value <= 0x16b43)
		|| value == 0x16f4f
		|| (value >= 0x16f8f && value <= 0x16f9f)
		|| (value >= 0x16fe0 && value <= 0x16fe1)
		|| (value >= 0x16fe3 && value <= 0x16fe4)
		|| (value >= 0x1aff0 && value <= 0x1aff3)
		|| (value >= 0x1aff5 && value <= 0x1affb)
		|| (value >= 0x1affd && value <= 0x1affe)
		|| (value >= 0x1bc9d && value <= 0x1bc9e)
		|| (value >= 0x1bca0 && value <= 0x1bca3)
		|| (value >= 0x1cf00 && value <= 0x1cf2d)
		|| (value >= 0x1cf30 && value <= 0x1cf46)
		|| (value >= 0x1d167 && value <= 0x1d169)
		|| (value >= 0x1d173 && value <= 0x1d182)
		|| (value >= 0x1d185 && value <= 0x1d18b)
		|| (value >= 0x1d1aa && value <= 0x1d1ad)
		|| (value >= 0x1d242 && value <= 0x1d244)
		|| (value >= 0x1da00 && value <= 0x1da36)
		|| (value >= 0x1da3b && value <= 0x1da6c)
		|| value == 0x1da75
		|| value == 0x1da84
		|| (value >= 0x1da9b && value <= 0x1da9f)
		|| (value >= 0x1daa1 && value <= 0x1daaf)
		|| (value >= 0x1e000 && value <= 0x1e006)
		|| (value >= 0x1e008 && value <= 0x1e018)
		|| (value >= 0x1e01b && value <= 0x1e021)
		|| (value >= 0x1e023 && value <= 0x1e024)
		|| (value >= 0x1e026 && value <= 0x1e02a)
		|| (value >= 0x1e030 && value <= 0x1e06d)
		|| value == 0x1e08f
		|| (value >= 0x1e130 && value <= 0x1e13d)
		|| value == 0x1e2ae
		|| (value >= 0x1e2ec && value <= 0x1e2ef)
		|| (value >= 0x1e4eb && value <= 0x1e4ef)
		|| (value >= 0x1e8d0 && value <= 0x1e8d6)
		|| (value >= 0x1e944 && value <= 0x1e94b)
		|| (value >= 0x1f3fb && value <= 0x1f3ff)
		|| value == 0xe0001
		|| (value >= 0xe0020 && value <= 0xe007f)
		|| (value >= 0xe0100 && value <= 0xe01ef)
}

fn editing_uppercase_property(ch rune) bool {
	value := int(ch)
	return (value >= 0x41 && value <= 0x5a)
		|| (value >= 0xc0 && value <= 0xd6)
		|| (value >= 0xd8 && value <= 0xde)
		|| value == 0x100
		|| value == 0x102
		|| value == 0x104
		|| value == 0x106
		|| value == 0x108
		|| value == 0x10a
		|| value == 0x10c
		|| value == 0x10e
		|| value == 0x110
		|| value == 0x112
		|| value == 0x114
		|| value == 0x116
		|| value == 0x118
		|| value == 0x11a
		|| value == 0x11c
		|| value == 0x11e
		|| value == 0x120
		|| value == 0x122
		|| value == 0x124
		|| value == 0x126
		|| value == 0x128
		|| value == 0x12a
		|| value == 0x12c
		|| value == 0x12e
		|| value == 0x130
		|| value == 0x132
		|| value == 0x134
		|| value == 0x136
		|| value == 0x139
		|| value == 0x13b
		|| value == 0x13d
		|| value == 0x13f
		|| value == 0x141
		|| value == 0x143
		|| value == 0x145
		|| value == 0x147
		|| value == 0x14a
		|| value == 0x14c
		|| value == 0x14e
		|| value == 0x150
		|| value == 0x152
		|| value == 0x154
		|| value == 0x156
		|| value == 0x158
		|| value == 0x15a
		|| value == 0x15c
		|| value == 0x15e
		|| value == 0x160
		|| value == 0x162
		|| value == 0x164
		|| value == 0x166
		|| value == 0x168
		|| value == 0x16a
		|| value == 0x16c
		|| value == 0x16e
		|| value == 0x170
		|| value == 0x172
		|| value == 0x174
		|| value == 0x176
		|| (value >= 0x178 && value <= 0x179)
		|| value == 0x17b
		|| value == 0x17d
		|| (value >= 0x181 && value <= 0x182)
		|| value == 0x184
		|| (value >= 0x186 && value <= 0x187)
		|| (value >= 0x189 && value <= 0x18b)
		|| (value >= 0x18e && value <= 0x191)
		|| (value >= 0x193 && value <= 0x194)
		|| (value >= 0x196 && value <= 0x198)
		|| (value >= 0x19c && value <= 0x19d)
		|| (value >= 0x19f && value <= 0x1a0)
		|| value == 0x1a2
		|| value == 0x1a4
		|| (value >= 0x1a6 && value <= 0x1a7)
		|| value == 0x1a9
		|| value == 0x1ac
		|| (value >= 0x1ae && value <= 0x1af)
		|| (value >= 0x1b1 && value <= 0x1b3)
		|| value == 0x1b5
		|| (value >= 0x1b7 && value <= 0x1b8)
		|| value == 0x1bc
		|| value == 0x1c4
		|| value == 0x1c7
		|| value == 0x1ca
		|| value == 0x1cd
		|| value == 0x1cf
		|| value == 0x1d1
		|| value == 0x1d3
		|| value == 0x1d5
		|| value == 0x1d7
		|| value == 0x1d9
		|| value == 0x1db
		|| value == 0x1de
		|| value == 0x1e0
		|| value == 0x1e2
		|| value == 0x1e4
		|| value == 0x1e6
		|| value == 0x1e8
		|| value == 0x1ea
		|| value == 0x1ec
		|| value == 0x1ee
		|| value == 0x1f1
		|| value == 0x1f4
		|| (value >= 0x1f6 && value <= 0x1f8)
		|| value == 0x1fa
		|| value == 0x1fc
		|| value == 0x1fe
		|| value == 0x200
		|| value == 0x202
		|| value == 0x204
		|| value == 0x206
		|| value == 0x208
		|| value == 0x20a
		|| value == 0x20c
		|| value == 0x20e
		|| value == 0x210
		|| value == 0x212
		|| value == 0x214
		|| value == 0x216
		|| value == 0x218
		|| value == 0x21a
		|| value == 0x21c
		|| value == 0x21e
		|| value == 0x220
		|| value == 0x222
		|| value == 0x224
		|| value == 0x226
		|| value == 0x228
		|| value == 0x22a
		|| value == 0x22c
		|| value == 0x22e
		|| value == 0x230
		|| value == 0x232
		|| (value >= 0x23a && value <= 0x23b)
		|| (value >= 0x23d && value <= 0x23e)
		|| value == 0x241
		|| (value >= 0x243 && value <= 0x246)
		|| value == 0x248
		|| value == 0x24a
		|| value == 0x24c
		|| value == 0x24e
		|| value == 0x370
		|| value == 0x372
		|| value == 0x376
		|| value == 0x37f
		|| value == 0x386
		|| (value >= 0x388 && value <= 0x38a)
		|| value == 0x38c
		|| (value >= 0x38e && value <= 0x38f)
		|| (value >= 0x391 && value <= 0x3a1)
		|| (value >= 0x3a3 && value <= 0x3ab)
		|| value == 0x3cf
		|| (value >= 0x3d2 && value <= 0x3d4)
		|| value == 0x3d8
		|| value == 0x3da
		|| value == 0x3dc
		|| value == 0x3de
		|| value == 0x3e0
		|| value == 0x3e2
		|| value == 0x3e4
		|| value == 0x3e6
		|| value == 0x3e8
		|| value == 0x3ea
		|| value == 0x3ec
		|| value == 0x3ee
		|| value == 0x3f4
		|| value == 0x3f7
		|| (value >= 0x3f9 && value <= 0x3fa)
		|| (value >= 0x3fd && value <= 0x42f)
		|| value == 0x460
		|| value == 0x462
		|| value == 0x464
		|| value == 0x466
		|| value == 0x468
		|| value == 0x46a
		|| value == 0x46c
		|| value == 0x46e
		|| value == 0x470
		|| value == 0x472
		|| value == 0x474
		|| value == 0x476
		|| value == 0x478
		|| value == 0x47a
		|| value == 0x47c
		|| value == 0x47e
		|| value == 0x480
		|| value == 0x48a
		|| value == 0x48c
		|| value == 0x48e
		|| value == 0x490
		|| value == 0x492
		|| value == 0x494
		|| value == 0x496
		|| value == 0x498
		|| value == 0x49a
		|| value == 0x49c
		|| value == 0x49e
		|| value == 0x4a0
		|| value == 0x4a2
		|| value == 0x4a4
		|| value == 0x4a6
		|| value == 0x4a8
		|| value == 0x4aa
		|| value == 0x4ac
		|| value == 0x4ae
		|| value == 0x4b0
		|| value == 0x4b2
		|| value == 0x4b4
		|| value == 0x4b6
		|| value == 0x4b8
		|| value == 0x4ba
		|| value == 0x4bc
		|| value == 0x4be
		|| (value >= 0x4c0 && value <= 0x4c1)
		|| value == 0x4c3
		|| value == 0x4c5
		|| value == 0x4c7
		|| value == 0x4c9
		|| value == 0x4cb
		|| value == 0x4cd
		|| value == 0x4d0
		|| value == 0x4d2
		|| value == 0x4d4
		|| value == 0x4d6
		|| value == 0x4d8
		|| value == 0x4da
		|| value == 0x4dc
		|| value == 0x4de
		|| value == 0x4e0
		|| value == 0x4e2
		|| value == 0x4e4
		|| value == 0x4e6
		|| value == 0x4e8
		|| value == 0x4ea
		|| value == 0x4ec
		|| value == 0x4ee
		|| value == 0x4f0
		|| value == 0x4f2
		|| value == 0x4f4
		|| value == 0x4f6
		|| value == 0x4f8
		|| value == 0x4fa
		|| value == 0x4fc
		|| value == 0x4fe
		|| value == 0x500
		|| value == 0x502
		|| value == 0x504
		|| value == 0x506
		|| value == 0x508
		|| value == 0x50a
		|| value == 0x50c
		|| value == 0x50e
		|| value == 0x510
		|| value == 0x512
		|| value == 0x514
		|| value == 0x516
		|| value == 0x518
		|| value == 0x51a
		|| value == 0x51c
		|| value == 0x51e
		|| value == 0x520
		|| value == 0x522
		|| value == 0x524
		|| value == 0x526
		|| value == 0x528
		|| value == 0x52a
		|| value == 0x52c
		|| value == 0x52e
		|| (value >= 0x531 && value <= 0x556)
		|| (value >= 0x10a0 && value <= 0x10c5)
		|| value == 0x10c7
		|| value == 0x10cd
		|| (value >= 0x13a0 && value <= 0x13f5)
		|| (value >= 0x1c90 && value <= 0x1cba)
		|| (value >= 0x1cbd && value <= 0x1cbf)
		|| value == 0x1e00
		|| value == 0x1e02
		|| value == 0x1e04
		|| value == 0x1e06
		|| value == 0x1e08
		|| value == 0x1e0a
		|| value == 0x1e0c
		|| value == 0x1e0e
		|| value == 0x1e10
		|| value == 0x1e12
		|| value == 0x1e14
		|| value == 0x1e16
		|| value == 0x1e18
		|| value == 0x1e1a
		|| value == 0x1e1c
		|| value == 0x1e1e
		|| value == 0x1e20
		|| value == 0x1e22
		|| value == 0x1e24
		|| value == 0x1e26
		|| value == 0x1e28
		|| value == 0x1e2a
		|| value == 0x1e2c
		|| value == 0x1e2e
		|| value == 0x1e30
		|| value == 0x1e32
		|| value == 0x1e34
		|| value == 0x1e36
		|| value == 0x1e38
		|| value == 0x1e3a
		|| value == 0x1e3c
		|| value == 0x1e3e
		|| value == 0x1e40
		|| value == 0x1e42
		|| value == 0x1e44
		|| value == 0x1e46
		|| value == 0x1e48
		|| value == 0x1e4a
		|| value == 0x1e4c
		|| value == 0x1e4e
		|| value == 0x1e50
		|| value == 0x1e52
		|| value == 0x1e54
		|| value == 0x1e56
		|| value == 0x1e58
		|| value == 0x1e5a
		|| value == 0x1e5c
		|| value == 0x1e5e
		|| value == 0x1e60
		|| value == 0x1e62
		|| value == 0x1e64
		|| value == 0x1e66
		|| value == 0x1e68
		|| value == 0x1e6a
		|| value == 0x1e6c
		|| value == 0x1e6e
		|| value == 0x1e70
		|| value == 0x1e72
		|| value == 0x1e74
		|| value == 0x1e76
		|| value == 0x1e78
		|| value == 0x1e7a
		|| value == 0x1e7c
		|| value == 0x1e7e
		|| value == 0x1e80
		|| value == 0x1e82
		|| value == 0x1e84
		|| value == 0x1e86
		|| value == 0x1e88
		|| value == 0x1e8a
		|| value == 0x1e8c
		|| value == 0x1e8e
		|| value == 0x1e90
		|| value == 0x1e92
		|| value == 0x1e94
		|| value == 0x1e9e
		|| value == 0x1ea0
		|| value == 0x1ea2
		|| value == 0x1ea4
		|| value == 0x1ea6
		|| value == 0x1ea8
		|| value == 0x1eaa
		|| value == 0x1eac
		|| value == 0x1eae
		|| value == 0x1eb0
		|| value == 0x1eb2
		|| value == 0x1eb4
		|| value == 0x1eb6
		|| value == 0x1eb8
		|| value == 0x1eba
		|| value == 0x1ebc
		|| value == 0x1ebe
		|| value == 0x1ec0
		|| value == 0x1ec2
		|| value == 0x1ec4
		|| value == 0x1ec6
		|| value == 0x1ec8
		|| value == 0x1eca
		|| value == 0x1ecc
		|| value == 0x1ece
		|| value == 0x1ed0
		|| value == 0x1ed2
		|| value == 0x1ed4
		|| value == 0x1ed6
		|| value == 0x1ed8
		|| value == 0x1eda
		|| value == 0x1edc
		|| value == 0x1ede
		|| value == 0x1ee0
		|| value == 0x1ee2
		|| value == 0x1ee4
		|| value == 0x1ee6
		|| value == 0x1ee8
		|| value == 0x1eea
		|| value == 0x1eec
		|| value == 0x1eee
		|| value == 0x1ef0
		|| value == 0x1ef2
		|| value == 0x1ef4
		|| value == 0x1ef6
		|| value == 0x1ef8
		|| value == 0x1efa
		|| value == 0x1efc
		|| value == 0x1efe
		|| (value >= 0x1f08 && value <= 0x1f0f)
		|| (value >= 0x1f18 && value <= 0x1f1d)
		|| (value >= 0x1f28 && value <= 0x1f2f)
		|| (value >= 0x1f38 && value <= 0x1f3f)
		|| (value >= 0x1f48 && value <= 0x1f4d)
		|| value == 0x1f59
		|| value == 0x1f5b
		|| value == 0x1f5d
		|| value == 0x1f5f
		|| (value >= 0x1f68 && value <= 0x1f6f)
		|| (value >= 0x1fb8 && value <= 0x1fbb)
		|| (value >= 0x1fc8 && value <= 0x1fcb)
		|| (value >= 0x1fd8 && value <= 0x1fdb)
		|| (value >= 0x1fe8 && value <= 0x1fec)
		|| (value >= 0x1ff8 && value <= 0x1ffb)
		|| value == 0x2102
		|| value == 0x2107
		|| (value >= 0x210b && value <= 0x210d)
		|| (value >= 0x2110 && value <= 0x2112)
		|| value == 0x2115
		|| (value >= 0x2119 && value <= 0x211d)
		|| value == 0x2124
		|| value == 0x2126
		|| value == 0x2128
		|| (value >= 0x212a && value <= 0x212d)
		|| (value >= 0x2130 && value <= 0x2133)
		|| (value >= 0x213e && value <= 0x213f)
		|| value == 0x2145
		|| (value >= 0x2160 && value <= 0x216f)
		|| value == 0x2183
		|| (value >= 0x24b6 && value <= 0x24cf)
		|| (value >= 0x2c00 && value <= 0x2c2f)
		|| value == 0x2c60
		|| (value >= 0x2c62 && value <= 0x2c64)
		|| value == 0x2c67
		|| value == 0x2c69
		|| value == 0x2c6b
		|| (value >= 0x2c6d && value <= 0x2c70)
		|| value == 0x2c72
		|| value == 0x2c75
		|| (value >= 0x2c7e && value <= 0x2c80)
		|| value == 0x2c82
		|| value == 0x2c84
		|| value == 0x2c86
		|| value == 0x2c88
		|| value == 0x2c8a
		|| value == 0x2c8c
		|| value == 0x2c8e
		|| value == 0x2c90
		|| value == 0x2c92
		|| value == 0x2c94
		|| value == 0x2c96
		|| value == 0x2c98
		|| value == 0x2c9a
		|| value == 0x2c9c
		|| value == 0x2c9e
		|| value == 0x2ca0
		|| value == 0x2ca2
		|| value == 0x2ca4
		|| value == 0x2ca6
		|| value == 0x2ca8
		|| value == 0x2caa
		|| value == 0x2cac
		|| value == 0x2cae
		|| value == 0x2cb0
		|| value == 0x2cb2
		|| value == 0x2cb4
		|| value == 0x2cb6
		|| value == 0x2cb8
		|| value == 0x2cba
		|| value == 0x2cbc
		|| value == 0x2cbe
		|| value == 0x2cc0
		|| value == 0x2cc2
		|| value == 0x2cc4
		|| value == 0x2cc6
		|| value == 0x2cc8
		|| value == 0x2cca
		|| value == 0x2ccc
		|| value == 0x2cce
		|| value == 0x2cd0
		|| value == 0x2cd2
		|| value == 0x2cd4
		|| value == 0x2cd6
		|| value == 0x2cd8
		|| value == 0x2cda
		|| value == 0x2cdc
		|| value == 0x2cde
		|| value == 0x2ce0
		|| value == 0x2ce2
		|| value == 0x2ceb
		|| value == 0x2ced
		|| value == 0x2cf2
		|| value == 0xa640
		|| value == 0xa642
		|| value == 0xa644
		|| value == 0xa646
		|| value == 0xa648
		|| value == 0xa64a
		|| value == 0xa64c
		|| value == 0xa64e
		|| value == 0xa650
		|| value == 0xa652
		|| value == 0xa654
		|| value == 0xa656
		|| value == 0xa658
		|| value == 0xa65a
		|| value == 0xa65c
		|| value == 0xa65e
		|| value == 0xa660
		|| value == 0xa662
		|| value == 0xa664
		|| value == 0xa666
		|| value == 0xa668
		|| value == 0xa66a
		|| value == 0xa66c
		|| value == 0xa680
		|| value == 0xa682
		|| value == 0xa684
		|| value == 0xa686
		|| value == 0xa688
		|| value == 0xa68a
		|| value == 0xa68c
		|| value == 0xa68e
		|| value == 0xa690
		|| value == 0xa692
		|| value == 0xa694
		|| value == 0xa696
		|| value == 0xa698
		|| value == 0xa69a
		|| value == 0xa722
		|| value == 0xa724
		|| value == 0xa726
		|| value == 0xa728
		|| value == 0xa72a
		|| value == 0xa72c
		|| value == 0xa72e
		|| value == 0xa732
		|| value == 0xa734
		|| value == 0xa736
		|| value == 0xa738
		|| value == 0xa73a
		|| value == 0xa73c
		|| value == 0xa73e
		|| value == 0xa740
		|| value == 0xa742
		|| value == 0xa744
		|| value == 0xa746
		|| value == 0xa748
		|| value == 0xa74a
		|| value == 0xa74c
		|| value == 0xa74e
		|| value == 0xa750
		|| value == 0xa752
		|| value == 0xa754
		|| value == 0xa756
		|| value == 0xa758
		|| value == 0xa75a
		|| value == 0xa75c
		|| value == 0xa75e
		|| value == 0xa760
		|| value == 0xa762
		|| value == 0xa764
		|| value == 0xa766
		|| value == 0xa768
		|| value == 0xa76a
		|| value == 0xa76c
		|| value == 0xa76e
		|| value == 0xa779
		|| value == 0xa77b
		|| (value >= 0xa77d && value <= 0xa77e)
		|| value == 0xa780
		|| value == 0xa782
		|| value == 0xa784
		|| value == 0xa786
		|| value == 0xa78b
		|| value == 0xa78d
		|| value == 0xa790
		|| value == 0xa792
		|| value == 0xa796
		|| value == 0xa798
		|| value == 0xa79a
		|| value == 0xa79c
		|| value == 0xa79e
		|| value == 0xa7a0
		|| value == 0xa7a2
		|| value == 0xa7a4
		|| value == 0xa7a6
		|| value == 0xa7a8
		|| (value >= 0xa7aa && value <= 0xa7ae)
		|| (value >= 0xa7b0 && value <= 0xa7b4)
		|| value == 0xa7b6
		|| value == 0xa7b8
		|| value == 0xa7ba
		|| value == 0xa7bc
		|| value == 0xa7be
		|| value == 0xa7c0
		|| value == 0xa7c2
		|| (value >= 0xa7c4 && value <= 0xa7c7)
		|| value == 0xa7c9
		|| value == 0xa7d0
		|| value == 0xa7d6
		|| value == 0xa7d8
		|| value == 0xa7f5
		|| (value >= 0xff21 && value <= 0xff3a)
		|| (value >= 0x10400 && value <= 0x10427)
		|| (value >= 0x104b0 && value <= 0x104d3)
		|| (value >= 0x10570 && value <= 0x1057a)
		|| (value >= 0x1057c && value <= 0x1058a)
		|| (value >= 0x1058c && value <= 0x10592)
		|| (value >= 0x10594 && value <= 0x10595)
		|| (value >= 0x10c80 && value <= 0x10cb2)
		|| (value >= 0x118a0 && value <= 0x118bf)
		|| (value >= 0x16e40 && value <= 0x16e5f)
		|| (value >= 0x1d400 && value <= 0x1d419)
		|| (value >= 0x1d434 && value <= 0x1d44d)
		|| (value >= 0x1d468 && value <= 0x1d481)
		|| value == 0x1d49c
		|| (value >= 0x1d49e && value <= 0x1d49f)
		|| value == 0x1d4a2
		|| (value >= 0x1d4a5 && value <= 0x1d4a6)
		|| (value >= 0x1d4a9 && value <= 0x1d4ac)
		|| (value >= 0x1d4ae && value <= 0x1d4b5)
		|| (value >= 0x1d4d0 && value <= 0x1d4e9)
		|| (value >= 0x1d504 && value <= 0x1d505)
		|| (value >= 0x1d507 && value <= 0x1d50a)
		|| (value >= 0x1d50d && value <= 0x1d514)
		|| (value >= 0x1d516 && value <= 0x1d51c)
		|| (value >= 0x1d538 && value <= 0x1d539)
		|| (value >= 0x1d53b && value <= 0x1d53e)
		|| (value >= 0x1d540 && value <= 0x1d544)
		|| value == 0x1d546
		|| (value >= 0x1d54a && value <= 0x1d550)
		|| (value >= 0x1d56c && value <= 0x1d585)
		|| (value >= 0x1d5a0 && value <= 0x1d5b9)
		|| (value >= 0x1d5d4 && value <= 0x1d5ed)
		|| (value >= 0x1d608 && value <= 0x1d621)
		|| (value >= 0x1d63c && value <= 0x1d655)
		|| (value >= 0x1d670 && value <= 0x1d689)
		|| (value >= 0x1d6a8 && value <= 0x1d6c0)
		|| (value >= 0x1d6e2 && value <= 0x1d6fa)
		|| (value >= 0x1d71c && value <= 0x1d734)
		|| (value >= 0x1d756 && value <= 0x1d76e)
		|| (value >= 0x1d790 && value <= 0x1d7a8)
		|| value == 0x1d7ca
		|| (value >= 0x1e900 && value <= 0x1e921)
		|| (value >= 0x1f130 && value <= 0x1f149)
		|| (value >= 0x1f150 && value <= 0x1f169)
		|| (value >= 0x1f170 && value <= 0x1f189)
}

fn editing_lowercase_property(ch rune) bool {
	value := int(ch)
	return (value >= 0x61 && value <= 0x7a)
		|| value == 0xaa
		|| value == 0xb5
		|| value == 0xba
		|| (value >= 0xdf && value <= 0xf6)
		|| (value >= 0xf8 && value <= 0xff)
		|| value == 0x101
		|| value == 0x103
		|| value == 0x105
		|| value == 0x107
		|| value == 0x109
		|| value == 0x10b
		|| value == 0x10d
		|| value == 0x10f
		|| value == 0x111
		|| value == 0x113
		|| value == 0x115
		|| value == 0x117
		|| value == 0x119
		|| value == 0x11b
		|| value == 0x11d
		|| value == 0x11f
		|| value == 0x121
		|| value == 0x123
		|| value == 0x125
		|| value == 0x127
		|| value == 0x129
		|| value == 0x12b
		|| value == 0x12d
		|| value == 0x12f
		|| value == 0x131
		|| value == 0x133
		|| value == 0x135
		|| (value >= 0x137 && value <= 0x138)
		|| value == 0x13a
		|| value == 0x13c
		|| value == 0x13e
		|| value == 0x140
		|| value == 0x142
		|| value == 0x144
		|| value == 0x146
		|| (value >= 0x148 && value <= 0x149)
		|| value == 0x14b
		|| value == 0x14d
		|| value == 0x14f
		|| value == 0x151
		|| value == 0x153
		|| value == 0x155
		|| value == 0x157
		|| value == 0x159
		|| value == 0x15b
		|| value == 0x15d
		|| value == 0x15f
		|| value == 0x161
		|| value == 0x163
		|| value == 0x165
		|| value == 0x167
		|| value == 0x169
		|| value == 0x16b
		|| value == 0x16d
		|| value == 0x16f
		|| value == 0x171
		|| value == 0x173
		|| value == 0x175
		|| value == 0x177
		|| value == 0x17a
		|| value == 0x17c
		|| (value >= 0x17e && value <= 0x180)
		|| value == 0x183
		|| value == 0x185
		|| value == 0x188
		|| (value >= 0x18c && value <= 0x18d)
		|| value == 0x192
		|| value == 0x195
		|| (value >= 0x199 && value <= 0x19b)
		|| value == 0x19e
		|| value == 0x1a1
		|| value == 0x1a3
		|| value == 0x1a5
		|| value == 0x1a8
		|| (value >= 0x1aa && value <= 0x1ab)
		|| value == 0x1ad
		|| value == 0x1b0
		|| value == 0x1b4
		|| value == 0x1b6
		|| (value >= 0x1b9 && value <= 0x1ba)
		|| (value >= 0x1bd && value <= 0x1bf)
		|| value == 0x1c6
		|| value == 0x1c9
		|| value == 0x1cc
		|| value == 0x1ce
		|| value == 0x1d0
		|| value == 0x1d2
		|| value == 0x1d4
		|| value == 0x1d6
		|| value == 0x1d8
		|| value == 0x1da
		|| (value >= 0x1dc && value <= 0x1dd)
		|| value == 0x1df
		|| value == 0x1e1
		|| value == 0x1e3
		|| value == 0x1e5
		|| value == 0x1e7
		|| value == 0x1e9
		|| value == 0x1eb
		|| value == 0x1ed
		|| (value >= 0x1ef && value <= 0x1f0)
		|| value == 0x1f3
		|| value == 0x1f5
		|| value == 0x1f9
		|| value == 0x1fb
		|| value == 0x1fd
		|| value == 0x1ff
		|| value == 0x201
		|| value == 0x203
		|| value == 0x205
		|| value == 0x207
		|| value == 0x209
		|| value == 0x20b
		|| value == 0x20d
		|| value == 0x20f
		|| value == 0x211
		|| value == 0x213
		|| value == 0x215
		|| value == 0x217
		|| value == 0x219
		|| value == 0x21b
		|| value == 0x21d
		|| value == 0x21f
		|| value == 0x221
		|| value == 0x223
		|| value == 0x225
		|| value == 0x227
		|| value == 0x229
		|| value == 0x22b
		|| value == 0x22d
		|| value == 0x22f
		|| value == 0x231
		|| (value >= 0x233 && value <= 0x239)
		|| value == 0x23c
		|| (value >= 0x23f && value <= 0x240)
		|| value == 0x242
		|| value == 0x247
		|| value == 0x249
		|| value == 0x24b
		|| value == 0x24d
		|| (value >= 0x24f && value <= 0x293)
		|| (value >= 0x295 && value <= 0x2b8)
		|| (value >= 0x2c0 && value <= 0x2c1)
		|| (value >= 0x2e0 && value <= 0x2e4)
		|| value == 0x345
		|| value == 0x371
		|| value == 0x373
		|| value == 0x377
		|| (value >= 0x37a && value <= 0x37d)
		|| value == 0x390
		|| (value >= 0x3ac && value <= 0x3ce)
		|| (value >= 0x3d0 && value <= 0x3d1)
		|| (value >= 0x3d5 && value <= 0x3d7)
		|| value == 0x3d9
		|| value == 0x3db
		|| value == 0x3dd
		|| value == 0x3df
		|| value == 0x3e1
		|| value == 0x3e3
		|| value == 0x3e5
		|| value == 0x3e7
		|| value == 0x3e9
		|| value == 0x3eb
		|| value == 0x3ed
		|| (value >= 0x3ef && value <= 0x3f3)
		|| value == 0x3f5
		|| value == 0x3f8
		|| (value >= 0x3fb && value <= 0x3fc)
		|| (value >= 0x430 && value <= 0x45f)
		|| value == 0x461
		|| value == 0x463
		|| value == 0x465
		|| value == 0x467
		|| value == 0x469
		|| value == 0x46b
		|| value == 0x46d
		|| value == 0x46f
		|| value == 0x471
		|| value == 0x473
		|| value == 0x475
		|| value == 0x477
		|| value == 0x479
		|| value == 0x47b
		|| value == 0x47d
		|| value == 0x47f
		|| value == 0x481
		|| value == 0x48b
		|| value == 0x48d
		|| value == 0x48f
		|| value == 0x491
		|| value == 0x493
		|| value == 0x495
		|| value == 0x497
		|| value == 0x499
		|| value == 0x49b
		|| value == 0x49d
		|| value == 0x49f
		|| value == 0x4a1
		|| value == 0x4a3
		|| value == 0x4a5
		|| value == 0x4a7
		|| value == 0x4a9
		|| value == 0x4ab
		|| value == 0x4ad
		|| value == 0x4af
		|| value == 0x4b1
		|| value == 0x4b3
		|| value == 0x4b5
		|| value == 0x4b7
		|| value == 0x4b9
		|| value == 0x4bb
		|| value == 0x4bd
		|| value == 0x4bf
		|| value == 0x4c2
		|| value == 0x4c4
		|| value == 0x4c6
		|| value == 0x4c8
		|| value == 0x4ca
		|| value == 0x4cc
		|| (value >= 0x4ce && value <= 0x4cf)
		|| value == 0x4d1
		|| value == 0x4d3
		|| value == 0x4d5
		|| value == 0x4d7
		|| value == 0x4d9
		|| value == 0x4db
		|| value == 0x4dd
		|| value == 0x4df
		|| value == 0x4e1
		|| value == 0x4e3
		|| value == 0x4e5
		|| value == 0x4e7
		|| value == 0x4e9
		|| value == 0x4eb
		|| value == 0x4ed
		|| value == 0x4ef
		|| value == 0x4f1
		|| value == 0x4f3
		|| value == 0x4f5
		|| value == 0x4f7
		|| value == 0x4f9
		|| value == 0x4fb
		|| value == 0x4fd
		|| value == 0x4ff
		|| value == 0x501
		|| value == 0x503
		|| value == 0x505
		|| value == 0x507
		|| value == 0x509
		|| value == 0x50b
		|| value == 0x50d
		|| value == 0x50f
		|| value == 0x511
		|| value == 0x513
		|| value == 0x515
		|| value == 0x517
		|| value == 0x519
		|| value == 0x51b
		|| value == 0x51d
		|| value == 0x51f
		|| value == 0x521
		|| value == 0x523
		|| value == 0x525
		|| value == 0x527
		|| value == 0x529
		|| value == 0x52b
		|| value == 0x52d
		|| value == 0x52f
		|| (value >= 0x560 && value <= 0x588)
		|| (value >= 0x10d0 && value <= 0x10fa)
		|| (value >= 0x10fc && value <= 0x10ff)
		|| (value >= 0x13f8 && value <= 0x13fd)
		|| (value >= 0x1c80 && value <= 0x1c88)
		|| (value >= 0x1d00 && value <= 0x1dbf)
		|| value == 0x1e01
		|| value == 0x1e03
		|| value == 0x1e05
		|| value == 0x1e07
		|| value == 0x1e09
		|| value == 0x1e0b
		|| value == 0x1e0d
		|| value == 0x1e0f
		|| value == 0x1e11
		|| value == 0x1e13
		|| value == 0x1e15
		|| value == 0x1e17
		|| value == 0x1e19
		|| value == 0x1e1b
		|| value == 0x1e1d
		|| value == 0x1e1f
		|| value == 0x1e21
		|| value == 0x1e23
		|| value == 0x1e25
		|| value == 0x1e27
		|| value == 0x1e29
		|| value == 0x1e2b
		|| value == 0x1e2d
		|| value == 0x1e2f
		|| value == 0x1e31
		|| value == 0x1e33
		|| value == 0x1e35
		|| value == 0x1e37
		|| value == 0x1e39
		|| value == 0x1e3b
		|| value == 0x1e3d
		|| value == 0x1e3f
		|| value == 0x1e41
		|| value == 0x1e43
		|| value == 0x1e45
		|| value == 0x1e47
		|| value == 0x1e49
		|| value == 0x1e4b
		|| value == 0x1e4d
		|| value == 0x1e4f
		|| value == 0x1e51
		|| value == 0x1e53
		|| value == 0x1e55
		|| value == 0x1e57
		|| value == 0x1e59
		|| value == 0x1e5b
		|| value == 0x1e5d
		|| value == 0x1e5f
		|| value == 0x1e61
		|| value == 0x1e63
		|| value == 0x1e65
		|| value == 0x1e67
		|| value == 0x1e69
		|| value == 0x1e6b
		|| value == 0x1e6d
		|| value == 0x1e6f
		|| value == 0x1e71
		|| value == 0x1e73
		|| value == 0x1e75
		|| value == 0x1e77
		|| value == 0x1e79
		|| value == 0x1e7b
		|| value == 0x1e7d
		|| value == 0x1e7f
		|| value == 0x1e81
		|| value == 0x1e83
		|| value == 0x1e85
		|| value == 0x1e87
		|| value == 0x1e89
		|| value == 0x1e8b
		|| value == 0x1e8d
		|| value == 0x1e8f
		|| value == 0x1e91
		|| value == 0x1e93
		|| (value >= 0x1e95 && value <= 0x1e9d)
		|| value == 0x1e9f
		|| value == 0x1ea1
		|| value == 0x1ea3
		|| value == 0x1ea5
		|| value == 0x1ea7
		|| value == 0x1ea9
		|| value == 0x1eab
		|| value == 0x1ead
		|| value == 0x1eaf
		|| value == 0x1eb1
		|| value == 0x1eb3
		|| value == 0x1eb5
		|| value == 0x1eb7
		|| value == 0x1eb9
		|| value == 0x1ebb
		|| value == 0x1ebd
		|| value == 0x1ebf
		|| value == 0x1ec1
		|| value == 0x1ec3
		|| value == 0x1ec5
		|| value == 0x1ec7
		|| value == 0x1ec9
		|| value == 0x1ecb
		|| value == 0x1ecd
		|| value == 0x1ecf
		|| value == 0x1ed1
		|| value == 0x1ed3
		|| value == 0x1ed5
		|| value == 0x1ed7
		|| value == 0x1ed9
		|| value == 0x1edb
		|| value == 0x1edd
		|| value == 0x1edf
		|| value == 0x1ee1
		|| value == 0x1ee3
		|| value == 0x1ee5
		|| value == 0x1ee7
		|| value == 0x1ee9
		|| value == 0x1eeb
		|| value == 0x1eed
		|| value == 0x1eef
		|| value == 0x1ef1
		|| value == 0x1ef3
		|| value == 0x1ef5
		|| value == 0x1ef7
		|| value == 0x1ef9
		|| value == 0x1efb
		|| value == 0x1efd
		|| (value >= 0x1eff && value <= 0x1f07)
		|| (value >= 0x1f10 && value <= 0x1f15)
		|| (value >= 0x1f20 && value <= 0x1f27)
		|| (value >= 0x1f30 && value <= 0x1f37)
		|| (value >= 0x1f40 && value <= 0x1f45)
		|| (value >= 0x1f50 && value <= 0x1f57)
		|| (value >= 0x1f60 && value <= 0x1f67)
		|| (value >= 0x1f70 && value <= 0x1f7d)
		|| (value >= 0x1f80 && value <= 0x1f87)
		|| (value >= 0x1f90 && value <= 0x1f97)
		|| (value >= 0x1fa0 && value <= 0x1fa7)
		|| (value >= 0x1fb0 && value <= 0x1fb4)
		|| (value >= 0x1fb6 && value <= 0x1fb7)
		|| value == 0x1fbe
		|| (value >= 0x1fc2 && value <= 0x1fc4)
		|| (value >= 0x1fc6 && value <= 0x1fc7)
		|| (value >= 0x1fd0 && value <= 0x1fd3)
		|| (value >= 0x1fd6 && value <= 0x1fd7)
		|| (value >= 0x1fe0 && value <= 0x1fe7)
		|| (value >= 0x1ff2 && value <= 0x1ff4)
		|| (value >= 0x1ff6 && value <= 0x1ff7)
		|| value == 0x2071
		|| value == 0x207f
		|| (value >= 0x2090 && value <= 0x209c)
		|| value == 0x210a
		|| (value >= 0x210e && value <= 0x210f)
		|| value == 0x2113
		|| value == 0x212f
		|| value == 0x2134
		|| value == 0x2139
		|| (value >= 0x213c && value <= 0x213d)
		|| (value >= 0x2146 && value <= 0x2149)
		|| value == 0x214e
		|| (value >= 0x2170 && value <= 0x217f)
		|| value == 0x2184
		|| (value >= 0x24d0 && value <= 0x24e9)
		|| (value >= 0x2c30 && value <= 0x2c5f)
		|| value == 0x2c61
		|| (value >= 0x2c65 && value <= 0x2c66)
		|| value == 0x2c68
		|| value == 0x2c6a
		|| value == 0x2c6c
		|| value == 0x2c71
		|| (value >= 0x2c73 && value <= 0x2c74)
		|| (value >= 0x2c76 && value <= 0x2c7d)
		|| value == 0x2c81
		|| value == 0x2c83
		|| value == 0x2c85
		|| value == 0x2c87
		|| value == 0x2c89
		|| value == 0x2c8b
		|| value == 0x2c8d
		|| value == 0x2c8f
		|| value == 0x2c91
		|| value == 0x2c93
		|| value == 0x2c95
		|| value == 0x2c97
		|| value == 0x2c99
		|| value == 0x2c9b
		|| value == 0x2c9d
		|| value == 0x2c9f
		|| value == 0x2ca1
		|| value == 0x2ca3
		|| value == 0x2ca5
		|| value == 0x2ca7
		|| value == 0x2ca9
		|| value == 0x2cab
		|| value == 0x2cad
		|| value == 0x2caf
		|| value == 0x2cb1
		|| value == 0x2cb3
		|| value == 0x2cb5
		|| value == 0x2cb7
		|| value == 0x2cb9
		|| value == 0x2cbb
		|| value == 0x2cbd
		|| value == 0x2cbf
		|| value == 0x2cc1
		|| value == 0x2cc3
		|| value == 0x2cc5
		|| value == 0x2cc7
		|| value == 0x2cc9
		|| value == 0x2ccb
		|| value == 0x2ccd
		|| value == 0x2ccf
		|| value == 0x2cd1
		|| value == 0x2cd3
		|| value == 0x2cd5
		|| value == 0x2cd7
		|| value == 0x2cd9
		|| value == 0x2cdb
		|| value == 0x2cdd
		|| value == 0x2cdf
		|| value == 0x2ce1
		|| (value >= 0x2ce3 && value <= 0x2ce4)
		|| value == 0x2cec
		|| value == 0x2cee
		|| value == 0x2cf3
		|| (value >= 0x2d00 && value <= 0x2d25)
		|| value == 0x2d27
		|| value == 0x2d2d
		|| value == 0xa641
		|| value == 0xa643
		|| value == 0xa645
		|| value == 0xa647
		|| value == 0xa649
		|| value == 0xa64b
		|| value == 0xa64d
		|| value == 0xa64f
		|| value == 0xa651
		|| value == 0xa653
		|| value == 0xa655
		|| value == 0xa657
		|| value == 0xa659
		|| value == 0xa65b
		|| value == 0xa65d
		|| value == 0xa65f
		|| value == 0xa661
		|| value == 0xa663
		|| value == 0xa665
		|| value == 0xa667
		|| value == 0xa669
		|| value == 0xa66b
		|| value == 0xa66d
		|| value == 0xa681
		|| value == 0xa683
		|| value == 0xa685
		|| value == 0xa687
		|| value == 0xa689
		|| value == 0xa68b
		|| value == 0xa68d
		|| value == 0xa68f
		|| value == 0xa691
		|| value == 0xa693
		|| value == 0xa695
		|| value == 0xa697
		|| value == 0xa699
		|| (value >= 0xa69b && value <= 0xa69d)
		|| value == 0xa723
		|| value == 0xa725
		|| value == 0xa727
		|| value == 0xa729
		|| value == 0xa72b
		|| value == 0xa72d
		|| (value >= 0xa72f && value <= 0xa731)
		|| value == 0xa733
		|| value == 0xa735
		|| value == 0xa737
		|| value == 0xa739
		|| value == 0xa73b
		|| value == 0xa73d
		|| value == 0xa73f
		|| value == 0xa741
		|| value == 0xa743
		|| value == 0xa745
		|| value == 0xa747
		|| value == 0xa749
		|| value == 0xa74b
		|| value == 0xa74d
		|| value == 0xa74f
		|| value == 0xa751
		|| value == 0xa753
		|| value == 0xa755
		|| value == 0xa757
		|| value == 0xa759
		|| value == 0xa75b
		|| value == 0xa75d
		|| value == 0xa75f
		|| value == 0xa761
		|| value == 0xa763
		|| value == 0xa765
		|| value == 0xa767
		|| value == 0xa769
		|| value == 0xa76b
		|| value == 0xa76d
		|| (value >= 0xa76f && value <= 0xa778)
		|| value == 0xa77a
		|| value == 0xa77c
		|| value == 0xa77f
		|| value == 0xa781
		|| value == 0xa783
		|| value == 0xa785
		|| value == 0xa787
		|| value == 0xa78c
		|| value == 0xa78e
		|| value == 0xa791
		|| (value >= 0xa793 && value <= 0xa795)
		|| value == 0xa797
		|| value == 0xa799
		|| value == 0xa79b
		|| value == 0xa79d
		|| value == 0xa79f
		|| value == 0xa7a1
		|| value == 0xa7a3
		|| value == 0xa7a5
		|| value == 0xa7a7
		|| value == 0xa7a9
		|| value == 0xa7af
		|| value == 0xa7b5
		|| value == 0xa7b7
		|| value == 0xa7b9
		|| value == 0xa7bb
		|| value == 0xa7bd
		|| value == 0xa7bf
		|| value == 0xa7c1
		|| value == 0xa7c3
		|| value == 0xa7c8
		|| value == 0xa7ca
		|| value == 0xa7d1
		|| value == 0xa7d3
		|| value == 0xa7d5
		|| value == 0xa7d7
		|| value == 0xa7d9
		|| (value >= 0xa7f2 && value <= 0xa7f4)
		|| value == 0xa7f6
		|| (value >= 0xa7f8 && value <= 0xa7fa)
		|| (value >= 0xab30 && value <= 0xab5a)
		|| (value >= 0xab5c && value <= 0xab69)
		|| (value >= 0xab70 && value <= 0xabbf)
		|| (value >= 0xfb00 && value <= 0xfb06)
		|| (value >= 0xfb13 && value <= 0xfb17)
		|| (value >= 0xff41 && value <= 0xff5a)
		|| (value >= 0x10428 && value <= 0x1044f)
		|| (value >= 0x104d8 && value <= 0x104fb)
		|| (value >= 0x10597 && value <= 0x105a1)
		|| (value >= 0x105a3 && value <= 0x105b1)
		|| (value >= 0x105b3 && value <= 0x105b9)
		|| (value >= 0x105bb && value <= 0x105bc)
		|| value == 0x10780
		|| (value >= 0x10783 && value <= 0x10785)
		|| (value >= 0x10787 && value <= 0x107b0)
		|| (value >= 0x107b2 && value <= 0x107ba)
		|| (value >= 0x10cc0 && value <= 0x10cf2)
		|| (value >= 0x118c0 && value <= 0x118df)
		|| (value >= 0x16e60 && value <= 0x16e7f)
		|| (value >= 0x1d41a && value <= 0x1d433)
		|| (value >= 0x1d44e && value <= 0x1d454)
		|| (value >= 0x1d456 && value <= 0x1d467)
		|| (value >= 0x1d482 && value <= 0x1d49b)
		|| (value >= 0x1d4b6 && value <= 0x1d4b9)
		|| value == 0x1d4bb
		|| (value >= 0x1d4bd && value <= 0x1d4c3)
		|| (value >= 0x1d4c5 && value <= 0x1d4cf)
		|| (value >= 0x1d4ea && value <= 0x1d503)
		|| (value >= 0x1d51e && value <= 0x1d537)
		|| (value >= 0x1d552 && value <= 0x1d56b)
		|| (value >= 0x1d586 && value <= 0x1d59f)
		|| (value >= 0x1d5ba && value <= 0x1d5d3)
		|| (value >= 0x1d5ee && value <= 0x1d607)
		|| (value >= 0x1d622 && value <= 0x1d63b)
		|| (value >= 0x1d656 && value <= 0x1d66f)
		|| (value >= 0x1d68a && value <= 0x1d6a5)
		|| (value >= 0x1d6c2 && value <= 0x1d6da)
		|| (value >= 0x1d6dc && value <= 0x1d6e1)
		|| (value >= 0x1d6fc && value <= 0x1d714)
		|| (value >= 0x1d716 && value <= 0x1d71b)
		|| (value >= 0x1d736 && value <= 0x1d74e)
		|| (value >= 0x1d750 && value <= 0x1d755)
		|| (value >= 0x1d770 && value <= 0x1d788)
		|| (value >= 0x1d78a && value <= 0x1d78f)
		|| (value >= 0x1d7aa && value <= 0x1d7c2)
		|| (value >= 0x1d7c4 && value <= 0x1d7c9)
		|| value == 0x1d7cb
		|| (value >= 0x1df00 && value <= 0x1df09)
		|| (value >= 0x1df0b && value <= 0x1df1e)
		|| (value >= 0x1df25 && value <= 0x1df2a)
		|| (value >= 0x1e030 && value <= 0x1e06d)
		|| (value >= 0x1e922 && value <= 0x1e943)
}

fn editing_cased_property(ch rune) bool {
	value := int(ch)
	return (value >= 0x41 && value <= 0x5a)
		|| (value >= 0x61 && value <= 0x7a)
		|| value == 0xaa
		|| value == 0xb5
		|| value == 0xba
		|| (value >= 0xc0 && value <= 0xd6)
		|| (value >= 0xd8 && value <= 0xf6)
		|| (value >= 0xf8 && value <= 0x1ba)
		|| (value >= 0x1bc && value <= 0x1bf)
		|| (value >= 0x1c4 && value <= 0x293)
		|| (value >= 0x295 && value <= 0x2b8)
		|| (value >= 0x2c0 && value <= 0x2c1)
		|| (value >= 0x2e0 && value <= 0x2e4)
		|| value == 0x345
		|| (value >= 0x370 && value <= 0x373)
		|| (value >= 0x376 && value <= 0x377)
		|| (value >= 0x37a && value <= 0x37d)
		|| value == 0x37f
		|| value == 0x386
		|| (value >= 0x388 && value <= 0x38a)
		|| value == 0x38c
		|| (value >= 0x38e && value <= 0x3a1)
		|| (value >= 0x3a3 && value <= 0x3f5)
		|| (value >= 0x3f7 && value <= 0x481)
		|| (value >= 0x48a && value <= 0x52f)
		|| (value >= 0x531 && value <= 0x556)
		|| (value >= 0x560 && value <= 0x588)
		|| (value >= 0x10a0 && value <= 0x10c5)
		|| value == 0x10c7
		|| value == 0x10cd
		|| (value >= 0x10d0 && value <= 0x10fa)
		|| (value >= 0x10fc && value <= 0x10ff)
		|| (value >= 0x13a0 && value <= 0x13f5)
		|| (value >= 0x13f8 && value <= 0x13fd)
		|| (value >= 0x1c80 && value <= 0x1c88)
		|| (value >= 0x1c90 && value <= 0x1cba)
		|| (value >= 0x1cbd && value <= 0x1cbf)
		|| (value >= 0x1d00 && value <= 0x1dbf)
		|| (value >= 0x1e00 && value <= 0x1f15)
		|| (value >= 0x1f18 && value <= 0x1f1d)
		|| (value >= 0x1f20 && value <= 0x1f45)
		|| (value >= 0x1f48 && value <= 0x1f4d)
		|| (value >= 0x1f50 && value <= 0x1f57)
		|| value == 0x1f59
		|| value == 0x1f5b
		|| value == 0x1f5d
		|| (value >= 0x1f5f && value <= 0x1f7d)
		|| (value >= 0x1f80 && value <= 0x1fb4)
		|| (value >= 0x1fb6 && value <= 0x1fbc)
		|| value == 0x1fbe
		|| (value >= 0x1fc2 && value <= 0x1fc4)
		|| (value >= 0x1fc6 && value <= 0x1fcc)
		|| (value >= 0x1fd0 && value <= 0x1fd3)
		|| (value >= 0x1fd6 && value <= 0x1fdb)
		|| (value >= 0x1fe0 && value <= 0x1fec)
		|| (value >= 0x1ff2 && value <= 0x1ff4)
		|| (value >= 0x1ff6 && value <= 0x1ffc)
		|| value == 0x2071
		|| value == 0x207f
		|| (value >= 0x2090 && value <= 0x209c)
		|| value == 0x2102
		|| value == 0x2107
		|| (value >= 0x210a && value <= 0x2113)
		|| value == 0x2115
		|| (value >= 0x2119 && value <= 0x211d)
		|| value == 0x2124
		|| value == 0x2126
		|| value == 0x2128
		|| (value >= 0x212a && value <= 0x212d)
		|| (value >= 0x212f && value <= 0x2134)
		|| value == 0x2139
		|| (value >= 0x213c && value <= 0x213f)
		|| (value >= 0x2145 && value <= 0x2149)
		|| value == 0x214e
		|| (value >= 0x2160 && value <= 0x217f)
		|| (value >= 0x2183 && value <= 0x2184)
		|| (value >= 0x24b6 && value <= 0x24e9)
		|| (value >= 0x2c00 && value <= 0x2ce4)
		|| (value >= 0x2ceb && value <= 0x2cee)
		|| (value >= 0x2cf2 && value <= 0x2cf3)
		|| (value >= 0x2d00 && value <= 0x2d25)
		|| value == 0x2d27
		|| value == 0x2d2d
		|| (value >= 0xa640 && value <= 0xa66d)
		|| (value >= 0xa680 && value <= 0xa69d)
		|| (value >= 0xa722 && value <= 0xa787)
		|| (value >= 0xa78b && value <= 0xa78e)
		|| (value >= 0xa790 && value <= 0xa7ca)
		|| (value >= 0xa7d0 && value <= 0xa7d1)
		|| value == 0xa7d3
		|| (value >= 0xa7d5 && value <= 0xa7d9)
		|| (value >= 0xa7f2 && value <= 0xa7f6)
		|| (value >= 0xa7f8 && value <= 0xa7fa)
		|| (value >= 0xab30 && value <= 0xab5a)
		|| (value >= 0xab5c && value <= 0xab69)
		|| (value >= 0xab70 && value <= 0xabbf)
		|| (value >= 0xfb00 && value <= 0xfb06)
		|| (value >= 0xfb13 && value <= 0xfb17)
		|| (value >= 0xff21 && value <= 0xff3a)
		|| (value >= 0xff41 && value <= 0xff5a)
		|| (value >= 0x10400 && value <= 0x1044f)
		|| (value >= 0x104b0 && value <= 0x104d3)
		|| (value >= 0x104d8 && value <= 0x104fb)
		|| (value >= 0x10570 && value <= 0x1057a)
		|| (value >= 0x1057c && value <= 0x1058a)
		|| (value >= 0x1058c && value <= 0x10592)
		|| (value >= 0x10594 && value <= 0x10595)
		|| (value >= 0x10597 && value <= 0x105a1)
		|| (value >= 0x105a3 && value <= 0x105b1)
		|| (value >= 0x105b3 && value <= 0x105b9)
		|| (value >= 0x105bb && value <= 0x105bc)
		|| value == 0x10780
		|| (value >= 0x10783 && value <= 0x10785)
		|| (value >= 0x10787 && value <= 0x107b0)
		|| (value >= 0x107b2 && value <= 0x107ba)
		|| (value >= 0x10c80 && value <= 0x10cb2)
		|| (value >= 0x10cc0 && value <= 0x10cf2)
		|| (value >= 0x118a0 && value <= 0x118df)
		|| (value >= 0x16e40 && value <= 0x16e7f)
		|| (value >= 0x1d400 && value <= 0x1d454)
		|| (value >= 0x1d456 && value <= 0x1d49c)
		|| (value >= 0x1d49e && value <= 0x1d49f)
		|| value == 0x1d4a2
		|| (value >= 0x1d4a5 && value <= 0x1d4a6)
		|| (value >= 0x1d4a9 && value <= 0x1d4ac)
		|| (value >= 0x1d4ae && value <= 0x1d4b9)
		|| value == 0x1d4bb
		|| (value >= 0x1d4bd && value <= 0x1d4c3)
		|| (value >= 0x1d4c5 && value <= 0x1d505)
		|| (value >= 0x1d507 && value <= 0x1d50a)
		|| (value >= 0x1d50d && value <= 0x1d514)
		|| (value >= 0x1d516 && value <= 0x1d51c)
		|| (value >= 0x1d51e && value <= 0x1d539)
		|| (value >= 0x1d53b && value <= 0x1d53e)
		|| (value >= 0x1d540 && value <= 0x1d544)
		|| value == 0x1d546
		|| (value >= 0x1d54a && value <= 0x1d550)
		|| (value >= 0x1d552 && value <= 0x1d6a5)
		|| (value >= 0x1d6a8 && value <= 0x1d6c0)
		|| (value >= 0x1d6c2 && value <= 0x1d6da)
		|| (value >= 0x1d6dc && value <= 0x1d6fa)
		|| (value >= 0x1d6fc && value <= 0x1d714)
		|| (value >= 0x1d716 && value <= 0x1d734)
		|| (value >= 0x1d736 && value <= 0x1d74e)
		|| (value >= 0x1d750 && value <= 0x1d76e)
		|| (value >= 0x1d770 && value <= 0x1d788)
		|| (value >= 0x1d78a && value <= 0x1d7a8)
		|| (value >= 0x1d7aa && value <= 0x1d7c2)
		|| (value >= 0x1d7c4 && value <= 0x1d7cb)
		|| (value >= 0x1df00 && value <= 0x1df09)
		|| (value >= 0x1df0b && value <= 0x1df1e)
		|| (value >= 0x1df25 && value <= 0x1df2a)
		|| (value >= 0x1e030 && value <= 0x1e06d)
		|| (value >= 0x1e900 && value <= 0x1e943)
		|| (value >= 0x1f130 && value <= 0x1f149)
		|| (value >= 0x1f150 && value <= 0x1f169)
		|| (value >= 0x1f170 && value <= 0x1f189)
}
