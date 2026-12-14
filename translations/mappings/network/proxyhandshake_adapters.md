# Proxy handshake dependencies

`Url` accepts validated components from the external URL parser, matching the Rust `&Url` input. Its username and optional password are still percent encoded. Hosts must already be canonical and unbracketed. Proxy scheme/default port selection, credential decoding, redaction, NO_PROXY matching and error messages are implemented locally.

`new_handshake` is the typed placeholder for the separate, unselected `handshake.rs` state machine and returns an explicit error. Socket/TLS drivers also live in unselected siblings and are not represented as successful operations. Owned strings move; readers borrow and explicit cloning duplicates storage.
