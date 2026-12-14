module multibufferanchor

struct FakeNative {
    seek_index ?int = 0
    reject_seek bool
    unresolved u64 = 999
    invalid u64 = 5
}
fn (_ &FakeNative) path_cmp(a &PathKey,b &PathKey) Ordering { return compare_u64(a.token,b.token) }
fn (_ &FakeNative) path_equal(a &PathKey,b &PathKey) bool { return a.token == b.token }
fn (_ &FakeNative) path_debug(a &PathKey) string { return 'Key(${a.token})' }
fn (_ &FakeNative) text_debug(a TextAnchor) string { return 'Text(${a.buffer_id}, ${a.token}, ${a.bias})' }
fn (_ &FakeNative) text_cmp(a TextAnchor,b TextAnchor,s &BufferSnapshot) Ordering {
    assert a.token != 999 && b.token != 999
    assert a.buffer_id == s.remote_id && b.buffer_id == s.remote_id
    // Text comparison is deliberately independent from bias here: the source
    // delegates it to text and must preserve the sibling's equality result.
    return compare_u64(a.token,b.token)
}
fn (api &FakeNative) can_resolve(a TextAnchor,s &BufferSnapshot) bool { return a.token != api.unresolved && a.buffer_id == s.remote_id }
fn (api &FakeNative) text_is_valid(a TextAnchor,_ &BufferSnapshot) bool { return a.token != api.invalid }
fn (_ &FakeNative) text_bias(a TextAnchor,b Bias,_ &BufferSnapshot) TextAnchor { return TextAnchor{...a,bias:b} }
fn (api &FakeNative) seek_excerpt(_ &Snapshot,request SeekRequest,bias Bias) ?int {
    assert !api.reject_seek
    assert bias == .left && request.kind != .empty
    return api.seek_index
}
fn (_ &FakeNative) summary_for_anchor(_ &Snapshot,a Anchor) Summary {
    return Summary{offset:Offset{a.excerpt.text.token},utf16:OffsetUtf16{a.excerpt.text.token+1},point:Point{2,u32(a.excerpt.text.token)},point_utf16:PointUtf16{3,u32(a.excerpt.text.token)+1}}
}
fn (_ &FakeNative) anchor_before(_ &Snapshot,p Point) Anchor { assert p == Point{9,4}; return in_buffer(0,TextAnchor{1,100,.left}) }
fn (_ &FakeNative) anchor_after(_ &Snapshot,p Point) Anchor { assert p == Point{}; return in_buffer(0,TextAnchor{1,0,.right}) }
fn (_ &FakeNative) min_for_buffer(id u64) TextAnchor { return TextAnchor{id,0,.left} }
fn (_ &FakeNative) max_for_buffer(id u64) TextAnchor { return TextAnchor{id,18446744073709551615,.right} }
fn (_ &FakeNative) opaque_id(a TextAnchor) [20]u8 { mut id := [20]u8{}; id[0]=u8(a.buffer_id);id[19]=u8(a.token);return id }
struct CustomDimension {}
fn (_ &CustomDimension) summary(_ &Snapshot,_ &NativeApi,a Anchor) u64 { return a.excerpt.text.token*7 }
fn fixture_data(api FakeNative) Snapshot {
    return unsafe { snapshot([PathKey{10},PathKey{20},PathKey{30}],
        [BufferState{PathKey{10},BufferSnapshot{1,100}},BufferState{PathKey{20},BufferSnapshot{2,200}},BufferState{PathKey{20},BufferSnapshot{3,300}}],
        [DiffState{1,BufferSnapshot{11,1100}}],
        [Excerpt{1,0,TextRange{TextAnchor{1,5,.left},TextAnchor{1,20,.right}}},Excerpt{2,1,TextRange{TextAnchor{2,0,.left},TextAnchor{2,30,.right}}}],Point{9,4},api) }
}
fn at(offset u64,bias Bias) Anchor { return in_buffer(0,TextAnchor{1,offset,bias}) }
fn test_extremes_and_copy_accessors() {
    api:=FakeNative{}; snap:=fixture_data(api)
    lo:=min_anchor(); hi:=max_anchor(); mid:=at(10,.right)
    assert lo.is_min() && !lo.is_max() && hi.is_max() && !hi.is_min()
    assert lo.cmp(lo,&snap)==.equal && hi.cmp(hi,&snap)==.equal
    assert lo.cmp(mid,&snap)==.less && mid.cmp(hi,&snap)==.less
    assert hi.cmp(mid,&snap)==.greater && mid.cmp(lo,&snap)==.greater
    assert lo.bias()==.left && hi.bias()==.right && mid.bias()==.right
    assert lo.is_valid(&snap) && hi.is_valid(&snap)
    assert lo.buffer_id()==none && hi.text_anchor()==none && hi.raw_text_anchor()==none
    assert mid.buffer_id()? == 1 && mid.text_anchor()? == TextAnchor{1,10,.right}
    assert mid.raw_text_anchor()? == mid.expect_text_anchor()
    assert lo.with_diff_base_anchor(TextAnchor{}).is_min()
    assert mid.with_diff_base_anchor(TextAnchor{11,7,.left}).diff_base_anchor()? == TextAnchor{11,7,.left}
    assert lo.diff_base_anchor()==none && hi.excerpt_anchor()==none
    assert mid.excerpt_anchor()?.buffer_id()==1 && mid.excerpt_anchor()?.text_anchor()==TextAnchor{1,10,.right}
}
fn test_path_replacement_text_and_missing_ordering() {
    api:=FakeNative{}; snap:=fixture_data(api)
    assert at(100,.left).cmp(in_buffer(1,TextAnchor{2,0,.left}),&snap)==.less
    // Same path reused for another buffer: ID order precedes text comparison.
    assert at(100,.left).cmp(in_buffer(0,TextAnchor{9,0,.left}),&snap)==.less
    assert in_buffer(2,TextAnchor{3,3,.left}).cmp(in_buffer(2,TextAnchor{3,99,.left}),&snap)==.equal
    assert at(6,.left).cmp(at(8,.left),&snap)==.less
    assert at(8,.left).cmp(at(6,.left),&snap)==.greater
    assert at(8,.left).cmp(at(8,.left),&snap)==.equal
}
fn test_diff_anchor_comparisons() {
    api:=FakeNative{}; snap:=fixture_data(api)
    a:=at(10,.left).with_diff_base_anchor(TextAnchor{11,7,.left})
    b:=at(10,.right).with_diff_base_anchor(TextAnchor{11,8,.right})
    assert a.cmp(b,&snap)==.less
    assert a.cmp(at(10,.left),&snap)==.greater
    assert a.cmp(at(10,.right),&snap)==.less
    assert at(10,.left).cmp(b,&snap)==.less
    assert at(10,.right).cmp(b,&snap)==.greater
    bad:=at(10,.left).with_diff_base_anchor(TextAnchor{12,999,.left})
    assert bad.cmp(a,&snap)==.greater
    same_bad:=at(10,.left).with_diff_base_anchor(TextAnchor{12,4,.left})
    assert bad.cmp(same_bad,&snap)==.equal
    no_diff:=in_buffer(1,TextAnchor{2,10,.left})
    assert no_diff.with_diff_base_anchor(TextAnchor{5,1,.left}).cmp(no_diff,&snap)==.equal
}
fn test_bias_preserves_unresolved_diff_and_absent_buffer() {
    api:=FakeNative{}; snap:=fixture_data(api)
    assert min_anchor().bias_left(&snap).is_min() && max_anchor().bias_right(&snap).is_max()
    assert max_anchor().bias_left(&snap).text_anchor()? == TextAnchor{1,100,.left}
    assert min_anchor().bias_right(&snap).text_anchor()? == TextAnchor{1,0,.right}
    a:=at(10,.right).with_diff_base_anchor(TextAnchor{11,7,.right})
    left:=a.bias_left(&snap)
    assert left.bias()==.left && left.diff_base_anchor()?.bias==.left
    assert left.bias_right(&snap).bias()==.right && left.bias_right(&snap).diff_base_anchor()?.bias==.right
    assert a.bias_right(&snap)==a
    bad:=at(10,.right).with_diff_base_anchor(TextAnchor{11,999,.right})
    assert bad.bias_left(&snap).diff_base_anchor()? == TextAnchor{11,999,.right}
    absent:=in_buffer(0,TextAnchor{900,2,.right})
    assert absent.bias_left(&snap)==absent
    without_diff:=in_buffer(1,TextAnchor{2,2,.right}).with_diff_base_anchor(TextAnchor{11,4,.right})
    assert without_diff.bias_left(&snap).diff_base_anchor()?.bias==.right
}
fn test_seek_and_validity_order() {
    api:=FakeNative{}; snap:=fixture_data(api)
    target:=at(10,.left).seek_target(&snap)
    assert target.kind==.excerpt && target.path_key_index==0
    assert target.path_key().token==10
    assert target.buffer_snapshot().remote_id==1
    assert at(10,.left).is_valid(&snap)
    // The deleted boundary anchor still counts as valid.
    assert at(5,.left).is_valid(&snap)
    assert !at(4,.left).is_valid(&snap) && !at(21,.right).is_valid(&snap)
    invalid_api:=FakeNative{invalid:10}; invalid_snap:=fixture_data(invalid_api)
    assert !at(10,.left).is_valid(&invalid_snap)
    early_api:=FakeNative{reject_seek:true}; early_snap:=fixture_data(early_api)
    assert !at(999,.left).is_valid(&early_snap)
    absent:=in_buffer(2,TextAnchor{3,1,.left}).seek_target(&snap)
    assert absent.kind==.missing && absent.buffer_id==3
    assert in_buffer(100,TextAnchor{1,1,.left}).try_seek_target(&snap)==none
    no_item_api:=FakeNative{seek_index:none}; no_item_snap:=fixture_data(no_item_api)
    assert !at(10,.left).is_valid(&no_item_snap)
    wrong_api:=FakeNative{seek_index:1}; wrong_snap:=fixture_data(wrong_api)
    assert !at(10,.left).is_valid(&wrong_snap)
    assert min_anchor().to_excerpt_anchor(&snap)?.text==TextAnchor{1,5,.left}
    assert max_anchor().to_excerpt_anchor(&snap)?.text==TextAnchor{2,30,.right}
    empty_snap:=snapshot_without_native([]PathKey{},[]BufferState{},[]DiffState{},[]Excerpt{},Point{})
    assert min_anchor().seek_target(&empty_snap).kind==.empty
    assert max_anchor().try_seek_target(&empty_snap)?.kind==.empty
}
fn test_dimensions_native_identity_and_formatters() {
    api:=FakeNative{}; snap:=fixture_data(api); a:=at(12,.left)
    assert a.to_offset(&snap)==Offset{12} && a.to_offset_utf16(&snap)==OffsetUtf16{13}
    assert a.to_point(&snap)==Point{2,12} && a.to_point_utf16(&snap)==PointUtf16{3,13}
    e:=a.excerpt_anchor()?
    assert e.to_offset(&snap)==Offset{12} && e.to_offset_utf16(&snap)==OffsetUtf16{13}
    assert e.to_point(&snap)==Point{2,12} && e.to_point_utf16(&snap)==PointUtf16{3,13}
    dimension:=CustomDimension{}
    assert a.summary[u64](&snap,&dimension)==84
    id:=a.opaque_id(&api)?;assert id.len==20 && id[0]==1 && id[19]==12
    assert min_anchor().opaque_id(&api)==none
    buffer:=BufferSnapshot{1,100}
    assert a.text_anchor_in(&buffer,&api)==a.text_anchor()?
    assert min_anchor().text_anchor_in(&buffer,&api)==TextAnchor{1,0,.left}
    assert max_anchor().text_anchor_in(&buffer,&api).bias==.right
    assert min_anchor().debug(&api)=='Anchor::Min' && max_anchor().debug(&api)=='Anchor::Max'
    assert a.debug(&api)=='ExcerptAnchor { text_anchor: Text(1, 12, left), path: PathKeyIndex(0), diff_base_anchor: None }'
    assert a.seek_target(&snap).debug()=='Excerpt { path_key: Key(10), anchor: Text(1, 12, left) }'
    assert in_buffer(2,TextAnchor{3,1,.left}).seek_target(&snap).debug()=='Missing { path_key: Key(30), buffer_id: 3 }'
}
fn test_range_order_contains_and_inclusive_overlap() {
    api:=FakeNative{}; snap:=fixture_data(api)
    outer:=range_in_buffer(0,TextRange{TextAnchor{1,5,.left},TextAnchor{1,20,.right}})
    inner:=AnchorRange{at(5,.left),at(10,.right)}
    touching:=AnchorRange{at(20,.left),at(30,.right)}
    assert outer.cmp(inner,&snap)==.less && inner.cmp(outer,&snap)==.greater
    assert outer.includes(inner,&snap) && !inner.includes(outer,&snap)
    assert outer.overlaps(touching,&snap) && touching.overlaps(outer,&snap)
    assert !inner.overlaps(touching,&snap)
    assert outer.to_offset(&snap)==OffsetRange{Offset{5},Offset{20}}
    assert inner.to_point(&snap)==PointRange{Point{2,5},Point{2,10}}
}
