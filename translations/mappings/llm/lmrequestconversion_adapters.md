# Language-model image conversion

Rank 949 translates the image extension trait, dimension conversion, PNG/base64
encoding orchestration, and all production comments. An owned `ImageTask` retains
an `arc.Arc[EncodedImage]` until decoding completes. Callers clone the Arc explicitly
to keep another owner. Image processing consumes its dynamic image; codec methods
borrow images and return new owned buffers. Result images share owned base64 text.

`ImageCodec` is the missing image-library/UI2 codec interface: decode the selected
format (including the image library’s MIME resolution), resize with aspect-ratio-preserving Triangle filtering, and encode PNG.
`MissingImageCodec` reports errors. No fake PNG implementation is substituted.
`ImageTask.run` is scheduled by UI2's background executor and maps failures to
`none`, matching the source's logged-error conversion. Tests exercise codec
contracts, the 1568-pixel limit, byte-cap rejection, ownership retention, SVG
rejection, strict base64, and propagation of unsupported MIME types.
