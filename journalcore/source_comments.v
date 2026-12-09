module journalcore

// Original source comments preserved for audit; inline implementation comments
// explain the equivalent ownership and UI2 contracts.
/// Creates a new journal entry for today.
/// Settings specific to journaling
/// The path of the directory where journal entries are stored.
///
/// Default: `~`
/// What format to display the hours in.
///
/// Default: hour12
