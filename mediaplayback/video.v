// SPDX-License-Identifier: GPL-3.0-or-later
module mediaplayback

import sync.arc

pub struct PixelSize {
pub:
	width  u32
	height u32
}

pub struct PoolAttributes {
pub:
	width                               u32
	height                              u32
	iosurface_core_animation_compatible bool = true
	full_range_nv12                     bool = true
}

pub struct I420Buffer implements IClone {
pub:
	width    u32
	height   u32
	stride_y u32
	stride_u u32
	stride_v u32
	y        []u8
	u        []u8
	v        []u8
}

pub struct Nv12Buffer implements IClone {
pub:
	width     u32
	height    u32
	stride_y  u32
	stride_uv u32
pub mut:
	y  []u8
	uv []u8
}

pub struct VideoBuffer implements IClone {
pub:
	width       u32
	height      u32
	native      []NativeHandle
	i420        ?I420Buffer
	nv12        ?Nv12Buffer
	packed_argb []u8
}

pub struct RenderImage {
pub:
	width  u32
	height u32
	pixels []u8
}

pub struct ImageVideoFrame {
pub:
	image arc.Arc[RenderImage] @[required]
}

pub struct PixelVideoFrame {
pub:
	pixel_buffer NativeHandle @[required]
}

pub type RemoteVideoFrame = ImageVideoFrame | PixelVideoFrame

pub enum CaptureFormat {
	native
	bgrx
	rgbx
	yuv
	other
}

pub struct ScreenCaptureFrame {
pub:
	format             CaptureFormat
	width              u32
	height             u32
	native             []NativeHandle
	data               []u8
	luminance_stride   u32
	chrominance_stride u32
	luminance_bytes    []u8
	chrominance_bytes  []u8
}

pub struct VideoFrame {
pub:
	buffer       VideoBuffer
	rotation     int
	timestamp_us i64
}

pub struct VideoPoll {
pub:
	state PollState
	frame ?VideoFrame
}

pub struct RemoteVideoPoll {
pub:
	state PollState
	frame ?RemoteVideoFrame
}

// The request owns an executor future. A ready result transfers a retained
// native owner; releasing an unfinished request cancels and drops that future.
pub struct NativeVideoRequestPoll {
pub:
	state PollState
	value []NativeHandle
}

// Typed placeholders for CoreVideo, libyuv, LiveKit, screen capture and executor.
// Native leases retain/release pixel buffers and pools. lock_pixel copies planes
// to owned staging storage; unlock_pixel commits it while its native owner lives.
pub struct VideoBackend {
pub:
	platform              NativePlatform                                         = native_platform()
	create_pool           fn (PoolAttributes) !NativeHandle                      = missing_create_pool
	create_pixel          fn (&NativeHandle) !NativeHandle                       = missing_create_pixel
	lock_pixel            fn (&NativeHandle) !Nv12Buffer                         = missing_lock_pixel
	unlock_pixel          fn (&NativeHandle, Nv12Buffer) !                       = missing_unlock_pixel
	i420_to_nv12          fn (&I420Buffer, mut Nv12Buffer) !                     = missing_i420_convert
	argb_to_nv12          fn (&[]u8, u32, mut Nv12Buffer) !                      = missing_packed_convert
	abgr_to_nv12          fn (&[]u8, u32, mut Nv12Buffer) !                      = missing_packed_convert
	to_argb               fn (&VideoBuffer, mut []u8, u32) !                     = missing_to_argb
	new_video_stream      fn (&NativeHandle) !NativeHandle                       = missing_video_stream
	next_video_frame      fn (&NativeHandle) !VideoPoll                          = missing_video_poll
	spawn_conversion      fn (VideoConversionJob) !NativeHandle                  = missing_spawn_conversion
	poll_conversion       fn (&NativeHandle) !RemoteVideoPoll                    = missing_poll_conversion
	capture_metadata      fn (&NativeHandle) !PixelSize                          = missing_capture_metadata
	new_video_source      fn (PixelSize, bool) !NativeHandle                     = missing_video_source
	poll_video_source     fn (&NativeHandle) !NativeVideoRequestPoll             = missing_native_video_poll
	start_capture         fn (NativeHandle, ScreenCaptureCallback) !NativeHandle = missing_start_capture
	poll_capture          fn (&NativeHandle) !NativeVideoRequestPoll             = missing_native_video_poll
	capture_frame         fn (&NativeHandle, &VideoFrame) !                      = missing_video_capture
	new_local_video_track fn (&string, &NativeHandle) !NativeHandle              = missing_video_track
	log_error             fn (string) = default_log_error
}

fn missing_create_pool(_ PoolAttributes) !NativeHandle {
	return error('CoreVideo pixel buffer pool adapter is not installed')
}

fn missing_create_pixel(_ &NativeHandle) !NativeHandle {
	return error('CoreVideo create pixel buffer adapter is not installed')
}

fn missing_lock_pixel(_ &NativeHandle) !Nv12Buffer {
	return error('CoreVideo lock/base address adapter is not installed')
}

fn missing_unlock_pixel(_ &NativeHandle, _ Nv12Buffer) ! {
	return error('CoreVideo unlock adapter is not installed')
}

fn missing_i420_convert(_ &I420Buffer, mut output Nv12Buffer) ! {
	_ = output.width
	return error('libyuv i420_to_nv12 adapter is not installed')
}

fn missing_packed_convert(_ &[]u8, _ u32, mut output Nv12Buffer) ! {
	_ = output.width
	return error('libyuv packed_to_nv12 adapter is not installed')
}

fn missing_to_argb(_ &VideoBuffer, mut output []u8, _ u32) ! {
	_ = output.len
	return error('WebRTC VideoBuffer.to_argb adapter is not installed')
}

fn missing_video_stream(_ &NativeHandle) !NativeHandle {
	return error('WebRTC native video stream adapter is not installed')
}

fn missing_video_poll(_ &NativeHandle) !VideoPoll {
	return error('WebRTC video stream poll adapter is not installed')
}

fn missing_spawn_conversion(_ VideoConversionJob) !NativeHandle {
	return error('BackgroundExecutor video conversion adapter is not installed')
}

fn missing_poll_conversion(_ &NativeHandle) !RemoteVideoPoll {
	return error('BackgroundExecutor video result adapter is not installed')
}

fn missing_capture_metadata(_ &NativeHandle) !PixelSize {
	return error('ScreenCaptureSource metadata adapter is not installed')
}

fn missing_video_source(_ PixelSize, _ bool) !NativeHandle {
	return error('Tokio NativeVideoSource adapter is not installed')
}

fn missing_native_video_poll(_ &NativeHandle) !NativeVideoRequestPoll {
	return error('Native video task poll adapter is not installed')
}

fn missing_start_capture(_ NativeHandle, _ ScreenCaptureCallback) !NativeHandle {
	return error('ScreenCaptureSource stream adapter is not installed')
}

fn missing_video_capture(_ &NativeHandle, _ &VideoFrame) ! {
	return error('NativeVideoSource capture-frame adapter is not installed')
}

fn missing_video_track(_ &string, _ &NativeHandle) !NativeHandle {
	return error('LiveKit local video track adapter is not installed')
}

pub fn create_buffer_pool(width u32, height u32, backend VideoBackend) !NativeHandle {
	pool := backend.create_pool(PoolAttributes{ width: width, height: height }) or { return error('failed to create pixel buffer pool: ' + err.msg()) }
	if pool.id() == 0 { return error('CoreVideo returned a null pixel buffer pool') }
	return pool
}

pub fn video_frame_buffer_from_webrtc_macos(pool &NativeHandle, buffer VideoBuffer, backend VideoBackend) ?RemoteVideoFrame {
	if buffer.native.len > 0 {
		if buffer.native[0].id() == 0 { return none }
		return PixelVideoFrame{ pixel_buffer: buffer.native[0].clone() }
	}
	i420 := buffer.i420 or { return none }
	pixel := backend.create_pixel(pool) or {
		backend.log_error('failed to create pixel buffer: ' + err.msg())
		return none
	}
	if pixel.id() == 0 { return none }
	mut planes := backend.lock_pixel(&pixel) or { return none }
	backend.i420_to_nv12(&i420, mut planes) or {
		backend.unlock_pixel(&pixel, planes) or {}
		return none
	}
	backend.unlock_pixel(&pixel, planes) or { return none }
	return PixelVideoFrame{ pixel_buffer: pixel }
}

pub fn video_frame_buffer_from_webrtc(buffer VideoBuffer, backend VideoBackend) ?RemoteVideoFrame {
	width := buffer.width
	height := buffer.height
	byte_len := u64(width) * u64(height) * 4
	if byte_len > u64(max_int) || width > u32(max_int / 4) { return none }
	stride := width * 4
	// Motivation for this unsafe code is to avoid initializing the frame data, since to_argb
	// will write all bytes anyway.
	// V owns and initializes this allocation; the adapter writes every byte. No raw
	// allocation is needed to preserve the source's pixels and transfer semantics.
	mut argb_image := []u8{len: int(byte_len)}
	backend.to_argb(&buffer, mut argb_image, stride) or {
		backend.log_error(err.msg())
		return none
	}
	// TODO: Unclear why providing argb_image to RgbaImage works properly.
	if u64(argb_image.len) != byte_len {
		backend.log_error('Bug: not enough bytes allocated for image.')
		return none
	}
	return ImageVideoFrame{ image: arc.new(RenderImage{ width: width, height: height, pixels: argb_image }) }
}

fn new_nv12(width u32, height u32, stride_y u32, stride_uv u32) ?Nv12Buffer {
	y_len := u64(stride_y) * u64(height)
	uv_len := u64(stride_uv) * ((u64(height) + 1) / 2)
	if y_len > u64(max_int) || uv_len > u64(max_int) { return none }
	return Nv12Buffer{
		width:     width
		height:    height
		stride_y:  stride_y
		stride_uv: stride_uv
		y:         []u8{len: int(y_len)}
		uv:        []u8{len: int(uv_len)}
	}
}

pub fn video_frame_buffer_to_webrtc_macos(frame ScreenCaptureFrame) ?VideoBuffer {
	if frame.native.len == 0 || frame.native[0].id() == 0 { return none }
	return VideoBuffer{ width: frame.width, height: frame.height, native: [frame.native[0].clone()] }
}

pub fn video_frame_buffer_to_webrtc(frame ScreenCaptureFrame, backend VideoBackend) ?VideoBuffer {
	match frame.format {
		.bgrx, .rgbx {
			mut buffer := new_nv12(frame.width, frame.height, frame.width, ((frame.width + 1) / 2) * 2) or { return none }
			if frame.format == .bgrx {
				backend.argb_to_nv12(&frame.data, frame.width * 4, mut buffer) or {
					backend.log_error(err.msg())
					return none
				}
			} else {
				backend.abgr_to_nv12(&frame.data, frame.width * 4, mut buffer) or {
					backend.log_error(err.msg())
					return none
				}
			}
			return VideoBuffer{ width: frame.width, height: frame.height, nv12: buffer }
		}
		.yuv {
			mut buffer := new_nv12(frame.width, frame.height, frame.luminance_stride, frame.chrominance_stride) or { return none }
			assert buffer.y.len == frame.luminance_bytes.len
			assert buffer.uv.len == frame.chrominance_bytes.len
			buffer.y = frame.luminance_bytes.clone()
			buffer.uv = frame.chrominance_bytes.clone()
			return VideoBuffer{ width: frame.width, height: frame.height, nv12: buffer }
		}
		else {
			backend.log_error('Expected BGRx or YUV frame from scap screen capture but got some other format.')
			return none
		}
	}
}

pub struct ScreenCaptureCallback {
	backend VideoBackend
	source  NativeHandle @[required]
}

pub fn (callback &ScreenCaptureCallback) receive(frame ScreenCaptureFrame) {
	buffer := if callback.backend.platform == .macos {
		video_frame_buffer_to_webrtc_macos(frame) or { return }
	} else {
		video_frame_buffer_to_webrtc(frame, callback.backend) or { return }
	}
	video_frame := VideoFrame{ buffer: buffer, rotation: 0, timestamp_us: 0 }
	callback.backend.capture_frame(&callback.source, &video_frame) or { callback.backend.log_error(err.msg()) }
}

pub struct LocalVideoTrack {
pub:
	name   string
	native NativeHandle @[required]
}

pub struct VideoCapture {
pub:
	track  LocalVideoTrack
	stream NativeHandle @[required]
}

pub enum LocalVideoCapturePhase {
	metadata
	video_source
	capture_stream
	complete
}

pub struct VideoCapturePoll {
pub:
	state PollState
	value []VideoCapture
}

// Own both await states, including the capture-source clone and callback. The
// native task adapters may return pending without retaining borrowed arguments.
pub struct LocalVideoCaptureTask {
	backend VideoBackend
mut:
	phase          LocalVideoCapturePhase
	capture_source []NativeHandle
	source         []NativeHandle
	request        []NativeHandle
}

pub fn capture_local_video_track(capture_source &NativeHandle, backend VideoBackend) LocalVideoCaptureTask {
	return LocalVideoCaptureTask{ backend: backend, capture_source: [capture_source.clone()] }
}

pub fn (mut task LocalVideoCaptureTask) cancel() {
	task.request = []NativeHandle{}
	task.source = []NativeHandle{}
	task.capture_source = []NativeHandle{}
	task.phase = .complete
}

pub fn (mut task LocalVideoCaptureTask) poll() !VideoCapturePoll {
	return task.poll_inner() or {
		task.cancel()
		return err
	}
}

// Consume the response in a named owner scope. This also releases its original
// result owner before the caller advances to the next asynchronous phase.
fn take_native_video_result(result NativeVideoRequestPoll, missing string) !NativeHandle {
	if result.state != .item || result.value.len != 1 { return error(missing) }
	return result.value[0].clone()
}

fn finish_video_capture(stream NativeHandle, source &NativeHandle, backend VideoBackend) !VideoCapture {
	name := 'screen share'
	track := backend.new_local_video_track(&name, source)!
	return VideoCapture{ track: LocalVideoTrack{ name: name, native: track }, stream: stream }
}

fn (mut task LocalVideoCaptureTask) poll_inner() !VideoCapturePoll {
	for {
		match task.phase {
			.metadata {
				metadata := task.backend.capture_metadata(&task.capture_source[0])!
				task.request = [task.backend.new_video_source(metadata, true)!]
				task.phase = .video_source
			}
			.video_source {
				result := task.backend.poll_video_source(&task.request[0])!
				if result.state == .pending { return VideoCapturePoll{ state: .pending } }
				task.source = [take_native_video_result(result, 'video source task ended without a native source')!]
				task.request = []NativeHandle{}
				task.request = [task.backend.start_capture(task.capture_source[0].clone(),
					ScreenCaptureCallback{ backend: task.backend, source: task.source[0].clone() })!]
				task.phase = .capture_stream
			}
			.capture_stream {
				result := task.backend.poll_capture(&task.request[0])!
				if result.state == .pending { return VideoCapturePoll{ state: .pending } }
				stream := take_native_video_result(result, 'screen capture task ended without a stream')!
				capture := finish_video_capture(stream, &task.source[0], task.backend)!
				task.cancel()
				return VideoCapturePoll{ state: .item, value: [capture] }
			}
			.complete { return VideoCapturePoll{ state: .ended } }
		}
	}
	return VideoCapturePoll{ state: .ended }
}

pub struct VideoConversionJob {
pub:
	backend VideoBackend
	buffer  VideoBuffer
}

pub fn (job VideoConversionJob) run() ?RemoteVideoFrame {
	return video_frame_buffer_from_webrtc(job.buffer, job.backend)
}

pub struct RemoteVideoStream {
	backend VideoBackend
	stream  NativeHandle @[required]
mut:
	pool                   []NativeHandle
	most_recent_frame_size PixelSize
	pending_conversion     []NativeHandle
}

pub fn play_remote_video_track(track &NativeHandle, backend VideoBackend) !RemoteVideoStream {
	return RemoteVideoStream{ backend: backend, stream: backend.new_video_stream(track)! }
}

struct RemoteVideoStep {
	continue_polling bool
	result           RemoteVideoPoll
}

// Consume each extracted frame through a named owner parameter. The upstream
// compiler does not release an owned optional payload abandoned inside a loop.
fn (mut stream RemoteVideoStream) process_video_poll(next VideoPoll) !RemoteVideoStep {
	if next.state != .item {
		return RemoteVideoStep{ result: RemoteVideoPoll{ state: next.state } }
	}
	frame := next.frame or { return error('video stream yielded an item without a frame') }
	return stream.process_video_frame(frame)
}

fn discard_video_frame(frame VideoFrame) {
	_ = frame.rotation
}

fn (mut stream RemoteVideoStream) process_video_frame(frame VideoFrame) !RemoteVideoStep {
	if stream.backend.platform == .macos {
		size := PixelSize{ width: frame.buffer.width, height: frame.buffer.height }
		if stream.pool.len == 0 || size != stream.most_recent_frame_size {
			stream.pool = []NativeHandle{}
			if pool := create_buffer_pool(size.width, size.height, stream.backend) {
				stream.pool << pool
			} else {
				stream.backend.log_error(err.msg())
			}
			stream.most_recent_frame_size = size
		}
		if size.width < 10 && size.height < 10 {
			// when the remote stops sharing, we get an 8x8 black image.
			// In a lil bit, the unpublish will come through and close the view,
			// but until then, don't flash black.
			discard_video_frame(frame)
			return RemoteVideoStep{ continue_polling: true }
		}
		if stream.pool.len > 0 {
			if converted := video_frame_buffer_from_webrtc_macos(&stream.pool[0], frame.buffer, stream.backend) {
				return RemoteVideoStep{ result: RemoteVideoPoll{ state: .item, frame: converted } }
			}
			return RemoteVideoStep{ continue_polling: true }
		}
		discard_video_frame(frame)
	} else {
		stream.pending_conversion = [stream.backend.spawn_conversion(VideoConversionJob{ backend: stream.backend, buffer: frame.buffer })!]
	}
	return RemoteVideoStep{ continue_polling: true }
}

pub fn (mut stream RemoteVideoStream) poll_next() !RemoteVideoPoll {
	for {
		if stream.pending_conversion.len > 0 {
			result := stream.backend.poll_conversion(&stream.pending_conversion[0])!
			if result.state == .pending { return result }
			stream.pending_conversion = []NativeHandle{}
			if frame := result.frame { return RemoteVideoPoll{ state: .item, frame: frame } }
		}
		next := stream.backend.next_video_frame(&stream.stream)!
		step := stream.process_video_poll(next)!
		if !step.continue_polling { return step.result }
	}
	return RemoteVideoPoll{ state: .ended }
}
