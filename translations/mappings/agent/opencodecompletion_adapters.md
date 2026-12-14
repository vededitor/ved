# OpenCode protocol completion dispatch (rank 870)

Both production functions and all source comments are translated. Dispatch
retains all four protocol branches, converter arguments, endpoint-prefix rules,
thinking gates, Anthropic binding removal, DeepSeek assistant-field repair,
Google token-limit adjustment and each protocol's event-mapper identity.

`new_config` borrows model, URL, credentials and headers, then gives
`CompletionConfig` independent owned copies. This is an intentional storage
adaptation: current V accepted an explicit-lifetime borrowed config returned
from local storage, including subsequent reads of its key/model. Owned snapshots
prevent that dangling-reference path without changing dispatch behavior. The
source request and config are consumed; conversion and transport receive owned
payloads. Returned streams retain an Arc-owned polling resource. Dispatch does
not collect events or replace lazy streaming with an event array.

`CompletionServices` is the typed attachment boundary for the missing sibling
converters, catalog reasoning normalization, HTTP protocol calls and event
mappers. It receives every source argument in `ConversionOptions`,
`TransportConfig` and `MapperConfig`. Request `extra` fields preserve opaque
cross-module data for the attachment. Credentials/headers copied into a transport
call are independent owners, so the transport may safely retain them. Native
async scheduling and complete provider-specific wire schemas belong to those
attachments. `MissingServices` returns explicit errors; it never reports a
successful dummy completion. The supplied test services assert dispatch
arguments and retain a lazy polling resource, including errors and stream drops.

Callers attach the shared HTTP client through `HttpClient.id`; the service owns
the corresponding native client, while dispatch borrows its typed token.
Conversion, transport and mapping failures propagate without erasing a concrete
`CompletionError` or its provider fields. Ownership fixtures check consumed
requests/configs and safe return of a config built from local inputs.
