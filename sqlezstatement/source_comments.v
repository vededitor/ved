module sqlezstatement

/// vector of pointers to the raw SQLite statement objects.
/// it holds the actual prepared statements that will be executed.
/// Index of the current statement being executed from the `raw_statements` vector.
/// A reference to the database connection.
/// This is used to execute the statements and check for errors.
///Indicates that the `Statement` struct is tied to the lifetime of the SQLite statement
