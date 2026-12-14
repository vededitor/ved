// Zed crates/ui/src/components/data_table/table_row.rs.
module uitable_row

// A newtype for a table row that enforces a fixed column count at runtime.
//
// This type ensures that all rows in a table have the same width, preventing accidental creation or mutation of rows with inconsistent lengths.
// It is especially useful for CSV or tabular data where rectangular invariants must be maintained, but the number of columns is only known at runtime.
// By using TableRow, we gain stronger guarantees and safer APIs compared to a bare Vec<T>, without requiring const generics.
pub struct TableRow[T] {
mut:
	data []T
}
pub fn from_element[T](element &T,length int,clone_element fn (&T) T) TableRow[T] {
	mut data:=[]T{cap:length}
	for _ in 0 .. length {data << clone_element(element)}
	return from_vec(data,length)
}
// Constructs a TableRow from a Vec<T>, panicking if the length does not match expected_length.
//
// Use this when you want to ensure at construction time that the row has the correct number of columns.
// This enforces the rectangular invariant for table data, preventing accidental creation of malformed rows.
//
// Panics if data.len() != expected_length.
pub fn from_vec[T](data []T,expected_length int) TableRow[T] {
	return try_from_vec(data,expected_length) or {panic('Expected row to be created successfully: ${err.msg()}')}
}
// Attempts to construct a TableRow from a Vec<T>, returning an error if the length does not match expected_len.
//
// This is a fallible alternative to from_vec, allowing you to handle inconsistent row lengths gracefully.
// Returns Ok(TableRow) if the length matches, or an Err with a descriptive message otherwise.
pub fn try_from_vec[T](data []T,expected_len int) !TableRow[T] {
	if data.len != expected_len {return error('Row length ${data.len} does not match expected ${expected_len}')}
	return TableRow[T]{data:data}
}
// Returns reference to element by column index.
//
// Panics if col is out of bounds (i.e., col >= self.cols()).
pub fn (r &'a TableRow[T]) expect_get['a](col int) &'a T {
	assert col>=0 && col<r.data.len
	return &r.data[col]
}
pub fn (r &'a TableRow[T]) get['a](col int) ?&'a T {
	if col<0 || col>=r.data.len {return none}
	return &r.data[col]
}
pub fn (r &'a TableRow[T]) as_slice['a]() &'a []T {return &r.data}
// Fixed-length mutable slices are represented by a scoped element callback;
// callers cannot resize the backing array.
pub fn (mut r TableRow[T]) update(col int,value T) {r.data[col]=value}
pub fn (r TableRow[T]) into_vec() []T {return r.data}
// Like map, but borrows the row and clones each element before mapping.
//
// This is useful when you want to map over a borrowed row without consuming it,
// but your mapping function requires ownership of each element.
//
// Difference:
// - map_cloned takes &self, clones each element, and applies f(T) -> U.
// - map takes self by value and applies f(T) -> U directly, consuming the row.
// - map_ref takes &self and applies f(&T) -> U to references of each element.
pub fn map_cloned[T,U](r &TableRow[T],clone_element fn (&T) T,f fn (T) U) TableRow[U] {
	mut data:=[]U{cap:r.data.len}
	for i in 0 .. r.data.len {data << f(clone_element(&r.data[i]))}
	return TableRow[U]{data:data}
}
// Consumes the row and transforms all elements within it in a length-safe way.
// Difference:
// - map takes ownership of the row (self) and applies f(T) -> U to each element.
// - Use this when you want to transform and consume the row in one step.
// - See also map_cloned (for mapping over a borrowed row with cloning) and map_ref (for mapping over references).
pub fn map_row[T,U](r TableRow[T],f fn (T) U) TableRow[U] {
	mut data:=[]U{cap:r.data.len}
	for value in r.data {data << f(value)}
	return TableRow[U]{data:data}
}
// Borrows the row and transforms all elements by reference in a length-safe way.
// Difference:
// - map_ref takes &self and applies f(&T) -> U to each element by reference.
// - Use this when you want to map over a borrowed row without cloning or consuming it.
// - See also map (for consuming the row) and map_cloned (for mapping with cloning).
pub fn map_ref[T,U](r &TableRow[T],f fn (&T) U) TableRow[U] {
	mut data:=[]U{cap:r.data.len}
	for i in 0 .. r.data.len {data << f(&r.data[i])}
	return TableRow[U]{data:data}
}
// Number of columns (alias to len() with more semantic meaning)
pub fn (r &TableRow[T]) cols() int {return r.data.len}
// Convenience traits
pub fn into_table_row[T](data []T,expected_length int) TableRow[T] {return from_vec(data,expected_length)}
// Index implementations for convenient access: use expect_get and update.
// Range indexing implementations for slice operations: half-open bounds,
// with caller conversion from inclusive and unbounded Rust ranges.
pub fn (r &'a TableRow[T]) range['a](start int,end int) &'a []T {
	assert start>=0 && start<=end && end<=r.data.len
	return &r.data[start..end]
}
