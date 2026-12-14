module askusertool

// Original API documentation retained beside the translated implementation.
/// The single-select field key used when presenting a fixed list of options.
/// The free-text field key used when the user may type their own answer.
/// Ask the user a question, presenting selectable options and/or a free-text
/// field.
///
/// Use this when you need a decision or a piece of information from the user
/// mid-task — for example choosing between implementation approaches, confirming
/// an assumption, or supplying a value you can't infer. The question is rendered
/// as a small form in the conversation, and the user's answer is returned to you
/// verbatim.
///
/// You control the shape of the answer:
/// - Provide `options` (two or more) to present clickable choices.
/// - Set `allow_free_text` to `true` to let the user type their own answer. Do
///   this when the listed options might not be exhaustive, or when you want a
///   free-form reply with no preset options at all.
///
/// You must provide either at least two `options`, or set `allow_free_text` to
/// `true` (or both). If both are supplied, the user may pick an option or type
/// their own answer, and a typed answer takes precedence.
/// The question to ask the user. Keep it short and specific.
/// The answer choices to present as selectable options. Each entry is the
/// exact label shown, and is returned verbatim when chosen. Provide at
/// least two options, or leave empty and set `allow_free_text` to `true`.
/// Whether the user may type their own free-form answer instead of (or in
/// addition to) picking an option. Set to `true` when the options may not
/// be exhaustive, or when you want a free-form reply.
// A typed answer takes precedence over a picked option.
/// Builds the elicitation form schema for a question.
///
/// - Presenting a fixed list of options adds a required single-select field,
///   unless free text is also allowed (in which case picking is optional).
/// - Allowing free text adds a text field, required only when there are no
///   options to choose from.
/// Extracts a non-empty string value for `key` from an elicitation response.
