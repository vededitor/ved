# Apple keychain translation (rank 966)

All eight production functions are translated: update-or-create writes,
atomic add-if-absent, reads, deletes, and native-status classification. Reads
validate the Core Foundation true value, result presence, dictionary type,
account presence/type and password presence/type. Delete preserves missing-item
errors; read treats missing items as absence; add treats duplicates as false.
Cancellation errors keep their operation, and native errors keep both operation
and OSStatus.

`SecurityAdapter` is the explicit missing Security.framework boundary. The UI2
Apple host provides its native implementation. `UnavailableSecurity` is a
compilable placeholder returning `errSecUnimplemented`; it does not store real
secrets or report a false success. The adapter's update/read/delete queries
select by server, while add includes both server and account, as in Rust.

Borrowed `&string`/`&[]u8` inputs remain usable after calls. CF-owned objects are
represented by owned `Credentials` and `KeychainResponse` values, with explicit
clones at the response boundary. `CredentialRead.found` models Rust's `Option`.
The native response representation keeps downcast failures distinct rather
than silently defaulting invalid data.

Behavior tests exercise every status branch, update fallback, duplicate adds,
binary passwords including zero/255 bytes, independent returned storage, and
every malformed-response branch. Ownership fixtures verify accepted borrowing
and rejected reuse of consumed credentials. The source map retains all 18
production comments.
