module watcherdiagnostics

// Original production commentary, retained with the corresponding source map.
/// An opt-in recording. Watchers hold only weak references to its buffer, so
/// dropping this value stops collection without changing any watches.
/// Zero when the backend watch is retained only for covered descendants.
/// Paths are displayed lossily so a non-UTF-8 filename cannot prevent export.
// Formatting raw events and allocating paths must not happen when
// there is no debug window recording them.
// Capture before inserting the rescan so the report includes all ten
// preceding paths, even when this is the start of an overflow burst.
