// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncontextcore
import unicode

/// Gets all of the identifiers that are present in the given line, and its containing
/// outline items.
pub fn identifiers_for_position(buffer &Snapshot,position Anchor,line_count int) []Identifier {
 offset:=buffer.offset(position);point:=buffer.point(offset)
 // Search for identifiers on lines adjacent to the cursor.
 start:=buffer.offset_point(Point{row:if point.row>line_count{point.row-line_count}else{0}})
 end:=buffer.offset_point(Point{row:point.row+line_count+1})
 mut ranges:=[OffsetRange{start:start,end:end}]
 // Search for identifiers mentioned in headers/signatures of containing outline items.
 for item in buffer.outlines{if item.range.start<=offset && offset<=item.range.end{ranges<<OffsetRange{start:item.range.start,end:if body:=item.body{body.start}else{item.range.end}}}}
 ranges.sort_with_compare(fn(a &OffsetRange,b &OffsetRange) int{if a.start!=b.start{return a.start-b.start};return b.end-a.end})
 mut merged:=[]OffsetRange{}
 for range in ranges{if merged.len>0 && range.start<=merged[merged.len-1].end{last:=merged.pop();merged<<OffsetRange{start:last.start,end:if last.end>range.end{last.end}else{range.end}}}else{merged<<range}}
 mut result:=[]Identifier{}
 for range in merged{
  mut last_start:=-1;mut last_end:=-1
  for capture in buffer.captures{
   if capture.range.start>range.end{break}
   if capture.is_identifier && capture.range.start>=range.start && capture.range.end<=range.end && !is_tsx_tag(buffer,&capture) && (last_start!=capture.range.start || last_end!=capture.range.end){
    if capture.range.start<0 || capture.range.end>buffer.text.len{continue}
    result<<Identifier{name:buffer.text[capture.range.start..capture.range.end],range:AnchorRange{start:buffer.anchor_fn(capture.range.start,.right),end:buffer.anchor_fn(capture.range.end,.left)}}
    last_start=capture.range.start;last_end=capture.range.end
   }
  }
 }
 return result
}
pub fn is_tsx_tag(buffer &Snapshot,node &Capture) bool {
 config:=buffer.jsx or{return false};parent:=node.parent_kind or{return false}
 if parent!=config.open_tag && parent!=config.close_tag && parent!=config.tag_name && (if name:=config.erroneous_close_tag_name{parent!=name}else{false}) && (if name:=config.erroneous_close_tag{parent==name}else{false}) && parent!=config.jsx_element{return false}
 // do fetch `<Component />`, model probably understands `<div>`, but needs info for user defined components
 for r in buffer.text[node.range.start..node.range.end].runes(){if !unicode.is_lower(r){return false}}
 return true
}
pub fn is_tombi_lsp_in_toml(snapshot &Snapshot,lsp_names &[]string) bool {if snapshot.language!='TOML'{return false};for name in *lsp_names{if name.to_lower()=='tombi'{return true}};return false}
