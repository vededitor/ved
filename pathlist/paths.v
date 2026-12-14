// Zed crates/util/src/path_list.rs.
module pathlist
import sync.arc
// A list of absolute paths, with an associated display order.
//
// Two PathList values are considered equal if they contain the same paths,
// regardless of the order in which those paths were originally provided.
// The paths can be retrieved in the original order using ordered_paths().
pub struct PathList {
	// The paths, in lexicographic order.
	paths arc.Arc[[]string]
	// The order in which the paths were provided.
	//
	// See ordered_paths() for a way to get the paths in the original order.
	order arc.Arc[[]int]
}
pub struct SerializedPathList {pub: paths string order string}
struct IndexedPath {path string index int}
fn compare(a &IndexedPath,b &IndexedPath) int {
	if a.path<b.path {return -1}
	if a.path>b.path {return 1}
	return a.index-b.index
}
pub fn new(paths &[]string,sanitize fn (&string) string) PathList {
	mut indexed:=[]IndexedPath{}
	for i in 0 .. paths.len {indexed << IndexedPath{path:sanitize(&(*paths)[i]),index:i}}
	indexed.sort_with_compare(compare)
	mut sorted:=[]string{}
	mut order:=[]int{}
	for i in 0 .. indexed.len {sorted << indexed[i].path.clone();order << indexed[i].index}
	return PathList{paths:arc.new(sorted),order:arc.new(order)}
}
pub fn (p &PathList) clone() PathList {return PathList{paths:p.paths.clone(),order:p.order.clone()}}
pub fn (p &PathList) equals(other &PathList) bool {return *p.paths.get()==*other.paths.get()}
pub fn (p &PathList) is_empty() bool {return p.paths.get().len==0}
// Get the paths in lexicographic order.
pub fn (p &'a PathList) paths['a]() &'a []string {return p.paths.get()}
// Get the paths in the lexicographic order.
pub fn (p &PathList) paths_owned() arc.Arc[[]string] {return p.paths.clone()}
// Get the order in which the paths were provided.
pub fn (p &'a PathList) order['a]() &'a []int {return p.order.get()}
// Get the paths in the original order.
pub fn (p &PathList) ordered_paths() []string {
	paths:=p.paths.get()
	order:=p.order.get()
	mut indices:=[]int{len:order.len,init:index}
	// Stable insertion sort by original index, including malformed duplicate indices.
	for i in 1 .. indices.len {
		mut j:=i
		for j>0 && (*order)[indices[j-1]]>(*order)[indices[j]] {tmp:=indices[j];indices[j]=indices[j-1];indices[j-1]=tmp;j--}
	}
	mut out:=[]string{}
	for i in indices {out << (*paths)[i].clone()}
	return out
}
pub fn (p &PathList) is_lexicographically_ordered() bool {
	order:=p.order.get()
	for i in 0 .. order.len {if (*order)[i]!=i {return false}}
	return true
}
pub fn deserialize(s &SerializedPathList) PathList {
	mut paths:=if s.paths=='' {[]string{}} else {s.paths.split('\n')}
	mut order:=[]int{}
	for token in s.order.split(',') {
		if token=='' {continue}
		mut valid:=true
		for b in token.bytes() {if b<48 || b>57 {valid=false;break}}
		if valid {order << token.int()}
	}
	mut sorted:=true
	for i in 1 .. paths.len {if paths[i-1]>paths[i] {sorted=false;break}}
	if !sorted || order.len!=paths.len {paths.sort();order=[]int{len:paths.len,init:index}}
	return PathList{paths:arc.new(paths),order:arc.new(order)}
}
pub fn (p &PathList) serialize() SerializedPathList {
	paths:=p.paths.get()
	order:=p.order.get()
	mut ids:=[]string{}
	for i in 0 .. order.len {ids << (*order)[i].str()}
	return SerializedPathList{paths:paths.join('\n'),order:ids.join(',')}
}
pub fn (p &PathList) hash() u64 {
	mut hash:=u64(14695981039346656037)
	paths:=p.paths.get()
	for i in 0 .. paths.len {
		for b in (*paths)[i].bytes() {hash=(hash^u64(b))*u64(1099511628211)}
		hash=(hash^255)*u64(1099511628211)
	}
	return hash
}
