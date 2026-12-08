// Derived from unicode-script 0.5.8, Unicode 17.0.0, src/tables.rs.
// Copyright The Rust Project Developers. Licensed Apache-2.0 OR MIT.
// https://github.com/unicode-rs/unicode-script/blob/v0.5.8/src/tables.rs
module editorrewrap

struct ScriptRange { start rune end rune }
const ideographic_script_ranges = [
	ScriptRange{rune(0x2e80), rune(0x2e99)}, // Han
	ScriptRange{rune(0x2e9b), rune(0x2ef3)}, // Han
	ScriptRange{rune(0x2f00), rune(0x2fd5)}, // Han
	ScriptRange{rune(0x3005), rune(0x3005)}, // Han
	ScriptRange{rune(0x3007), rune(0x3007)}, // Han
	ScriptRange{rune(0x3021), rune(0x3029)}, // Han
	ScriptRange{rune(0x3038), rune(0x303a)}, // Han
	ScriptRange{rune(0x303b), rune(0x303b)}, // Han
	ScriptRange{rune(0x3400), rune(0x4dbf)}, // Han
	ScriptRange{rune(0x4e00), rune(0x9fff)}, // Han
	ScriptRange{rune(0xa000), rune(0xa014)}, // Yi
	ScriptRange{rune(0xa015), rune(0xa015)}, // Yi
	ScriptRange{rune(0xa016), rune(0xa48c)}, // Yi
	ScriptRange{rune(0xa490), rune(0xa4c6)}, // Yi
	ScriptRange{rune(0xf900), rune(0xfa6d)}, // Han
	ScriptRange{rune(0xfa70), rune(0xfad9)}, // Han
	ScriptRange{rune(0x16fe0), rune(0x16fe0)}, // Tangut
	ScriptRange{rune(0x16fe2), rune(0x16fe2)}, // Han
	ScriptRange{rune(0x16fe3), rune(0x16fe3)}, // Han
	ScriptRange{rune(0x16ff0), rune(0x16ff1)}, // Han
	ScriptRange{rune(0x16ff2), rune(0x16ff3)}, // Han
	ScriptRange{rune(0x16ff4), rune(0x16ff6)}, // Han
	ScriptRange{rune(0x17000), rune(0x18aff)}, // Tangut
	ScriptRange{rune(0x18d00), rune(0x18d1e)}, // Tangut
	ScriptRange{rune(0x18d80), rune(0x18df2)}, // Tangut
	ScriptRange{rune(0x20000), rune(0x2a6df)}, // Han
	ScriptRange{rune(0x2a700), rune(0x2b81d)}, // Han
	ScriptRange{rune(0x2b820), rune(0x2cead)}, // Han
	ScriptRange{rune(0x2ceb0), rune(0x2ebe0)}, // Han
	ScriptRange{rune(0x2ebf0), rune(0x2ee5d)}, // Han
	ScriptRange{rune(0x2f800), rune(0x2fa1d)}, // Han
	ScriptRange{rune(0x30000), rune(0x3134a)}, // Han
	ScriptRange{rune(0x31350), rune(0x33479)}, // Han
]

