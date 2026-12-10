module bedrockcatalog

// Original production comments (including documentation), in source order.

//! Lists the models that can be invoked through an inference profile, from
//! two Bedrock control plane calls. `ListInferenceProfiles` says which models
//! a Region reaches and through which profile. `ListFoundationModels` gives
//! each model's name and modalities.
//!
//! Neither call reports token limits, tool use or reasoning support. Those
//! come from the [`CapabilityCatalog`].
/// Models with an inference profile that the Converse API does not serve.
/// The foundation model a profile routes to. Every destination Region of a
/// profile serves the same model.
/// The models that can be invoked through an inference profile from one
/// Region, with the profiles that route to each of them.
/// The id Zed stores for the model: the foundation model id, or the ARN
/// of an application inference profile.
/// Every profile id and ARN that routes to this model.
// A Region can offer several geographies for one model. In this order,
// the first is the one that keeps requests closest to the Region.
// An application profile can only be invoked by its ARN.
/// Every model in the catalog, described by `capability_catalog`. A model
/// reachable through both a geographic and a global profile is routed
/// through the global one only when `allow_global` is set.
/// Whether Bedrock lists the model with this id as active rather than legacy.
/// The model that `request_id` resolves to, where `request_id` is a
/// foundation model id or the id or ARN of an inference profile.
/// Lists the models that `client` can reach through an inference profile in
/// its Region.
// An unfiltered listing is not documented to include the profiles
// created in the account, so each kind is requested by name.
