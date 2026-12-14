module tabledataengine

// Source-comment reference for rank 1241.
// Upstream: crates/tabular_data_preview/src/table_data_engine.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L1: This module defines core operations and config of the tabular data view
// L2: It operates in 2 coordinate systems:
// L3: - `DataCellId` - indices of src data cells
// L4: - `DisplayCellId` - indices of data after applied transformations like sorting/filtering, which is used to render cell on the screen
// L5:
// L6: It's designed to contain core logic of operations without relying on `TabularDataPreviewPane`, context or window handles.
// L29: Pre-computed unique values per column, used to populate filter menus
// L50: Filters and sorting use column indexes, which may now name different fields.
// L55: The previous mapping can reference rows removed by an edit. Keep it empty
// L56: until the background filter/sort task builds a mapping for the new contents.
// L69: Recomputes the unique filter entries for every column from the current table data.
// L70: Must be called after content changes (e.g. after parsing).
// L77: Relation of Display (rendered) rows to Data (src) rows with applied transformations
// L78: Transformations applied:
// L79: - sorting by column
// L80: - filtering by column values
// L83: All rows sorted, regardless of applied filtering. Recomputed every time sorting changes
// L85: Rows that survive the active filters. Recomputed every time filters change
// L87: Merged result: sorted rows intersected with retained rows
// L92: Computes the full display-to-data mapping from owned inputs.
// L93: Intended to be called from a background thread.
// L106: Get the data row for a given display row
// L111: Get the display row for a given data row
// L124: Get the number of filtered rows
// L129: Computes sorting
// L146: Merges pre-computed sorting and filtering into the final display mapping
