# Table column filtering — rank 831

All nine production functions and all 23 comment tokens are translated. The source's table/cell/index siblings are represented by `TableRow`, `CellValue`, and integer row/column indices. `CellValue.virtual` distinguishes absent cells from present empty strings. These are typed data boundaries, with no native renderer or hidden I/O placeholder.

The implementation calculates value-to-row groups, applies/toggles/removes filters, retains rows across all active columns, excludes the queried column's own filter, and preserves a blocked entry's checked state. Any other active column may identify a blocker, as in Rust. A sorted unique row-index array represents the source's row set; membership and iteration semantics are equivalent. Output entry order remains unspecified by the original HashMap API.

Table contents and returned filter snapshots use `sync.arc.Arc`. Source slices, filter stacks and lookup values are borrowed. New tables, filter values, grouped entries and arrays transfer ownership by value; retained independent cell strings clone their storage. Only the test fixture constructs fake table data. There is no Rust UI import.
