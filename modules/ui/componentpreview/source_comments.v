// Original logic/documentation comments, preserved with Rust source line numbers.
module componentpreview

// Rust source line 183
// Force the current preview page to render again
// Rust source line 231
// let full_component_name = component.name();
// Rust source line 274
// Sort the components in each group
// Rust source line 281
// Always show all components first
// Rust source line 308
// Add uncategorized components last
// Rust source line 447
// Build the content container
// Rust source line 576
// TODO: move this into the struct
// Rust source line 628
// Matches perfectly with the size of the "Component Preview" tab, if that's the first one in the pane
// Rust source line 882
// TODO: use language registry to allow rendering markdown
// Rust source line 885
// languages: Arc<LanguageRegistry>,
// Rust source line 894
// languages: Arc<LanguageRegistry>
// Rust source line 897
// languages,
// Rust source line 903
/// Renders the component status when it would be useful
// Rust source line 904
///
// Rust source line 905
/// Doesn't render if the component is `ComponentStatus::Live`
// Rust source line 906
/// as that is the default state
