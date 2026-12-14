// SPDX-License-Identifier: GPL-3.0-or-later
// Exact source header byte sequences, in the original sorted order.
module filecontent

const known_binary_headers = [
	[u8(37), 80, 68, 70, 45], // PDF
	[u8(71), 73, 70, 56, 55, 97], // GIF87a
	[u8(71), 73, 70, 56, 57, 97], // GIF89a
	[u8(73), 68, 51], // MP3 with ID3v2 tag
	[u8(73), 87, 65, 68], // Doom IWAD archive
	[u8(79), 103, 103, 83], // OGG (Vorbis, Opus, FLAC)
	[u8(80), 75, 3, 4], // ZIP local header
	[u8(80), 75, 5, 6], // ZIP end of central directory
	[u8(80), 75, 7, 8], // ZIP spanning/splitting
	[u8(80), 87, 65, 68], // Doom PWAD archive
	[u8(82), 73, 70, 70], // WAV, AVI, WebP
	[u8(102), 76, 97, 67], // FLAC
	[u8(137), 80, 78, 71, 13, 10, 26, 10], // PNG
	[u8(255), 216, 255], // JPEG
	[u8(255), 242], // MP3 frame sync (MPEG2 Layer3)
	[u8(255), 243], // MP3 frame sync (MPEG2 Layer3)
	[u8(255), 250], // MP3 frame sync (MPEG1 Layer3)
	[u8(255), 251], // MP3 frame sync (MPEG1 Layer3)
]

const additional_binary_headers = [
	[u8(0), 0, 0, 12, 74, 88, 76, 32, 13, 10, 135, 10], // JPEG XL container
	[u8(0), 0, 0, 12, 106, 80, 32, 32], // JPEG 2000
	[u8(0), 0, 1, 0], // Windows ICO
	[u8(0), 0, 2, 0], // Windows CUR
	[u8(0), 1, 0, 0, 0], // TrueType font
	[u8(0), 97, 115, 109], // WebAssembly
	[u8(4), 34, 77, 24], // LZ4 frame
	[u8(26), 69, 223, 163], // Matroska, WebM
	[u8(31), 139, 8], // gzip
	[u8(55), 122, 188, 175, 39, 28], // 7-Zip
	[u8(56), 66, 80, 83, 0], // Photoshop PSD
	[u8(68), 68, 83, 32, 124, 0, 0, 0], // DirectDraw Surface
	[u8(73), 73, 42, 0], // TIFF little-endian
	[u8(75), 97, 121, 100, 97, 114, 97, 32, 70, 66, 88, 32, 66, 105, 110, 97, 114, 121, 32, 32,
		0], // FBX binary
	[u8(77), 77, 0, 42], // TIFF big-endian
	[u8(77), 83, 67, 70, 0, 0, 0, 0], // Microsoft Cabinet
	[u8(79), 84, 84, 79, 0], // OpenType font with CFF outlines
	[u8(82), 97, 114, 33, 26, 7], // RAR
	[u8(83), 81, 76, 105, 116, 101, 32, 102, 111, 114, 109, 97, 116, 32, 51, 0], // SQLite database
	[u8(103), 108, 84, 70, 1, 0, 0, 0], // Binary glTF 1
	[u8(103), 108, 84, 70, 2, 0, 0, 0], // Binary glTF 2
	[u8(127), 69, 76, 70], // ELF
	[u8(137), 72, 68, 70, 13, 10, 26, 10], // HDF5
	[u8(147), 78, 85, 77, 80, 89, 1, 0], // NumPy array
	[u8(147), 78, 85, 77, 80, 89, 2, 0],
	[u8(147), 78, 85, 77, 80, 89, 3, 0],
	[u8(149), 4, 18, 222], // gettext MO big-endian
	[u8(161), 178, 195, 212, 0, 2, 0, 4], // pcap big-endian
	[u8(171), 75, 84, 88, 32, 49, 49, 187, 13, 10, 26, 10], // KTX texture
	[u8(171), 75, 84, 88, 32, 50, 48, 187, 13, 10, 26, 10],
	[u8(208), 207, 17, 224, 161, 177, 26, 225], // OLE2 compound file (legacy MS Office)
	[u8(212), 195, 178, 161, 2, 0, 4, 0], // pcap little-endian
	[u8(222), 18, 4, 149], // gettext MO little-endian
	[u8(253), 55, 122, 88, 90, 0], // xz
]
