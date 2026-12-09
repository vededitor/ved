module settingsaction

// Original production comments, kept verbatim for source correspondence.

// crates/settings_content/src/action.rs:10
/// The value of an entry in `command_aliases`, either a registered action name

// crates/settings_content/src/action.rs:11
/// or an arbitrary string, for example, a vim command like `"w"` or `"wq"`.

// crates/settings_content/src/action.rs:12
///

// crates/settings_content/src/action.rs:13
/// This is a separate type from `ActionName` on purpose, as `ActionName` is

// crates/settings_content/src/action.rs:14
/// also used by keymap bindings, which only accept registered action names, and

// crates/settings_content/src/action.rs:15
/// we don't want to weaken those guarantees and accept any arbitrary string.

// crates/settings_content/src/action.rs:25
/// Build the runtime schema, an `anyOf` whose entries are the same as the

// crates/settings_content/src/action.rs:26
/// ones produced by [`ActionName::build_schema`] plus a final fallback for

// crates/settings_content/src/action.rs:27
/// arbitrary strings that aren't registered actions.

// crates/settings_content/src/action.rs:53
// Since we accept any arbitrary string, besides the list of registered

// crates/settings_content/src/action.rs:54
// action names, we'll add any string that uses a `::` pattern to the

// crates/settings_content/src/action.rs:55
// list of exclusions, ensuring we display a warning in that case,

// crates/settings_content/src/action.rs:56
// otherwise the user might be led into thinking they've typed a valid

// crates/settings_content/src/action.rs:57
// action name when that's not the case.

// crates/settings_content/src/action.rs:86
/// Returns `true` as a placeholder.

// crates/settings_content/src/action.rs:87
///

// crates/settings_content/src/action.rs:88
/// The real schema, an `anyOf` of every registered action name with action

// crates/settings_content/src/action.rs:89
/// documentation and deprecation metadata, as well as any arbitrary string,

// crates/settings_content/src/action.rs:90
/// cannot be produced here because `JsonSchema::json_schema` receives no

// crates/settings_content/src/action.rs:91
/// runtime context. It is instead built by call sites that do have access

// crates/settings_content/src/action.rs:92
/// to the GPUI action registry using [`CommandAliasTarget::build_schema`].

// crates/settings_content/src/action.rs:98
/// The name of a registered GPUI action, serialized as a plain JSON string, for

// crates/settings_content/src/action.rs:99
/// example, "editor::Cancel"` or `"workspace::CloseActiveItem"`.

// crates/settings_content/src/action.rs:100
///

// crates/settings_content/src/action.rs:101
/// This newtype exists so that settings fields like `command_aliases`, or the

// crates/settings_content/src/action.rs:102
/// keymap file bindings, can request JSON-schema auto completion over the set

// crates/settings_content/src/action.rs:103
/// of actions known at runtime.

// crates/settings_content/src/action.rs:108
/// Small helper function to populate the schema's `deprecationMessage` field with the

// crates/settings_content/src/action.rs:109
/// provided deprecation message.

// crates/settings_content/src/action.rs:114
/// Small helper function to populate the schema's `description` field with the

// crates/settings_content/src/action.rs:115
/// provided description.

// crates/settings_content/src/action.rs:125
/// Build the JSON schema to be used for `$defs/ActionName`, basically an

// crates/settings_content/src/action.rs:126
/// `anyOf` of all of the available actions with per-action documentation

// crates/settings_content/src/action.rs:127
/// and deprecation metadata attached.

// crates/settings_content/src/action.rs:172
/// The name under which this type should be stored in a generator's `$defs`

// crates/settings_content/src/action.rs:173
/// map when schemars encounters it during schema generation.

// crates/settings_content/src/action.rs:174
/// Keeping it stable as `"ActionName"` lets consumers reference it by

// crates/settings_content/src/action.rs:175
/// `#/$defs/ActionName` and lets [`util::schemars::replace_subschema`] look

// crates/settings_content/src/action.rs:176
/// it up at runtime to swap in the real schema.

// crates/settings_content/src/action.rs:181
/// Returns `true` as a placeholder.

// crates/settings_content/src/action.rs:182
///

// crates/settings_content/src/action.rs:183
/// The real schema, an `anyOf` of every registered action name with action

// crates/settings_content/src/action.rs:184
/// documentation and deprecation metadata, cannot be produced here because

// crates/settings_content/src/action.rs:185
/// `JsonSchema::json_schema` receives no runtime context. It is instead

// crates/settings_content/src/action.rs:186
/// built by call sites that do have access to the GPUI action registry

// crates/settings_content/src/action.rs:187
/// using [`ActionName::build_schema`].

// crates/settings_content/src/action.rs:193
/// A GPUI action together with its input data, serialized as a two-element JSON

// crates/settings_content/src/action.rs:194
/// array of the form `["namespace::Name", { ... }]`, for example,

// crates/settings_content/src/action.rs:195
/// `["pane::ActivateItem", { "index": 0 }]`.

// crates/settings_content/src/action.rs:201
/// The name under which this type should be stored in a generator's `$defs`

// crates/settings_content/src/action.rs:202
/// map when schemars encounters it during schema generation.

// crates/settings_content/src/action.rs:203
/// Keeping it stable as `"ActionWithArguments"` lets consumers reference it

// crates/settings_content/src/action.rs:204
/// by `#/$defs/ActionWithArguments` and lets

// crates/settings_content/src/action.rs:205
/// [`util::schemars::replace_subschema`] look it up at runtime to swap in

// crates/settings_content/src/action.rs:206
/// the real schema.

// crates/settings_content/src/action.rs:211
/// Returns `true` as a placeholder.

// crates/settings_content/src/action.rs:212
///

// crates/settings_content/src/action.rs:213
/// The real schema, an `anyOf` of every registered action name that

// crates/settings_content/src/action.rs:214
/// supports arguments, with action documentation and deprecation metadata,

// crates/settings_content/src/action.rs:215
/// cannot be produced here because `JsonSchema::json_schema` receives no

// crates/settings_content/src/action.rs:216
/// runtime context. At the time of writing, it is instead built by

// crates/settings_content/src/action.rs:217
/// [`KeymapFile::generate_json_schema`], where all of the runtime

// crates/settings_content/src/action.rs:218
/// information is available.
