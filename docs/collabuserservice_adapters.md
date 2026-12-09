# Collaboration user service translation

Rank 887 implements all four UserService operations, request endpoints and JSON bodies, bearer and content-type headers, request-building/transport/decoding error context, reqwest client/server-status rejection, user-field conversion, and every channel-member kind/role branch. The root channel ID is sent for member search. Base URLs are not trimmed, matching the source formatting.

CloudUserService exclusively owns its base URL, API key and client handle. HttpClient clones share a real Arc-backed HttpLease; final release calls the adapter destructor. Service methods borrow that owner and query/channel inputs, while requests, responses and ID vectors move. Domain conversion consumes an InternalUser and explicitly clones its string fields into the returned owner, avoiding partial-field cleanup ambiguity in the current compiler. Output snapshots retain no response/body borrow.

HttpClient.build and execute are typed boundaries for reqwest request construction and asynchronous HTTP execution. They consume their request; execute returns an owned status/body result. A native adapter may block or drive its async executor before returning. Missing defaults return explicit errors. Response.body_error represents native body-read or UTF-8 errors before JSON decoding. JSON encoding/decoding and all selected service decisions execute in this module.

Internal API records, database Channel/UserId and protobuf records are typed sibling adapters. Legacy IDs use i32, and the protobuf user ID uses the corresponding u64 cast. Proto member kinds/roles remain typed named values; native protobuf numeric encoding belongs to that adapter. Channel.root_id is the database-provided root ID, not the leaf ID. UserLookup and ChannelSearch are owning wrappers for Rust Result<Option<User>> and the two-vector tuple. The cfg(test-support) fake service is outside production inventory and is replaced by focused deterministic behavior tests.

Original production comments are retained in source_comments.v. Native cloud-network integration is not claimed by standalone validation.
