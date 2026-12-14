module miniprofilerui

// Rust DefaultHasher: SipHash-1-3, zero keys, str terminator 0xff, then two u32s.
struct Sip13 { mut: v0 u64=0x736f6d6570736575 v1 u64=0x646f72616e646f6d v2 u64=0x6c7967656e657261 v3 u64=0x7465646279746573 }
fn rotl(value u64,bits u32) u64 { return (value<<bits)|(value>>(64-bits)) }
fn (mut state Sip13) round() {
 state.v0+=state.v1;state.v1=rotl(state.v1,13);state.v1^=state.v0;state.v0=rotl(state.v0,32)
 state.v2+=state.v3;state.v3=rotl(state.v3,16);state.v3^=state.v2
 state.v0+=state.v3;state.v3=rotl(state.v3,21);state.v3^=state.v0
 state.v2+=state.v1;state.v1=rotl(state.v1,17);state.v1^=state.v2;state.v2=rotl(state.v2,32)
}
pub fn siphash13(bytes &[]u8) u64 {
 mut state:=Sip13{}
 mut offset:=0
 for offset+8<=bytes.len {
  mut word:=u64(0)
  for i in 0..8 { word|=u64((*bytes)[offset+i])<<u32(8*i) }
  state.v3^=word;state.round();state.v0^=word;offset+=8
 }
 mut tail:=u64(bytes.len&255)<<56
 for i in offset..bytes.len { tail|=u64((*bytes)[i])<<u32(8*(i-offset)) }
 state.v3^=tail;state.round();state.v0^=tail;state.v2^=0xff
 for _ in 0..3 { state.round() }
 return state.v0^state.v1^state.v2^state.v3
}

pub fn location_color_index(location &Location) u32 {
 mut bytes:=location.file.bytes()
 bytes<<u8(255)
 for value in [location.line,location.column] { for i in 0..4 { bytes<<u8(value>>u32(8*i)) } }
 return u32(siphash13(&bytes))
}
