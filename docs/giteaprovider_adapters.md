# Gitea provider (rank 877)

All production provider logic and comments are translated, including public and
self-hosted detection, remote parsing, permalink fragments, commit HTTP requests,
error handling, optional authors, and avatar size-query rewriting.

Local typed URL and Git request records supply the missing shared interfaces.
`HttpClient` is an explicitly supplied transport callback retained by `sync.arc`.
It receives an owned request and returns an owned response with all bytes. The
selected provider performs HTTP-status checking, UTF-8 validation and JSON
decoding itself. The callback must follow the requested redirect policy and
finish reading the response body before returning; native asynchronous transport
is a separate attachment. Transport errors preserve the request URL context.

The source rejects 4xx status codes, while other codes proceed to body decoding;
the V implementation preserves this distinction. Avatar URLs receive `s=128`
for Gravatar/Libravatar, `size=128` for hosts containing the provider's host, and
have their old query removed for other hosts, as in the source.

Provider accessors borrow and clone their owned result. Permalink construction
consumes its remote and request. Avatar requests consume a shared client handle;
the source's borrowed internal HTTP call does not consume the caller's remaining
clones. Tests cover transport requests, statuses, malformed UTF-8, null authors,
URL generation and shared-owner counts. Fixtures check the public move contract.
