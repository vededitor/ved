module bedrockcapabilities

// Original production comments, keyed by pinned Rust source line.

// Rust line 1
// //! Reads what Bedrock's listing APIs do not report, such as token limits,

// Rust line 2
// //! tool use and reasoning controls, from the public models.dev catalog. The

// Rust line 3
// //! catalog also names the models to offer when Bedrock itself cannot be asked

// Rust line 4
// //! which ones exist.

// Rust line 17
// /// The geographies of cross-Region inference profiles, which prefix the ids

// Rust line 18
// /// of those profiles.

// Rust line 31
// /// Models that reject tools on `ConverseStream`, which is the only Converse

// Rust line 32
// /// operation Zed uses. The catalog records tool use for the model as a whole.

// Rust line 33
// ///

// Rust line 34
// /// <https://docs.aws.amazon.com/bedrock/latest/userguide/tool-use-client-side.html>

// Rust line 43
// /// The catalog lists the same effort and budget options for models that accept

// Rust line 44
// /// adaptive thinking and for these models, which require budget thinking.

// Rust line 46
// /// The vendors whose models take an effort through `reasoning.effort`.

// Rust line 49
// /// The geographies whose inference profiles serve `region`, nearest first.

// Rust line 64
// /// Splits an inference profile id into its geography and the id of the

// Rust line 65
// /// foundation model behind it.

// Rust line 72
// /// The model or profile id in `request_id`, which can also be an ARN.

// Rust line 84
// /// The id of the foundation model that `request_id` names, where

// Rust line 85
// /// `request_id` is a model id or the id or ARN of a cross-Region inference

// Rust line 86
// /// profile. Any other id, such as that of an application inference profile,

// Rust line 87
// /// is returned as it is.

// Rust line 142
// // Some entries repeat the context window as the output limit.

// Rust line 187
// /// How Zed drives the reasoning of `base_model_id`. The catalog says

// Rust line 188
// /// which controls a model has. The request fields that carry them depend

// Rust line 189
// /// on the vendor, and Zed sends only the two shapes it knows.

// Rust line 232
// /// What the models.dev catalog says about the models Bedrock serves, keyed by

// Rust line 233
// /// the model id or inference profile id that invokes each of them.

// Rust line 251
// /// Parses the catalog, or a part of it that holds the Bedrock provider.

// Rust line 252
// /// An entry that cannot be read is skipped, so that one malformed model

// Rust line 253
// /// does not hide the others.

// Rust line 260
// /// Decodes only the Bedrock section, validates it, and serializes that same

// Rust line 261
// /// section for the disk cache without decoding the response again.

// Rust line 283
// // An empty section is an error so that it never overwrites a usable cache.

// Rust line 295
// /// Prefers the requested profile, then the foundation model, then the

// Rust line 296
// /// lexicographically first profile of the same model.

// Rust line 316
// /// Describes the model that `request_id` invokes, where `request_id` is a

// Rust line 317
// /// foundation model id or the id or ARN of an inference profile, if the

// Rust line 318
// /// catalog knows it.

// Rust line 328
// /// The models that the catalog says have an inference profile serving

// Rust line 329
// /// `region`. This stands in for Bedrock's own listing when the

// Rust line 330
// /// credentials in use may not ask for it. It can name a profile that the

// Rust line 331
// /// Region does not offer, and such a request fails when it is sent.

// Rust line 352
// // Global profiles only serve commercial AWS Regions.

// Rust line 394
// // Newly listed streaming text models can precede the public catalog. Without

// Rust line 395
// // tools the agent cannot act; if the model rejects tools, Bedrock explains why.

// Rust line 405
// // Claude 4 and later name the family before the version. The catalog omits cache points.
