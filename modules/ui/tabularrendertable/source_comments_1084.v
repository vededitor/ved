module tabularrendertable

// Source comments: crates/tabular_data_preview/src/renderer/render_table.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L53: The mapping may be transiently stale while a filter/sort task is in-flight. Return an empty row rather than panicking
// L94: Render a single table row
// L95:
// L96: Used both by UniformList and VariableRowHeightList
// L105: Get the actual row index from our sorted indices
// L117: Remaining columns: actual table data
// L121: TODO: Introduce `<null>` cell type
