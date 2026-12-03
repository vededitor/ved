// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production-prefix comment ledger.
module settingsstore

// settings_store.rs:L48:C001
// // GPUI resolves these aliases, but they are not part of the platform font inventory.

// settings_store.rs:L58:C002
// /// The name of a key within the JSON file from which this setting should

// settings_store.rs:L59:C003
// /// be deserialized. If this is `None`, then the setting will be deserialized

// settings_store.rs:L60:C004
// /// from the root object.

// settings_store.rs:L66:C005
// /// A value that can be defined as a user setting.

// settings_store.rs:L67:C006
// ///

// settings_store.rs:L68:C007
// /// Settings can be loaded from a combination of multiple JSON files.

// settings_store.rs:L70:C008
// /// The name of the keys in the [`SettingsContent`] that should

// settings_store.rs:L71:C009
// /// always be written to a settings file, even if their value matches the default

// settings_store.rs:L72:C010
// /// value.

// settings_store.rs:L73:C011
// ///

// settings_store.rs:L74:C012
// /// This is useful for tagged [`SettingsContent`]s where the tag

// settings_store.rs:L75:C013
// /// is a "version" field that should always be persisted, even if the current

// settings_store.rs:L76:C014
// /// user settings match the current version of the settings.

// settings_store.rs:L79:C015
// /// Read the value from default.json.

// settings_store.rs:L80:C016
// ///

// settings_store.rs:L81:C017
// /// This function *should* panic if default values are missing,

// settings_store.rs:L82:C018
// /// and you should add a default to default.json for documentation.

// settings_store.rs:L185:C019
// /// Represents project settings in ssh projects as well as local projects

// settings_store.rs:L195:C020
// /// Sorted in order of precedence

// settings_store.rs:L285:C021
// /// Parameters that are used when generating some JSON schemas at runtime.

// settings_store.rs:L417:C022
// /// Add a new type of setting to the store.

// settings_store.rs:L453:C023
// /// Get the value of a setting.

// settings_store.rs:L454:C024
// ///

// settings_store.rs:L455:C025
// /// Panics if the given setting type has not been registered, or if there is no

// settings_store.rs:L456:C026
// /// value for this setting.

// settings_store.rs:L466:C027
// /// Get the value of a setting.

// settings_store.rs:L467:C028
// ///

// settings_store.rs:L468:C029
// /// Does not panic

// settings_store.rs:L476:C030
// /// Get all values from project specific settings

// settings_store.rs:L494:C031
// /// Override the global value for a setting.

// settings_store.rs:L495:C032
// ///

// settings_store.rs:L496:C033
// /// The given value will be overwritten if the user settings file changes.

// settings_store.rs:L504:C034
// /// Get the user's settings content.

// settings_store.rs:L505:C035
// ///

// settings_store.rs:L506:C036
// /// For user-facing functionality use the typed setting interface.

// settings_store.rs:L507:C037
// /// (e.g. ProjectSettings::get_global(cx))

// settings_store.rs:L512:C038
// /// Get the default settings content as a raw JSON value.

// settings_store.rs:L517:C039
// /// Get the configured settings profile names.

// settings_store.rs:L533:C040
// /// Updates the value of a setting in the user's global configuration.

// settings_store.rs:L534:C041
// ///

// settings_store.rs:L535:C042
// /// This is only for tests. Normally, settings are only loaded from

// settings_store.rs:L536:C043
// /// JSON files.

// settings_store.rs:L672:C044
// // rev because these are sorted by path, so highest precedence is last

// settings_store.rs:L681:C045
// // ignoring profiles

// settings_store.rs:L682:C046
// // ignoring os profiles

// settings_store.rs:L683:C047
// // ignoring release channel profiles

// settings_store.rs:L684:C048
// // ignoring global

// settings_store.rs:L685:C049
// // ignoring extension

// settings_store.rs:L726:C050
// // if requesting value from a local file, don't return values from local files in different worktrees

// settings_store.rs:L741:C051
// /// Checks the given file, and files that the passed file overrides for the given field.

// settings_store.rs:L742:C052
// /// Returns the first file found that contains the value.

// settings_store.rs:L743:C053
// /// The value will only be None if no file contains the value.

// settings_store.rs:L744:C054
// /// I.e. if no file contains the value, returns `(File::Default, None)`

// settings_store.rs:L753:C055
// /// Same as `Self::get_value_from_file` except that it does not include the current file.

// settings_store.rs:L754:C056
// /// Therefore it returns the value that was potentially overloaded by the target file.

// settings_store.rs:L769:C057
// // todo(settings_ui): Add a metadata field for overriding the "overrides" tag, for contextually different settings

// settings_store.rs:L770:C058
// //  e.g. disable AI isn't overridden, or a vec that gets extended instead or some such

// settings_store.rs:L772:C059
// // todo(settings_ui) cache all files

// settings_store.rs:L791:C060
// // if requesting value from a local file, don't return values from local files in different worktrees

// settings_store.rs:L849:C061
// /// Updates the value of a setting in a JSON file, returning the new text

// settings_store.rs:L850:C062
// /// for that JSON file.

// settings_store.rs:L881:C063
// /// Updates the value of a setting in a JSON file, returning a list

// settings_store.rs:L882:C064
// /// of edits to apply to the JSON file.

// settings_store.rs:L930:C065
// /// Mutates the default settings in place and recomputes all setting values.

// settings_store.rs:L941:C066
// /// Sets the default settings via a JSON string.

// settings_store.rs:L942:C067
// ///

// settings_store.rs:L943:C068
// /// The string should contain a JSON object with a default value for every setting.

// settings_store.rs:L954:C069
// /// Parses the default settings JSON and folds any `dev`/`nightly`/`preview`/`stable`

// settings_store.rs:L955:C070
// /// release-channel overrides and `macos`/`linux`/`windows` platform overrides into

// settings_store.rs:L956:C071
// /// the returned [`SettingsContent`].

// settings_store.rs:L957:C072
// ///

// settings_store.rs:L958:C073
// /// Unlike user settings, default settings are used directly as the base for all

// settings_store.rs:L959:C074
// /// merges, so overrides must be resolved up front.

// settings_store.rs:L968:C075
// /// Sets the user settings via a JSON string.

// settings_store.rs:L995:C076
// /// Sets the global settings via a JSON string.

// settings_store.rs:L1033:C077
// // Rewrite the server settings into a content type

// settings_store.rs:L1040:C078
// /// Sets language-specific semantic token rules.

// settings_store.rs:L1041:C079
// ///

// settings_store.rs:L1042:C080
// /// These rules are registered by language modules (e.g. the Rust language module)

// settings_store.rs:L1043:C081
// /// or by third-party extensions (via `semantic_token_rules.json` in their language

// settings_store.rs:L1044:C082
// /// directories). They are stored separately from the global rules and are only

// settings_store.rs:L1045:C083
// /// applied to buffers of the matching language by the `SemanticTokenStylizer`.

// settings_store.rs:L1054:C084
// /// Removes language-specific semantic token rules for the given language.

// settings_store.rs:L1059:C085
// /// Returns the language-specific semantic token rules for the given language,

// settings_store.rs:L1060:C086
// /// if any have been registered.

// settings_store.rs:L1065:C087
// /// Add or remove a set of local settings via a JSON string.

// settings_store.rs:L1185:C088
// /// Add or remove a set of local settings via a JSON string.

// settings_store.rs:L1224:C089
// /// Configures common schema replacements shared between user and project

// settings_store.rs:L1225:C090
// /// settings schemas.

// settings_store.rs:L1226:C091
// ///

// settings_store.rs:L1227:C092
// /// This sets up language-specific settings and LSP adapter settings that

// settings_store.rs:L1228:C093
// /// are valid in both user and project settings.

// settings_store.rs:L1364:C094
// /// Generate JSON schema for project settings, including only settings valid

// settings_store.rs:L1365:C095
// /// for project-level configurations.

// settings_store.rs:L1385:C096
// // Reload the global and local values for every setting.

// settings_store.rs:L1410:C097
// // Merge `disable_ai` from all project/local settings into the global value.

// settings_store.rs:L1411:C098
// // Since `SaturatingBool` uses OR logic, if any project has `disable_ai: true`,

// settings_store.rs:L1412:C099
// // the global value will be true. This allows project-level `disable_ai` to

// settings_store.rs:L1413:C100
// // affect the global setting used by UI elements without file context.

// settings_store.rs:L1428:C101
// // When only a local path changed, we still need to recompute the global

// settings_store.rs:L1429:C102
// // `disable_ai` value since it depends on all local settings.

// settings_store.rs:L1431:C103
// // Reset disable_ai to compute fresh from base settings

// settings_store.rs:L1466:C104
// // Build a stack of all of the local values for that setting.

// settings_store.rs:L1488:C105
// // If a local settings file changed, then avoid recomputing local

// settings_store.rs:L1489:C106
// // settings for any path outside of that directory.

// settings_store.rs:L1504:C107
// /// The result of parsing settings, including any migration attempts

// settings_store.rs:L1507:C108
// /// The result of parsing the settings file (possibly after migration)

// settings_store.rs:L1509:C109
// /// The result of attempting to migrate the settings file

// settings_store.rs:L1515:C110
// /// No migration was needed - settings are up to date

// settings_store.rs:L1517:C111
// /// Settings were automatically migrated in memory, but the file needs to be updated

// settings_store.rs:L1519:C112
// /// Migration was attempted but failed. Original settings were parsed instead.

// settings_store.rs:L1541:C113
// /// Formats the ParseResult as a Result type. This is a lossy conversion

// settings_store.rs:L1565:C114
// /// Returns true if there were any errors migrating and parsing the settings content or if migration was required but there were no errors
