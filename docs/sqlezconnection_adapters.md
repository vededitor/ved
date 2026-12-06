# SQLite connection dependencies

The port calls the system SQLite runtime directly, using a minimal opaque C ABI header and `libsqlite3.so.0` on Linux. All connection, backup, error, timeout, preparation and finalization operations execute native SQLite. The absent sibling query-builder is represented by native-backed `exec` and `select_i64` adapters; they do not fake query success. Connection ownership is unique, with custom Drop closing the handle. Named memory connections use URI mode and shared cache. `with_write` takes a mutable V borrow, replacing Rust RefCell interior mutation. Platform syntax error offsets match Rust (zero on Linux/FreeBSD).

The optional memory-database name is borrowed (`?&string`), as in Rust `Option<&str>`. The native connection remains a unique owner; its handle is closed by Drop. Unicode whitespace and the source parser's character-iterator offsets are preserved.
