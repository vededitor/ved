module codestralclient

// Original API documentation.
/// Represents a completion that has been received and processed from Codestral.
/// This struct maintains the state needed to interpolate the completion as the user types.
/// The buffer snapshot at the time the completion was generated.
/// Used to detect changes and interpolate edits.
/// The edits that should be applied to transform the original text into the predicted text.
/// Each edit is a range in the buffer and the text to replace it with.
/// Preview of how the buffer will look after applying the edits.
/// Attempts to adjust the edits based on changes made to the buffer since the completion was generated.
/// Returns None if no predicted edits remain or the user's edits conflict with the predicted edits.
/// Uses Codestral's Fill-in-the-Middle API for code completion.
// Return just the completion text for insertion at cursor
// Check if current completion is still valid
// Get settings
/// Returns the completion suggestion, adjusted or invalidated based on user edits
