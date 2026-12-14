module canvastext

fn test_valid_raster_sizes() ! {
 assert raster_pixel_count(Bounds{width:0,height:4096})! == 0
 assert raster_pixel_count(Bounds{width:2048,height:2048})! == max_raster_pixels
}

fn test_raster_rejects_negative_size() {
 _ := raster_pixel_count(Bounds{width:-1,height:10}) or {
  assert err.msg().contains('nonnegative')
  return
 }
 assert false
}

fn test_raster_rejects_excessive_dimension() {
 _ := raster_pixel_count(Bounds{width:4097,height:1}) or {
  assert err.msg().contains('dimension')
  return
 }
 assert false
}

fn test_raster_rejects_excessive_area() {
 _ := raster_pixel_count(Bounds{width:4096,height:4096}) or {
  assert err.msg().contains('pixel count')
  return
 }
 assert false
}
