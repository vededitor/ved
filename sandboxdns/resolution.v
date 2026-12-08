// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxdns

/// The fake address for `name`, if it should resolve.
pub fn resolve(sandbox &Sandbox, name &string) ?Ipv4 {
 host := &sandbox.state.get().host
 exists := match host.verdict(host.context.id, name) {
  .deny { false }
  .ask { true }
  .allow { exists_on_host(sandbox, name) }
 }
 if !exists { return none }
 // SAFETY: Arc retains the allocation; this exclusive mutex covers every
 // access to Names. The host lookup is deliberately outside that lock.
 mut state := unsafe { sandbox.state.get() }
 state.mutex.lock()
 defer { state.mutex.unlock() }
 return state.names.address_for(name)
}
pub fn exists_on_host(sandbox &Sandbox, name &string) bool {
 mut state := unsafe { sandbox.state.get() }
 state.mutex.lock()
 if cached := state.names.host_lookups[*name] {
  if state.host.now_ms(state.host.context.id) - cached.at_ms < host_lookup_cache_ms {
   state.mutex.unlock()
   return cached.exists
  }
 }
 state.mutex.unlock()
 exists := name.len != 0 && state.host.lookup(state.host.context.id, name)
 state.mutex.lock()
 defer { state.mutex.unlock() }
 for key in state.names.host_lookups.keys() {
  if cached := state.names.host_lookups[key] {
   if state.host.now_ms(state.host.context.id) - cached.at_ms >= host_lookup_cache_ms { state.names.host_lookups.delete(key) }
  }
 }
 state.names.host_lookups[name.clone()] = HostLookup{at_ms: state.host.now_ms(state.host.context.id), exists: exists}
 return exists
}
/// The name of a fake address, from its `in-addr.arpa` name.
pub fn reverse_lookup(sandbox &Sandbox, name &string) ?string {
 suffix := '.in-addr.arpa'
 if !name.ends_with(suffix) { return none }
 reversed := name[..name.len - suffix.len]
 parts := reversed.split('.')
 if parts.len != 4 { return none }
 mut octets := [4]u8{}
 for index in 0 .. 4 {
  part := &parts[index]
  if part.len == 0 { return none }
  // Rust u8::from_str accepts an optional plus, but not signs or spaces.
  start := if (*part)[0] == `+` { 1 } else { 0 }
  if start == part.len { return none }
  mut value := 0
  for pos := start; pos < part.len; pos++ {
   byte := (*part)[pos]
   if byte < `0` || byte > `9` { return none }
   value = value * 10 + int(byte - `0`)
   if value > 255 { return none }
  }
  octets[3 - index] = u8(value)
 }
 mut state := unsafe { sandbox.state.get() }
 state.mutex.lock()
 defer { state.mutex.unlock() }
 return state.names.name_for(ipv4(octets[0], octets[1], octets[2], octets[3]))
}
