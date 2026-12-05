# Google AI client ownership translation

`googleaiclient` translates rank 280, `crates/google_ai/src/google_ai.rs`, at
Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Both production
ranges, lines 1–464 and 561–1105, are included. The map records all 28 functions
and all 56 production comment tokens. The sibling `completion` module is an
imported dependency, not part of this source file.

## Local implementation

The V code implements the catalog's segment exclusions and ASCII version test,
required generation method and positive token limits, display-name fallback,
thinking budget/level capabilities, ordered level ranges and defaults. Catalog
pagination uses `v1beta`, requests 1,000 entries, follows every nonempty next
token, and preserves API order and duplicate entries. It trims trailing slashes
only for catalog URLs and trims API-key whitespace using Rust's Unicode set.

Request validation checks a model, at least one content item and nonempty parts
in the first user content only. The model field is emptied before serialization
because its ID is embedded in the streaming URL. Streaming URLs preserve the
source's exact interpolation, including an existing trailing slash and raw API
key/model bytes. HTTP construction and serialization failures retain their
distinct completion-error categories. Catalog send failures use the parsed
URL host or the supplied API URL; streaming send failures use the supplied API
URL directly.

Each SSE hop accepts only lines beginning with `data: `, ignores other lines,
and skips a whitespace-trimmed `[DONE]` payload without ending the stream. A
short stream can yield a later item after a decoding or line-read error. Long
decode owns the client and request across hops, removes continuation tokens from
returned candidates, remembers the latest checkpoint across every candidate,
and requires both a `CONTINUATION` finish reason and a fresh token to open the
next hop. It replaces an exhausted body only after the new hop opens. The outer
stream releases its entire state after its first error or final EOF.

Provider error mapping handles Google's HTTP 400 invalid-key conventions,
preserves the parsed status string, falls back to the raw response body when
decoding fails, and uses the translated `languagemodelcore` classification.
`Retry-After` reads the first matching header, applies HTTP's ASCII header-text
contract, then accepts only a Rust-compatible unsigned integer (including a
leading `+`), with checked overflow. Whitespace and HTTP-date forms are rejected.
The core's existing retry-delay representation is seconds as `f64`.

## Required native contracts

The interfaces have no success-producing default implementations. They expose
the imported HTTP, URL, and serde operations only; native implementations do not
perform catalog filtering, request validation, SSE framing, continuation logic,
or error classification.

| Interface | Required behavior |
| --- | --- |
| `HttpClient.build_request` | Implement the native request builder and `CustomHeaders` behavior for the supplied ordered headers, method, URI and owned body; reject invalid header/URI data as the pinned Rust builder does. |
| `HttpClient.start_send` / `ResponseFuture.wait` | Own the supplied request and any native client captures, await the native executor operation, return status/header values plus an exclusively owned response body, and preserve transport failure. Waiting occurs outside the shared-client borrow guard. |
| `ResponseBody` | Implement `AsyncReadExt::read_to_string` with UTF-8 validation and `BufReader::lines` with its newline/CR handling. Return line errors without inventing a terminating sentinel; destruction closes/releases the native response. |
| `Urls.parse` / `NativeUrl` | Implement Rust `url::Url` parsing, `query_pairs_mut().append_pair`, URL serialization and optional `host_str`, including percent encoding, IDNA and existing query semantics. |
| `Codecs` | Implement only the typed `serde_json::to_string` and `from_str` operations for the schema below; reject malformed JSON/type mismatches, require required fields, and preserve arbitrary JSON values. |
| `StringSerializer` | Implement `Serializer::serialize_str` and deserialization of a JSON string. `ModelName.serialize` and `deserialize_model_name` apply the `models/` prefix locally, including the exact missing-prefix error. |

Borrowed native arguments last only for the current method call. An asynchronous
future or body must own its necessary captures. Native URL, HTTP client, future and body implementations must declare
`implements Drop`; their destructors release native resources exactly once. A native HTTP implementation must not reenter the same
client while its build/start method is borrowing it; concurrent owned futures
are allowed after those calls return.

## Serde schema and presence

The typed V records retain every source field. `Text {present, value}` represents
`Option<String>` exactly, including `Some("")`. A response's `has_candidates`
distinguishes `None` from `Some([])`; false requires an empty `candidates` array.
Other optional values use V options. Source `usize` wire fields use `u64`, as
in the pinned 64-bit source target; adapters for a narrower target must retain
its native bounds. Fields and enum variants are case-sensitive.

All names are camelCase except `FunctionCall`, `FunctionResponse`,
`FunctionDeclaration` and the error envelope, whose listed simple names remain
unchanged. `parameters_json_schema` is explicitly `parametersJsonSchema`.

| Type | Required wire rules |
| --- | --- |
| `GenerateContentRequest` | `model` defaults to empty and is omitted when empty; a present model uses the local `ModelName` string codec. `contents` is required. Optional `systemInstruction`, `generationConfig`, `safetySettings`, `tools`, `toolConfig` and `continuationToken` are omitted when absent. `continuationToken` defaults to absent. |
| `GenerateContentResponse` | `candidates`, `promptFeedback` and `usageMetadata` are optional and omitted when absent. |
| `GenerateContentCandidate` | `index`, `finishReason`, `finishMessage`, `safetyRatings`, `citationMetadata` and `continuationToken` are optional and omitted when absent. `content` defaults to `default_content()` only when missing; that default has empty parts and model role. |
| `Content` / `SystemInstruction` | `Content.parts` defaults to empty, but a present content's `role` is required. System-instruction `parts` is required. Roles are exactly `user` and `model`. |
| `Part` | Untagged variant order is FunctionCallPart, FunctionResponsePart, InlineDataPart, TextPart. Serialize without a V sum-type discriminator. |
| `TextPart` | `text` is required, `thought` defaults to false and is omitted when false using local `is_false`; optional `thoughtSignature` is omitted when absent. |
| `InlineDataPart` / blob | Required `inlineData`, containing required `mimeType` and `data` strings. |
| `FunctionCallPart` | Required `functionCall`, optional omitted `thoughtSignature`. |
| `FunctionResponsePart` | Required `functionResponse`. |
| `FunctionCall` | Required `name` string and arbitrary JSON `args`; optional `id` is omitted when absent. |
| `FunctionResponse` | Required `name` string and arbitrary JSON `response`; optional `id` is omitted when absent; `parts` defaults to empty and is omitted when empty. Parts here are InlineDataPart values. |
| `CitationSource` | Optional omitted `startIndex`, `endIndex`, `uri` and `license`. |
| `CitationMetadata` | `citationSources` defaults to empty on read; it is not omitted on serialization merely because it is empty. |
| `PromptFeedback` | `blockReason` and `blockReasonMessage` are optional/omitted. Optional `safetyRatings` emits JSON null when absent, preserving the source's lack of a skip attribute. |
| `UsageMetadata` | All six token-count options are omitted when absent: prompt, cached-content, candidates, tool-use-prompt, thoughts and total. Counts are unsigned 64-bit. |
| `ThinkingConfig` | Optional omitted `thinkingBudget` (u32), `thinkingLevel` and `includeThoughts`; defaults are absent. |
| `GenerationConfig` | Optional omitted `candidateCount`, `stopSequences`, `maxOutputTokens`, `temperature`, `topP`, `topK`, and `thinkingConfig`; floats follow serde_json's native numeric contract. |
| `SafetySetting` | Required enum `category` and `threshold`. |
| `SafetyRating` | Required category **string** preserves unknown provider categories; required enum `probability`; optional `blocked` defaults absent and is omitted when absent. |
| `Tool` / `ToolConfig` | Required `functionDeclarations` and `functionCallingConfig`, respectively. |
| `FunctionCallingConfig` | Required `mode`; optional omitted `allowedFunctionNames`. |
| `FunctionDeclaration` | Required `name` and `description`; optional arbitrary JSON `parameters` and `parametersJsonSchema` default absent and are omitted when absent. |
| `ModelsPage` / `ListModelEntry` | Page `models` defaults to empty; `nextPageToken` is optional. Each entry requires `name`; `displayName`, `inputTokenLimit` and `outputTokenLimit` are optional; `supportedGenerationMethods` defaults empty and `thinking` defaults false. |
| `GoogleErrorEnvelope` | Required `error` containing required string `message`, optional string `status` and default-empty `details`; each detail has optional string `reason`. Unknown fields are ignored as in the source serde derives. |

`Task` serializes to `generateContent`, `streamGenerateContent`, `embedContent`,
or `batchEmbedContents`. Thinking levels serialize to `MINIMAL`, `LOW`,
`MEDIUM`, `HIGH`, or `XHIGH`. Function-calling modes are `auto`, `any`, `none`.
Harm categories use `HARM_CATEGORY_` plus `UNSPECIFIED`, `DEROGATORY`, `TOXICITY`,
`VIOLENCE`, `SEXUAL`, `MEDICAL`, `DANGEROUS`, `HARASSMENT`, `HATE_SPEECH`,
`SEXUALLY_EXPLICIT`, or `DANGEROUS_CONTENT`. The unspecified threshold is
`HARM_BLOCK_THRESHOLD_UNSPECIFIED`; others are `BLOCK_LOW_AND_ABOVE`,
`BLOCK_MEDIUM_AND_ABOVE`, `BLOCK_ONLY_HIGH`, `BLOCK_NONE`. The unspecified
probability is `HARM_PROBABILITY_UNSPECIFIED`; others are `NEGLIGIBLE`, `LOW`,
`MEDIUM`, `HIGH`. Unknown enum strings are errors; numeric enum indices are
not accepted by these serde contracts.

## Ownership and verification

`ClientHandle` uses real `sync.arc` storage and `ClientWeak` checks actual weak
upgrade viability. A scoped atomic guard excludes simultaneous mutable native
calls without extending that exclusion across an await. Request values, response
bodies, futures, URL values, hops and outer streams are exclusive owners. Native
resources have explicit scoped cleanup on every error and success path; stream
destructors are idempotent. Lifetime-bound request and optional-string projections
allow borrowing without consuming owners. Model/request captures retained across
hops remain allocated until cancellation, EOF or error.

Sixteen behavior groups cover catalog boundaries and order, exact URL/header/body values,
first-user validation, model/effort helpers, HTTP error categories and retry
headers, precise SSE framing, continuation checkpoint replacement, missing-token
termination, error cleanup and cancellation. Native counters and Weak probes
check client/future/body/URL destruction and the old-body/new-request ordering.
The imported positive fixture checks shared identity/counts and final release;
negative fixtures reject reuse of consumed requests and response streams. The same
behavior executable also passes a focused GCC AddressSanitizer run with leak
detection disabled; native lifetime counts remain asserted by the tests.

Run `python3 scripts/validate_top400_batch6.py --module googleaiclient` with the
latest unmodified compiler refreshed by `scripts/update_v.sh`. The generated
receipt records compiler revision, source audit, file hashes and the actual
checks. These standalone checks exercise the local translation through controlled
native primitives; live HTTP, URL/serde integration and editor scheduling require
the specified adapters.
