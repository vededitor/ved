// SPDX-License-Identifier: MIT OR Apache-2.0
// Unicode 16.0.0 Decimal_Number ranges from regex-syntax 0.8.11, matching Cargo.lock.
// https://raw.githubusercontent.com/rust-lang/regex/regex-syntax-0.8.11/regex-syntax/src/unicode_tables/perl_decimal.rs
// Source SHA-256: 6a59143db81a0bcaf0e8d0af265e711d1a6472e1f091ee9ee4377da5d5d0cd1f
module bitbucketprovider

fn unicode_decimal(c rune) bool {
	if c >= 0x30 && c <= 0x39 { return true }
	if c >= 0x660 && c <= 0x669 { return true }
	if c >= 0x6f0 && c <= 0x6f9 { return true }
	if c >= 0x7c0 && c <= 0x7c9 { return true }
	if c >= 0x966 && c <= 0x96f { return true }
	if c >= 0x9e6 && c <= 0x9ef { return true }
	if c >= 0xa66 && c <= 0xa6f { return true }
	if c >= 0xae6 && c <= 0xaef { return true }
	if c >= 0xb66 && c <= 0xb6f { return true }
	if c >= 0xbe6 && c <= 0xbef { return true }
	if c >= 0xc66 && c <= 0xc6f { return true }
	if c >= 0xce6 && c <= 0xcef { return true }
	if c >= 0xd66 && c <= 0xd6f { return true }
	if c >= 0xde6 && c <= 0xdef { return true }
	if c >= 0xe50 && c <= 0xe59 { return true }
	if c >= 0xed0 && c <= 0xed9 { return true }
	if c >= 0xf20 && c <= 0xf29 { return true }
	if c >= 0x1040 && c <= 0x1049 { return true }
	if c >= 0x1090 && c <= 0x1099 { return true }
	if c >= 0x17e0 && c <= 0x17e9 { return true }
	if c >= 0x1810 && c <= 0x1819 { return true }
	if c >= 0x1946 && c <= 0x194f { return true }
	if c >= 0x19d0 && c <= 0x19d9 { return true }
	if c >= 0x1a80 && c <= 0x1a89 { return true }
	if c >= 0x1a90 && c <= 0x1a99 { return true }
	if c >= 0x1b50 && c <= 0x1b59 { return true }
	if c >= 0x1bb0 && c <= 0x1bb9 { return true }
	if c >= 0x1c40 && c <= 0x1c49 { return true }
	if c >= 0x1c50 && c <= 0x1c59 { return true }
	if c >= 0xa620 && c <= 0xa629 { return true }
	if c >= 0xa8d0 && c <= 0xa8d9 { return true }
	if c >= 0xa900 && c <= 0xa909 { return true }
	if c >= 0xa9d0 && c <= 0xa9d9 { return true }
	if c >= 0xa9f0 && c <= 0xa9f9 { return true }
	if c >= 0xaa50 && c <= 0xaa59 { return true }
	if c >= 0xabf0 && c <= 0xabf9 { return true }
	if c >= 0xff10 && c <= 0xff19 { return true }
	if c >= 0x104a0 && c <= 0x104a9 { return true }
	if c >= 0x10d30 && c <= 0x10d39 { return true }
	if c >= 0x10d40 && c <= 0x10d49 { return true }
	if c >= 0x11066 && c <= 0x1106f { return true }
	if c >= 0x110f0 && c <= 0x110f9 { return true }
	if c >= 0x11136 && c <= 0x1113f { return true }
	if c >= 0x111d0 && c <= 0x111d9 { return true }
	if c >= 0x112f0 && c <= 0x112f9 { return true }
	if c >= 0x11450 && c <= 0x11459 { return true }
	if c >= 0x114d0 && c <= 0x114d9 { return true }
	if c >= 0x11650 && c <= 0x11659 { return true }
	if c >= 0x116c0 && c <= 0x116c9 { return true }
	if c >= 0x116d0 && c <= 0x116e3 { return true }
	if c >= 0x11730 && c <= 0x11739 { return true }
	if c >= 0x118e0 && c <= 0x118e9 { return true }
	if c >= 0x11950 && c <= 0x11959 { return true }
	if c >= 0x11bf0 && c <= 0x11bf9 { return true }
	if c >= 0x11c50 && c <= 0x11c59 { return true }
	if c >= 0x11d50 && c <= 0x11d59 { return true }
	if c >= 0x11da0 && c <= 0x11da9 { return true }
	if c >= 0x11f50 && c <= 0x11f59 { return true }
	if c >= 0x16130 && c <= 0x16139 { return true }
	if c >= 0x16a60 && c <= 0x16a69 { return true }
	if c >= 0x16ac0 && c <= 0x16ac9 { return true }
	if c >= 0x16b50 && c <= 0x16b59 { return true }
	if c >= 0x16d70 && c <= 0x16d79 { return true }
	if c >= 0x1ccf0 && c <= 0x1ccf9 { return true }
	if c >= 0x1d7ce && c <= 0x1d7ff { return true }
	if c >= 0x1e140 && c <= 0x1e149 { return true }
	if c >= 0x1e2f0 && c <= 0x1e2f9 { return true }
	if c >= 0x1e4f0 && c <= 0x1e4f9 { return true }
	if c >= 0x1e5f1 && c <= 0x1e5fa { return true }
	if c >= 0x1e950 && c <= 0x1e959 { return true }
	if c >= 0x1fbf0 && c <= 0x1fbf9 { return true }
	return false
}
