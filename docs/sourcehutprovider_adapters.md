# SourceHut provider boundaries

The rank854 port retains all eleven source functions, including self-host
detection, `.git` repository-name distinctions, commit/file URL construction and
zero-based selection conversion. `SourceHut`, parsed remotes and request records
own their strings. Accessors borrow the provider and return independent owners;
the file-permalink API consumes its remote and request as Rust does.

The shared Git request types and `RemoteUrl` parser are represented by typed
records in `provider.v`. The V standard `net.urllib` implementation supplies URL
parsing and resolution. No request to a hosting provider is made by this module.
It retains the source's heuristic self-host check for the substring `sourcehut`.
The missing provider registry can attach these methods to its common interface.

The recorded gate covers SSH/HTTPS remotes, public/self-hosted distinction,
repository suffixes, line fragments, owned clones and imported move checking.
It does not claim integration with the complete Git provider registry.
