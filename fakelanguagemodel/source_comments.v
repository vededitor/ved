module fakelanguagemodel

// Original production comments, kept verbatim for source correspondence.

// crates/language_model/src/fake_provider.rs:13
/// A provider for tests that serves any model id and records every request.

// crates/language_model/src/fake_provider.rs:14
///

// crates/language_model/src/fake_provider.rs:15
/// Tests get models with [`Self::model`] and drive responses to the requests

// crates/language_model/src/fake_provider.rs:16
/// the provider has received, like `send_last_text`.

// crates/language_model/src/fake_provider.rs:128
/// A provider offering one model, with id `fake`.

// crates/language_model/src/fake_provider.rs:141
/// The model this provider offers as `id`, adding it with default

// crates/language_model/src/fake_provider.rs:142
/// capabilities if it isn't offered yet.

// crates/language_model/src/fake_provider.rs:147
/// Changes the capabilities of the model offered as `id`, adding it first

// crates/language_model/src/fake_provider.rs:148
/// if needed, and returns the updated model.

// crates/language_model/src/fake_provider.rs:192
/// Requests still streaming, to any model, oldest first.

// crates/language_model/src/fake_provider.rs:202
/// Requests still streaming to `model`, oldest first.

// crates/language_model/src/fake_provider.rs:217
/// Streams `chunk` as text to the oldest pending `request` to `model`.

// crates/language_model/src/fake_provider.rs:231
/// Streams `event` to the oldest pending `request` to `model`.

// crates/language_model/src/fake_provider.rs:242
/// Streams `error` to the oldest pending `request` to `model`.

// crates/language_model/src/fake_provider.rs:253
/// Ends the stream of the oldest pending `request` to `model`.

// crates/language_model/src/fake_provider.rs:260
/// Whether the oldest pending `request` to `model` has ended or had its

// crates/language_model/src/fake_provider.rs:261
/// receiver dropped.

// crates/language_model/src/fake_provider.rs:271
/// Streams `chunk` as text to the most recent pending request to `model`.

// crates/language_model/src/fake_provider.rs:276
/// Streams `event` to the most recent pending request to `model`.

// crates/language_model/src/fake_provider.rs:286
/// Streams `error` to the most recent pending request to `model`.

// crates/language_model/src/fake_provider.rs:296
/// Ends the stream of the most recent pending request to `model`.
