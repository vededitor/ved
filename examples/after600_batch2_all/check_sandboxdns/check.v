// Public ownership integration control from modules/sandbox/sandboxdns/ownership_fixtures/positive.v.txt.
module check_sandboxdns
import modules.sandbox.sandboxdns
fn release(_ int) {}
fn verdict(_ int, _ &string) sandboxdns.NameVerdict { return .ask }
fn lookup(_ int, _ &string) bool { return false }
fn now(_ int) i64 { return 0 }
fn normalize(name &string) string { return name.to_lower() }
pub fn run() {
 host := sandboxdns.Host{context:sandboxdns.resource(1,release),verdict:verdict,lookup:lookup,now_ms:now,normalize:normalize}
 sandbox := sandboxdns.new_sandbox(host)
 clone := sandbox.clone()
 name := 'example.com'
 address := sandboxdns.resolve(sandbox.borrow(),&name) or { panic('allocation') }
 assert address == sandboxdns.ipv4(198,18,0,1)
 drop_owned(sandbox)
 reverse := '1.0.18.198.in-addr.arpa'
 assert sandboxdns.reverse_lookup(&clone,&reverse) or { panic('reverse') } == name
 owner := sandboxdns.resource(2,release)
 assert owner.borrow().id == 2
 drop_owned(owner)
}
