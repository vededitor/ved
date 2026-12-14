// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module keymapfile

// keymap_file.rs:L47:C001
// // Note that the doc comments on these are shown by json-language-server when editing the keymap, so

// keymap_file.rs:L48:C002
// // they should be considered user-facing documentation. Documentation is not handled well with

// keymap_file.rs:L49:C003
// // schemars-0.8 - when there are newlines, it is rendered as plaintext (see

// keymap_file.rs:L50:C004
// // https://github.com/GREsau/schemars/issues/38#issuecomment-2282883519). So for now these docs

// keymap_file.rs:L51:C005
// // avoid newlines.

// keymap_file.rs:L52:C006
// //

// keymap_file.rs:L53:C007
// // TODO: Update to schemars-1.0 once it's released, and add more docs as newlines would be

// keymap_file.rs:L54:C008
// // supported. Tracking issue is https://github.com/GREsau/schemars/issues/112.

// keymap_file.rs:L56:C009
// /// Keymap configuration consisting of sections. Each section may have a context predicate which

// keymap_file.rs:L57:C010
// /// determines whether its bindings are used.

// keymap_file.rs:L62:C011
// /// Keymap section which binds keystrokes to actions.

// keymap_file.rs:L65:C012
// /// Determines when these bindings are active. When just a name is provided, like `Editor` or

// keymap_file.rs:L66:C013
// /// `Workspace`, the bindings will be active in that context. Boolean expressions like `X && Y`,

// keymap_file.rs:L67:C014
// /// `X || Y`, `!X` are also supported. Some more complex logic including checking OS and the

// keymap_file.rs:L68:C015
// /// current file extension are also supported - see [the

// keymap_file.rs:L69:C016
// /// documentation](https://zed.dev/docs/key-bindings#contexts) for more details.

// keymap_file.rs:L72:C017
// /// This option enables specifying keys based on their position on a QWERTY keyboard, by using

// keymap_file.rs:L73:C018
// /// position-equivalent mappings for some non-QWERTY keyboards. This is currently only supported

// keymap_file.rs:L74:C019
// /// on macOS. See the documentation for more details.

// keymap_file.rs:L77:C020
// /// This keymap section's unbindings, as a JSON object mapping keystrokes to actions. These are

// keymap_file.rs:L78:C021
// /// parsed before `bindings`, so bindings later in the same section can still take precedence.

// keymap_file.rs:L81:C022
// /// This keymap section's bindings, as a JSON object mapping keystrokes to actions. The

// keymap_file.rs:L82:C023
// /// keystrokes key is a string representing a sequence of keystrokes to type, where the

// keymap_file.rs:L83:C024
// /// keystrokes are separated by whitespace. Each keystroke is a sequence of modifiers (`ctrl`,

// keymap_file.rs:L84:C025
// /// `alt`, `shift`, `fn`, `cmd`, `super`, or `win`) followed by a key, separated by `-`. The

// keymap_file.rs:L85:C026
// /// order of bindings does matter. When the same keystrokes are bound at the same context depth,

// keymap_file.rs:L86:C027
// /// the binding that occurs later in the file is preferred. For displaying keystrokes in the UI,

// keymap_file.rs:L87:C028
// /// the later binding for the same action is preferred.

// keymap_file.rs:L92:C029
// // This struct intentionally uses permissive types for its fields, rather than validating during

// keymap_file.rs:L93:C030
// // deserialization. The purpose of this is to allow loading the portion of the keymap that doesn't

// keymap_file.rs:L94:C031
// // have errors. The downside of this is that the errors are not reported with line+column info.

// keymap_file.rs:L95:C032
// // Unfortunately the implementations of the `Spanned` types for preserving this information are

// keymap_file.rs:L96:C033
// // highly inconvenient (`serde_spanned`) and in some cases don't work at all here

// keymap_file.rs:L97:C034
// // (`json_spanned_>value`). Serde should really have builtin support for this.

// keymap_file.rs:L106:C035
// /// Keymap action as a JSON value, since it can either be null for no action, or the name of the

// keymap_file.rs:L107:C036
// /// action, or an array of the name of the action and the action input.

// keymap_file.rs:L108:C037
// ///

// keymap_file.rs:L109:C038
// /// Unlike the other json types involved in keymaps (including actions), this doc-comment will not

// keymap_file.rs:L110:C039
// /// be included in the generated JSON schema, as it manually defines its `JsonSchema` impl. The

// keymap_file.rs:L111:C040
// /// actual schema used for it is automatically generated in `KeymapFile::generate_json_schema`.

// keymap_file.rs:L130:C041
// /// This is used when generating the JSON schema for the `KeymapAction` type, so that it can

// keymap_file.rs:L131:C042
// /// reference the keymap action schema.

// keymap_file.rs:L136:C043
// /// This schema will be replaced with the full action schema in

// keymap_file.rs:L137:C044
// /// `KeymapFile::generate_json_schema`.

// keymap_file.rs:L269:C045
// // Accumulate errors in order to support partial load of user keymap in the presence of

// keymap_file.rs:L270:C046
// // errors in context and binding parsing.

// keymap_file.rs:L288:C047
// // Leading space is to separate from the message indicating which section

// keymap_file.rs:L289:C048
// // the error occurred in.

// keymap_file.rs:L588:C049
// /// Creates a JSON schema generator, suitable for generating json schemas

// keymap_file.rs:L589:C050
// /// for actions

// keymap_file.rs:L597:C051
// // instead of using DefaultDenyUnknownFields, actions typically use

// keymap_file.rs:L598:C052
// // `#[serde(deny_unknown_fields)]` so that these cases are reported as parse failures. This

// keymap_file.rs:L599:C053
// // is because the rest of the keymap will still load in these cases, whereas other settings

// keymap_file.rs:L600:C054
// // files would not.

// keymap_file.rs:L677:C055
// // deprecationMessage is not part of the JSON Schema spec, but

// keymap_file.rs:L678:C056
// // json-language-server recognizes it.

// keymap_file.rs:L699:C057
// // This is a workaround for a json-language-server issue where it matches the first

// keymap_file.rs:L700:C058
// // alternative that matches the value's shape and uses that for documentation.

// keymap_file.rs:L701:C059
// //

// keymap_file.rs:L702:C060
// // In the case of the array validations, it would even provide an error saying that the name

// keymap_file.rs:L703:C061
// // must match the name of the first alternative.

// keymap_file.rs:L746:C062
// // Add an alternative for plain action names.

// keymap_file.rs:L764:C063
// // Add an alternative for actions with data specified as a [name, data] array.

// keymap_file.rs:L765:C064
// //

// keymap_file.rs:L766:C065
// // When a struct with no deserializable fields is added by deriving `Action`, an empty

// keymap_file.rs:L767:C066
// // object schema is produced. The action should be invoked without data in this case.

// keymap_file.rs:L893:C067
// // When replacing or removing a non-user binding, we may need to write an unbind entry

// keymap_file.rs:L894:C068
// // to suppress the original default binding.

// keymap_file.rs:L898:C069
// // if trying to replace a keybinding that is not user-defined, treat it as an add operation

// keymap_file.rs:L912:C070
// // if trying to remove a keybinding that is not user-defined, treat it as creating an

// keymap_file.rs:L913:C071
// // unbind entry for the removed action

// keymap_file.rs:L923:C072
// // Sanity check that keymap contents are valid, even though we only use it for Replace.

// keymap_file.rs:L924:C073
// // We don't want to modify the file if it's invalid.

// keymap_file.rs:L986:C074
// // if we are only changing the keybinding (common case)

// keymap_file.rs:L987:C075
// // not the context, etc. Then just update the binding in place

// keymap_file.rs:L1004:C076
// // if we are replacing the only binding in the section,

// keymap_file.rs:L1005:C077
// // just update the section in place, updating the context

// keymap_file.rs:L1006:C078
// // and the binding

// keymap_file.rs:L1032:C079
// // if we are replacing one of multiple bindings in a section

// keymap_file.rs:L1033:C080
// // with a context change, remove the existing binding from the

// keymap_file.rs:L1034:C081
// // section, then treat this operation as an add operation of the

// keymap_file.rs:L1035:C082
// // new binding with the updated context.

// keymap_file.rs:L1225:C083
// /// Compares a keymap file entry's action value against the target action

// keymap_file.rs:L1226:C084
// /// value. The target is built from a loaded binding's canonical action

// keymap_file.rs:L1227:C085
// /// name, while the file entry may still use a deprecated alias.

// keymap_file.rs:L1294:C086
// /// Describes the keybind to create

// keymap_file.rs:L1296:C087
// /// Describes the keybind to remove

// keymap_file.rs:L1315:C088
// // The keybind that is created

// keymap_file.rs:L1317:C089
// // The keybinding that was removed

// keymap_file.rs:L1319:C090
// // The source of the keybinding

// keymap_file.rs:L1386:C091
// // The reason use `keystroke.unparse(os)` instead of `keystroke.inner.unparse(os)`

// keymap_file.rs:L1387:C092
// // here is that, we want the user to use `ctrl-shift-4` instead of `ctrl-$`

// keymap_file.rs:L1388:C093
// // by default on Windows.

// keymap_file.rs:L1466:C094
// /// Runs a sequence of actions. Does not wait for asynchronous actions to complete before running

// keymap_file.rs:L1467:C095
// /// the next action. Currently only works in workspace windows.

// keymap_file.rs:L1468:C096
// ///

// keymap_file.rs:L1469:C097
// /// This action is special-cased in keymap parsing to allow it to access `App` while parsing, so

// keymap_file.rs:L1470:C098
// /// that it can parse its input actions.
