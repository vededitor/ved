// SPDX-License-Identifier: GPL-3.0-or-later
// Exact source comment ledger; adapted ownership notes accompany executable V logic.
module bedrock

// bedrock.rs:L98:C001
// /// Credentials stored in the keychain for static authentication.

// bedrock.rs:L99:C002
// /// Region is handled separately since it's orthogonal to auth method.

// bedrock.rs:L108:C003
// /// Resolved authentication configuration for Bedrock.

// bedrock.rs:L109:C004
// /// Settings take priority over UX-provided credentials.

// bedrock.rs:L112:C005
// /// Use default AWS credential provider chain (IMDSv2, PodIdentity, env vars, etc.)

// bedrock.rs:L114:C006
// /// Use AWS named profile from ~/.aws/credentials or ~/.aws/config

// bedrock.rs:L116:C007
// /// Use AWS SSO profile

// bedrock.rs:L118:C008
// /// Use IAM credentials (access key + secret + optional session token)

// bedrock.rs:L124:C009
// /// Use Bedrock API Key (bearer token authentication)

// bedrock.rs:L129:C010
// /// Convert stored credentials to the appropriate auth variant.

// bedrock.rs:L130:C011
// /// Prefers API key if present, otherwise uses IAM credentials.

// bedrock.rs:L169:C012
// /// IMDSv2, PodIdentity, env vars, etc.

// bedrock.rs:L210:C013
// /// The URL of the base AWS service.

// bedrock.rs:L211:C014
// ///

// bedrock.rs:L212:C015
// /// Right now we're just using this as the key to store the AWS credentials

// bedrock.rs:L213:C016
// /// under in the keychain.

// bedrock.rs:L216:C017
// // These environment variables all use a `ZED_` prefix because we don't want to overwrite the user's AWS credentials.

// bedrock.rs:L223:C018
// /// AWS Regions where the `bedrock-mantle` endpoint is available.

// bedrock.rs:L224:C019
// /// See <https://docs.aws.amazon.com/bedrock/latest/userguide/bedrock-mantle.html#regions>.

// bedrock.rs:L246:C020
// /// Auth resolved for one request, shared by the Converse and Mantle APIs.

// bedrock.rs:L335:C021
// /// The resolved authentication method. Settings take priority over UX credentials.

// bedrock.rs:L337:C022
// /// A copy of the provider settings, replaced by the settings observer

// bedrock.rs:L338:C023
// /// together with the auth and listing that depend on them.

// bedrock.rs:L340:C024
// /// Whether credentials came from environment variables (only relevant for static credentials)

// bedrock.rs:L345:C025
// /// AWS credentials that expire, such as those from SSO, STS or a credential

// bedrock.rs:L346:C026
// /// process, reused until shortly before they expire. Credentials without an

// bedrock.rs:L347:C027
// /// expiry are resolved for every request instead, because the AWS SDK never

// bedrock.rs:L348:C028
// /// rereads credential files and external tools rewrite them.

// bedrock.rs:L350:C029
// /// Incremented on every auth change, so credentials resolved for earlier

// bedrock.rs:L351:C030
// /// auth are not cached once they arrive.

// bedrock.rs:L356:C031
// /// The last successful listing for the current auth, Region and endpoint.

// bedrock.rs:L358:C032
// /// Why the latest listing attempt failed, if it did.

// bedrock.rs:L361:C033
// /// What the public capability catalog says about Bedrock's models. It is

// bedrock.rs:L362:C034
// /// empty until the catalog has loaded.

// bedrock.rs:L376:C035
// /// How long before expiry cached AWS credentials are replaced, so a request

// bedrock.rs:L377:C036
// /// that streams for a while does not outlive them.

// bedrock.rs:L380:C037
// /// How long resolving AWS credentials may take before the request fails,

// bedrock.rs:L381:C038
// /// matching the AWS SDK's default identity cache load timeout. Without it a

// bedrock.rs:L382:C039
// /// hung credential process or metadata endpoint would stall the request.

// bedrock.rs:L385:C040
// /// The Bedrock bearer token the AWS SDK would find in the environment, looked

// bedrock.rs:L386:C041
// /// up with `environment_variable`.

// bedrock.rs:L387:C042
// ///

// bedrock.rs:L388:C043
// /// Unless a token is configured explicitly, the SDK prefers this token over any

// bedrock.rs:L389:C044
// /// AWS credentials when it builds a client, so it is honored before resolving

// bedrock.rs:L390:C045
// /// credentials. Like the SDK, this checks the Bedrock-specific variable, then

// bedrock.rs:L391:C046
// /// the generic one, and uses a set value even when it is empty.

// bedrock.rs:L449:C047
// /// Sets the auth method and drops credentials resolved for the old one.

// bedrock.rs:L456:C048
// /// Switches to `auth` and lists the models it can reach.

// bedrock.rs:L471:C049
// /// Whether requests go to a custom endpoint, which stands in for

// bedrock.rs:L472:C050
// /// `bedrock-runtime` only. It does not serve the listing APIs, and

// bedrock.rs:L473:C051
// /// credentials for it need not be valid for AWS.

// bedrock.rs:L481:C052
// /// Whether the models that the capability catalog names for the Region

// bedrock.rs:L482:C053
// /// stand in for Bedrock's own listing: a custom endpoint does not serve

// bedrock.rs:L483:C054
// /// one, and the credentials in use may not be allowed to ask for it.

// bedrock.rs:L491:C055
// // Dropping the previous task cancels its requests, so a listing for

// bedrock.rs:L492:C056
// // earlier auth or settings is never applied.

// bedrock.rs:L495:C057
// // Dropping the catalog task as well cancels its fetch in flight, so

// bedrock.rs:L496:C058
// // nothing fetched for the old sign-in is applied afterwards.

// bedrock.rs:L511:C059
// // One deadline covers every listing call and page, so a stalled call

// bedrock.rs:L512:C060
// // cannot leave the model list loading forever.

// bedrock.rs:L555:C061
// /// Loads the capability catalog from disk, fetches it when that copy is

// bedrock.rs:L556:C062
// /// missing or old, and then fetches it again every hour. The catalog is

// bedrock.rs:L557:C063
// /// public, so the task does not depend on which credentials are in use.

// bedrock.rs:L629:C064
// // Reserve the position synchronously, even if the caller drops its result

// bedrock.rs:L630:C065
// // or the executor polls a later save first.

// bedrock.rs:L705:C066
// /// Resolve authentication. Settings take priority over UX-provided credentials.

// bedrock.rs:L717:C067
// // Step 2: No settings auth method - try to load static credentials

// bedrock.rs:L721:C068
// /// Load static credentials from environment variables or keychain.

// bedrock.rs:L729:C069
// // Try environment variables first

// bedrock.rs:L767:C070
// // If we got auth from env vars, use it

// bedrock.rs:L777:C071
// // Try keychain

// bedrock.rs:L781:C072
// // A sign-out or newer sign-in may have happened while the keychain

// bedrock.rs:L782:C073
// // was read.

// bedrock.rs:L810:C074
// /// Get the resolved region. Checks env var, then settings, then defaults to us-east-1.

// bedrock.rs:L863:C075
// /// A model this provider offers, served by either the Converse API or Mantle.

// bedrock.rs:L925:C076
// /// Every model this provider offers, keyed by id: the Converse models

// bedrock.rs:L926:C077
// /// Bedrock listed with settings entries added or overriding them, then

// bedrock.rs:L927:C078
// /// the Mantle models from settings. A Mantle model replaces a Converse

// bedrock.rs:L928:C079
// /// model with the same id, so each id is offered and served exactly once.

// bedrock.rs:L993:C080
// /// The offered model with the greatest id under `prefix`, which is the

// bedrock.rs:L994:C081
// /// newest because Bedrock ids embed the version. Models that Bedrock

// bedrock.rs:L995:C082
// /// lists as legacy are skipped.

// bedrock.rs:L1028:C083
// /// The current configuration of `model`, if this provider still offers it.

// bedrock.rs:L1042:C084
// /// The Converse model a settings entry describes. The entry's name is sent as

// bedrock.rs:L1043:C085
// /// the model id exactly as written. An entry whose name Bedrock listed, or

// bedrock.rs:L1044:C086
// /// that the capability catalog knows, takes what it leaves unsaid from that

// bedrock.rs:L1045:C087
// /// model. Any other entry has only the capabilities it states.

// bedrock.rs:L1160:C088
// // The loop is replaced rather than added to: dropping the task

// bedrock.rs:L1161:C089
// // cancels its hourly timer.

// bedrock.rs:L1219:C090
// /// Resolves auth for one request, reusing unexpired cached credentials.

// bedrock.rs:L1229:C091
// /// [`Self::resolve_request_auth`], reading environment variables with

// bedrock.rs:L1230:C092
// /// `environment_variable` and resolving uncached auth with `resolve`.

// bedrock.rs:L1274:C093
// /// Resolves auth for one request to Bedrock, reusing the unexpired credentials

// bedrock.rs:L1275:C094
// /// cached in `state`. Environment variables are read with

// bedrock.rs:L1276:C095
// /// `environment_variable` and uncached auth is resolved with `resolve`.

// bedrock.rs:L1320:C096
// // Dropping `resolve_task` on timeout cancels the Tokio task.

// bedrock.rs:L1345:C097
// /// Fetches the capability catalog and stores the part that describes

// bedrock.rs:L1346:C098
// /// Bedrock's models at `cache_path`.

// bedrock.rs:L1361:C099
// /// How long listing models may take. Zed's HTTP client applies no timeout of

// bedrock.rs:L1362:C100
// /// its own to AWS SDK requests.

// bedrock.rs:L1365:C101
// /// The AWS SDK configuration for one request from already-resolved auth. The

// bedrock.rs:L1366:C102
// /// profile still applies, since it can configure more than credentials.

// bedrock.rs:L1386:C103
// // https://github.com/smithy-lang/smithy-rs/pull/4241

// bedrock.rs:L1391:C104
// /// Builds a client for the Bedrock control plane, which lists models. The

// bedrock.rs:L1392:C105
// /// `endpoint_url` setting does not apply to it: that setting names a

// bedrock.rs:L1393:C106
// /// `bedrock-runtime` endpoint, which does not serve the listing APIs.

// bedrock.rs:L1407:C107
// /// Builds a Converse client for one request from already-resolved auth.

// bedrock.rs:L1428:C108
// /// The id that the `anthropic` crate knows the Claude model behind `model`

// bedrock.rs:L1429:C109
// /// by, which is the Bedrock id without its `anthropic.` namespace.

// bedrock.rs:L1437:C110
// /// Claude models that think when a request has no `thinking` field, so that

// bedrock.rs:L1438:C111
// /// turning thinking off takes an explicit `disabled`. Neither listing source

// bedrock.rs:L1439:C112
// /// records this.

// bedrock.rs:L1446:C113
// /// Whether `model` is driven through OpenAI's request conventions.

// bedrock.rs:L1455:C114
// // Deliberately drop opaque history if discovery later identifies the foundation:

// bedrock.rs:L1456:C115
// // a missed replay is preferable to sending a signed block to the wrong model.

// bedrock.rs:L1465:C116
// /// Whether thinking can be turned off. This does not govern history replay.

// bedrock.rs:L1505:C117
// // Add support for None - we'll filter tool calls at response

// bedrock.rs:L1677:C118
// /// Special-cases Mantle authorization failures with a message that points at

// bedrock.rs:L1678:C119
// /// the separate `bedrock-mantle` IAM policy namespace instead of regular

// bedrock.rs:L1679:C120
// /// `bedrock-runtime` permissions.

// bedrock.rs:L1702:C121
// /// The AWS profile named by profile or SSO auth, if any.

// bedrock.rs:L1713:C122
// /// Resolves provider settings into concrete request auth. A configured Bedrock

// bedrock.rs:L1714:C123
// /// API key is sent as bearer auth; every other method resolves AWS

// bedrock.rs:L1715:C124
// /// credentials to sign the request with SigV4.

// bedrock.rs:L1873:C125
// /// The most recently completed message item, used to detect Mantle's cumulative

// bedrock.rs:L1874:C126
// /// snapshot replays.

// bedrock.rs:L1881:C127
// /// Adapts Mantle's cumulative Responses message snapshots to incremental events.

// bedrock.rs:L1882:C128
// ///

// bedrock.rs:L1883:C129
// /// Mantle can emit a new message item containing all text produced so far, then

// bedrock.rs:L1884:C130
// /// replay the corresponding output deltas. The shared OpenAI mapper assumes each

// bedrock.rs:L1885:C131
// /// delta is new text, so forwarding those events directly duplicates the reply.

// bedrock.rs:L1886:C132
// ///

// bedrock.rs:L1887:C133
// /// Only adjacent, same-phase, strict-prefix extensions are collapsed. Equal,

// bedrock.rs:L1888:C134
// /// shrinking, divergent, or different-phase messages stay visible. Any non-message

// bedrock.rs:L1889:C135
// /// output item (reasoning, tool call, etc.) is a hard boundary: it is forwarded

// bedrock.rs:L1890:C136
// /// unchanged and clears the snapshot used for collapsing, so a message after a

// bedrock.rs:L1891:C137
// /// tool call is never merged with the one before it.

// bedrock.rs:L2060:C138
// // The message was merged into the previous one, so the phase/

// bedrock.rs:L2061:C139
// // reasoning metadata this `OutputItemDone` would otherwise emit

// bedrock.rs:L2062:C140
// // again is already reflected by the metadata emitted earlier.

// bedrock.rs:L2128:C141
// // Strict same-phase extension: previous text is a proper prefix of

// bedrock.rs:L2129:C142
// // the new snapshot. Collapse the replayed prefix and emit only the

// bedrock.rs:L2130:C143
// // suffix.

// bedrock.rs:L2141:C144
// // The snapshot is still a prefix of (or equal to) the previous

// bedrock.rs:L2142:C145
// // message. A genuine cumulative replay keeps growing past the

// bedrock.rs:L2143:C146
// // previous text, so defer the decision and withhold emission

// bedrock.rs:L2144:C147
// // until it either exceeds the previous text or diverges.

// bedrock.rs:L2150:C148
// // Diverged from the previous message, had a different phase, or there

// bedrock.rs:L2151:C149
// // was no previous message: this is an independent message.

// bedrock.rs:L2234:C150
// // The message never exceeded or diverged from the previous one, so

// bedrock.rs:L2235:C151
// // it could not be confirmed as a cumulative replay. Treat it as an

// bedrock.rs:L2236:C152
// // independent message: emit the withheld StartMessage and any text

// bedrock.rs:L2237:C153
// // accumulated while deferring the decision.

// bedrock.rs:L2264:C154
// // When merging into the previous message, the phase/reasoning metadata

// bedrock.rs:L2265:C155
// // can't have changed since it was last emitted (a merge only happens for

// bedrock.rs:L2266:C156
// // adjacent, same-phase messages with no reasoning item in between), so

// bedrock.rs:L2267:C157
// // suppress both the StartMessage and the now-redundant ReasoningDetails.

// bedrock.rs:L2489:C158
// // Convert tool use to an error message if model decided to call it

// bedrock.rs:L2511:C159
// // OpenAI expects parallel tool results before their sibling images.

// bedrock.rs:L2512:C160
// // <https://docs.aws.amazon.com/bedrock/latest/APIReference/API_runtime_ToolResultContentBlock.html>

// bedrock.rs:L2565:C161
// // Track whether messages contain tool content - Bedrock requires toolConfig

// bedrock.rs:L2566:C162
// // when tool blocks are present, so we may need to add a dummy tool

// bedrock.rs:L2620:C163
// // DeepSeekR1 doesn't support thinking blocks

// bedrock.rs:L2621:C164
// // And the AWS API demands that you strip them

// bedrock.rs:L2625:C165
// // Thinking blocks without a signature are invalid

// bedrock.rs:L2626:C166
// // (e.g. from cancellation mid-think) and must be

// bedrock.rs:L2627:C167
// // stripped to avoid API errors.

// bedrock.rs:L2646:C168
// // DeepSeekR1 doesn't support thinking blocks

// bedrock.rs:L2647:C169
// // And the AWS API demands that you strip them

// bedrock.rs:L2668:C170
// // Bedrock API requires valid JsonValue, not null, for tool use input

// bedrock.rs:L2856:C171
// // Bedrock requires toolConfig when messages contain tool use/result blocks.

// bedrock.rs:L2857:C172
// // If no tools are defined but messages contain tool content (e.g., when

// bedrock.rs:L2858:C173
// // summarising a conversation that used tools), add a dummy tool to satisfy

// bedrock.rs:L2859:C174
// // the API requirement.

// bedrock.rs:L2890:C175
// // For None, we still use Auto but will filter out tool calls in the response

// bedrock.rs:L2932:C176
// // Sonnet 5.5 rejects `disabled`; this is its lowest thinking mode.

// bedrock.rs:L2958:C177
// // Halving a binding cap leaves room for the answer. Below the 1,024-token

// bedrock.rs:L2959:C178
// // minimum, leave budget thinking off for this request.

// bedrock.rs:L2960:C179
// // https://platform.claude.com/docs/en/build-with-claude/extended-thinking#budget-rules-and-tuning

// bedrock.rs:L2968:C180
// // Thinking and sampling controls are incompatible on Anthropic requests.

// bedrock.rs:L2969:C181
// // https://platform.claude.com/docs/en/build-with-claude/thinking#sampling-parameters

// bedrock.rs:L3027:C182
// // Preserve opaque reasoning and its source independently of optional catalog

// bedrock.rs:L3028:C183
// // metadata, so a catalog refresh cannot change an existing thread's replay.

// bedrock.rs:L3089:C184
// // A reasoning block can span multiple binary deltas.

// bedrock.rs:L3169:C185
// // Some models (e.g. Kimi) send EndTurn even when

// bedrock.rs:L3170:C186
// // they've made tool calls. Trust the content over

// bedrock.rs:L3171:C187
// // the stop reason.

// bedrock.rs:L3268:C188
// // We don't log an error, because "not signed in" is also an error.

// bedrock.rs:L3414:C189
// // Determine if credentials can be reset

// bedrock.rs:L3415:C190
// // Settings-derived auth (non-ApiKey) cannot be reset from UI
