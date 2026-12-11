// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete Windows ABI attachment for the V editor host. All editor decisions
// stay in V. Direct2D/DirectWrite own real text and pixels; Win32 owns windowing,
// clipboard and input. This file is compiled as C++ because the Windows SDK's
// DirectWrite headers are not C-compatible; its exports keep C linkage.
#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <windowsx.h>
#include <d2d1.h>
#include <dwrite.h>
#include <wincodec.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <new>
#include <string>
#include <vector>
#include "native_windows.h"

// Minimal owning COM pointer; the SDK's WRL headers are not on V's MSVC path.
template <typename T>
class ComPtr {
public:
	ComPtr() = default;
	ComPtr(std::nullptr_t) noexcept {}

	~ComPtr() {
		if (p_) p_->Release();
	}
	ComPtr(const ComPtr &) = delete;
	ComPtr &operator=(const ComPtr &) = delete;
	ComPtr(ComPtr &&other) noexcept : p_(other.p_) {
		other.p_ = nullptr;
	}
	ComPtr &operator=(ComPtr &&other) noexcept {
		if (this != &other) {
			Reset();
			p_ = other.p_;
			other.p_ = nullptr;
		}
		return *this;
	}
	T *Get() const {
		return p_;
	}
	T **GetAddressOf() {
		return &p_;
	}
	T *operator->() const {
		return p_;
	}
	explicit operator bool() const {
		return p_ != nullptr;
	}
	void Reset() {
		if (p_) {
			p_->Release();
			p_ = nullptr;
		}
	}

private:
	T *p_ = nullptr;
};

static const int ZP_STACK_LIMIT = 32;
static char zp_open_error[512];

struct zp_host {
	HWND window = nullptr;
	HDC dc = nullptr;
	HBITMAP bitmap = nullptr;
	HGDIOBJ previous_bitmap = nullptr;
	void *bits = nullptr;
	int width = 0;
	int height = 0;
	int pixel_width = 0;
	int pixel_height = 0;
	int headless = 0;
	int clip_depth = 0;
	bool tracking_mouse = false;
	bool drawing = false;
	double scale = 1.0;
	double origin_x = 0.0;
	double origin_y = 0.0;
	bool com_initialized = false;
	std::string error;
	ComPtr<ID2D1Factory> d2d_factory;
	ComPtr<ID2D1DCRenderTarget> target;
	ComPtr<ID2D1SolidColorBrush> brush;
	ComPtr<IDWriteFactory> dwrite;
	ComPtr<IDWriteTextFormat> formats[4];
	struct StackEntry {
		D2D1_MATRIX_3X2_F matrix{};
		double origin_x = 0.0;
		double origin_y = 0.0;
		bool clip = false;
	} stack[ZP_STACK_LIMIT];
	int click_count = 0;
	POINT click_point{};
	DWORD click_time = 0;
	std::string clipboard_text;
	std::string pending_text;
	zp_event pending_event{};
};

static zp_host *zp_window_host;

static int zp_fail(zp_host *h, const std::string &message) {
	if (h) {
		h->error = message;
	} else {
		std::snprintf(zp_open_error, sizeof(zp_open_error), "%s", message.c_str());
	}
	return 0;
}

static int zp_dimensions(int width, int height) {
	return width > 0 && height > 0 && width <= 16384 && height <= 16384 &&
		(uint64_t)width * (uint64_t)height <= 67108864;
}

// --- UTF-8 / UTF-16 helpers -------------------------------------------------

static bool zp_valid_text(zp_host *h, const char *text, int len, double size) {
	if (len < 0 || len > (int)ZP_CLIP_LIMIT || !std::isfinite(size) || size <= 0 || size > 512) {
		zp_fail(h, "Invalid text length or font size");
		return false;
	}
	if (len > 0 && !text) {
		zp_fail(h, "Missing text");
		return false;
	}
	if (len > 0 && std::memchr(text, 0, (size_t)len)) {
		zp_fail(h, "Text contains invalid UTF-8 or an embedded NUL");
		return false;
	}
	if (len > 0 && MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, len, nullptr, 0) == 0) {
		zp_fail(h, "Text contains invalid UTF-8 or an embedded NUL");
		return false;
	}
	return true;
}

static std::wstring zp_wide(const char *text, int len) {
	int count = len > 0 ? MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, len, nullptr, 0) : 0;
	std::wstring result((size_t)(count > 0 ? count : 0), L'\0');
	if (count > 0) MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, len, &result[0], count);
	return result;
}

static int zp_byte_offset(const std::wstring &wide, int index) {
	if (index <= 0) return 0;
	if (index > (int)wide.size()) index = (int)wide.size();
	return WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), index, nullptr, 0, nullptr, nullptr);
}

static int zp_wide_offset(const std::wstring &wide, int byte_offset) {
	int bytes = 0;
	for (size_t index = 0; index < wide.size(); index++) {
		int width = wide[index] >= 0xD800 && wide[index] <= 0xDBFF && index + 1 < wide.size() ? 2 : 1;
		int step = WideCharToMultiByte(CP_UTF8, 0, wide.c_str() + index, width, nullptr, 0, nullptr, nullptr);
		if (bytes + step > byte_offset) return (int)index;
		bytes += step;
		if (bytes == byte_offset) return (int)index + width;
		index += (size_t)width - 1;
	}
	return (int)wide.size();
}

// DirectWrite shapes grapheme clusters; the hit-test length at a position is
// the size of the cluster that starts there.
static int zp_cluster_length(IDWriteTextLayout *layout, int index) {
	FLOAT x = 0;
	FLOAT y = 0;
	DWRITE_HIT_TEST_METRICS hit{};
	layout->HitTestTextPosition((UINT32)index, FALSE, &x, &y, &hit);
	int length = (int)hit.length;
	if (length < 1) length = 1;
	return length;
}

// --- DirectWrite layout ----------------------------------------------------

static ComPtr<IDWriteTextLayout> zp_make_layout(zp_host *h, const char *text, int len,
	double size, double max_width, bool wrap, int style) {
	if (!h) {
		zp_fail(nullptr, "native window has been released");
		return nullptr;
	}
	if (!zp_valid_text(h, text, len, size)) return nullptr;
	std::wstring wide = zp_wide(text, len);
	IDWriteTextFormat *format = h->formats[style & 3].Get();
	format->SetWordWrapping(wrap ? DWRITE_WORD_WRAPPING_WRAP : DWRITE_WORD_WRAPPING_NO_WRAP);
	ComPtr<IDWriteTextLayout> layout;
	HRESULT result = h->dwrite->CreateTextLayout(wide.c_str(), (UINT32)wide.size(), format,
		(FLOAT)max_width, 1.0e7f, layout.GetAddressOf());
	if (FAILED(result) || !layout) {
		zp_fail(h, "Cannot shape native text");
		return nullptr;
	}
	DWRITE_TEXT_RANGE range = { 0, (UINT32)wide.size() };
	layout->SetFontSize((FLOAT)size, range);
	return layout;
}

static double zp_layout_width(zp_host *h, const char *text, int len, double size, int style) {
	ComPtr<IDWriteTextLayout> layout = zp_make_layout(h, text, len, size, 1.0e7, false, style);
	if (!layout) return 0;
	DWRITE_TEXT_METRICS metrics{};
	layout->GetMetrics(&metrics);
	return metrics.width;
}

// --- Drawing ---------------------------------------------------------------

static int zp_ensure_draw(zp_host *h) {
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (!h->target) return zp_fail(h, "Native drawing target is unavailable");
	if (!h->drawing) {
		h->target->BeginDraw();
		h->drawing = true;
	}
	return 1;
}

static int zp_flush(zp_host *h) {
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (h->drawing) {
		HRESULT result = h->target->EndDraw();
		h->drawing = false;
		if (FAILED(result)) return zp_fail(h, "Native drawing failed");
	}
	GdiFlush();
	return 1;
}

static void zp_set_color(zp_host *h, double r, double g, double b, double a) {
	h->brush->SetColor(D2D1::ColorF((FLOAT)r, (FLOAT)g, (FLOAT)b, (FLOAT)a));
}

static int zp_unclip(zp_host *h) {
	if (h->clip_depth == 0) return zp_fail(h, "Native clip stack is empty");
	h->clip_depth--;
	const zp_host::StackEntry &entry = h->stack[h->clip_depth];
	if (entry.clip) h->target->PopAxisAlignedClip();
	h->target->SetTransform(entry.matrix);
	h->origin_x = entry.origin_x;
	h->origin_y = entry.origin_y;
	return 1;
}

extern "C" int zp_begin_frame(void *ptr, double r, double g, double b, double a) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	while (h->clip_depth > 0) {
		if (!zp_unclip(h)) return 0;
	}
	h->origin_x = 0;
	h->origin_y = 0;
	if (!zp_ensure_draw(h)) return 0;
	h->target->Clear(D2D1::ColorF((FLOAT)(r * a), (FLOAT)(g * a), (FLOAT)(b * a), (FLOAT)a));
	h->target->SetTransform(D2D1::Matrix3x2F::Scale((FLOAT)h->scale, (FLOAT)h->scale));
	return 1;
}

extern "C" int zp_fill_rect(void *ptr, double x, double y, double w, double ht,
	double r, double g, double b, double a) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (w < 0 || ht < 0) return zp_fail(h, "rectangle dimensions must be nonnegative");
	if (!zp_ensure_draw(h)) return 0;
	zp_set_color(h, r, g, b, a);
	h->target->FillRectangle(D2D1::RectF((FLOAT)x, (FLOAT)y, (FLOAT)(x + w), (FLOAT)(y + ht)),
		h->brush.Get());
	return 1;
}

static int zp_draw_segment(zp_host *h, const char *text, int len, double x, double y, double size,
	double r, double g, double b, double a, int style) {
	if (len <= 0) return 1;
	ComPtr<IDWriteTextLayout> layout = zp_make_layout(h, text, len, size, 1.0e7, false, style);
	if (!layout) return 0;
	if (!zp_ensure_draw(h)) return 0;
	zp_set_color(h, r, g, b, a);
	h->target->DrawTextLayout(D2D1::Point2F((FLOAT)x, (FLOAT)y), layout.Get(), h->brush.Get(),
		D2D1_DRAW_TEXT_OPTIONS_NONE);
	return 1;
}

extern "C" int zp_draw_colored_text(void *ptr, const char *text, int len, double x, double y,
	double size, double r, double g, double b, double a, const zp_text_color *colors, int count) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (!zp_valid_text(h, text, len, size)) return 0;
	if (count <= 0) return zp_draw_segment(h, text, len, x, y, size, r, g, b, a, 0);
	int previous = 0;
	double offset = 0;
	for (int index = 0; index < count; index++) {
		if (colors[index].start < previous || colors[index].end <= colors[index].start || colors[index].end > len) {
			return zp_fail(h, "Text colors require ordered, nonoverlapping ranges within the line");
		}
		if (!zp_draw_segment(h, text + previous, colors[index].start - previous, x + offset, y, size, r, g, b, a, 0)) return 0;
		offset += zp_layout_width(h, text + previous, colors[index].start - previous, size, 0);
		uint32_t rgb = colors[index].rgb;
		if (!zp_draw_segment(h, text + colors[index].start, colors[index].end - colors[index].start, x + offset, y, size,
			((rgb >> 16) & 255) / 255.0, ((rgb >> 8) & 255) / 255.0, (rgb & 255) / 255.0, a, colors[index].style)) {
			return 0;
		}
		offset += zp_layout_width(h, text + colors[index].start, colors[index].end - colors[index].start, size, colors[index].style);
		previous = colors[index].end;
	}
	return zp_draw_segment(h, text + previous, len - previous, x + offset, y, size, r, g, b, a, 0);
}

extern "C" int zp_draw_text(void *ptr, const char *text, int len, double x, double y,
	double size, double r, double g, double b, double a) {
	return zp_draw_colored_text(ptr, text, len, x, y, size, r, g, b, a, nullptr, 0);
}

// --- Text queries ----------------------------------------------------------

extern "C" int zp_measure(void *ptr, const char *text, int len, double size,
	double *w, double *ht, double *ascent) {
	zp_host *h = static_cast<zp_host *>(ptr);
	ComPtr<IDWriteTextLayout> layout = zp_make_layout(h, text, len, size, 1.0e7, false, 0);
	if (!layout) return 0;
	DWRITE_TEXT_METRICS metrics{};
	layout->GetMetrics(&metrics);
	DWRITE_LINE_METRICS line{};
	UINT32 line_count = 0;
	layout->GetLineMetrics(&line, 1, &line_count);
	*w = metrics.width;
	*ht = metrics.height;
	*ascent = line_count > 0 ? line.baseline : 0;
	return 1;
}

extern "C" int zp_hit_test(void *ptr, const char *text, int len, double size, double x) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!std::isfinite(x)) {
		zp_fail(h, "Non-finite text hit-test coordinate");
		return -1;
	}
	ComPtr<IDWriteTextLayout> layout = zp_make_layout(h, text, len, size, 1.0e7, false, 0);
	if (!layout) return -1;
	BOOL trailing = FALSE;
	BOOL inside = FALSE;
	DWRITE_HIT_TEST_METRICS hit{};
	layout->HitTestPoint((FLOAT)x, 0.0f, &trailing, &inside, &hit);
	std::wstring wide = zp_wide(text, len);
	UINT32 position = hit.textPosition;
	if (trailing && position < wide.size()) position += (UINT32)zp_cluster_length(layout.Get(), (int)position);
	return zp_byte_offset(wide, (int)position);
}

extern "C" double zp_caret_x(void *ptr, const char *text, int len, double size, int offset) {
	zp_host *h = static_cast<zp_host *>(ptr);
	ComPtr<IDWriteTextLayout> layout = zp_make_layout(h, text, len, size, 1.0e7, false, 0);
	if (!layout) return -1.0e200;
	if (offset < 0 || offset > len) {
		zp_fail(h, "Caret offset outside text");
		return -1.0e200;
	}
	std::wstring wide = zp_wide(text, len);
	FLOAT x = 0;
	FLOAT y = 0;
	DWRITE_HIT_TEST_METRICS hit{};
	layout->HitTestTextPosition((UINT32)zp_wide_offset(wide, offset), FALSE, &x, &y, &hit);
	return x;
}

extern "C" int zp_cluster_boundary(void *ptr, const char *text, int len, int offset, int direction) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!zp_valid_text(h, text, len, 16.0)) return -1;
	if (offset < 0 || offset > len || direction == 0) {
		zp_fail(h, "Invalid grapheme movement request");
		return -1;
	}
	std::wstring wide = zp_wide(text, len);
	ComPtr<IDWriteTextLayout> layout = zp_make_layout(h, text, len, 16.0, 1.0e7, false, 0);
	if (!layout) return -1;
	int index = zp_wide_offset(wide, offset);
	if (zp_byte_offset(wide, index) != offset) {
		zp_fail(h, "Grapheme offset splits UTF-8");
		return -1;
	}
	if (direction > 0) {
		if (index >= (int)wide.size()) return len;
		return zp_byte_offset(wide, index + zp_cluster_length(layout.Get(), index));
	}
	if (index <= 0) return 0;
	int previous = 0;
	while (previous < index) {
		int next = previous + zp_cluster_length(layout.Get(), previous);
		if (next >= index) break;
		previous = next;
	}
	return zp_byte_offset(wide, previous);
}

extern "C" int zp_grapheme_boundaries(void *ptr, const char *text, int len, int32_t *offsets) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!zp_valid_text(h, text, len, 16.0)) return -1;
	std::wstring wide = zp_wide(text, len);
	ComPtr<IDWriteTextLayout> layout = zp_make_layout(h, text, len, 16.0, 1.0e7, false, 0);
	if (!layout) return -1;
	int written = 0;
	offsets[written++] = 0;
	for (int index = 0; index < (int)wide.size();) {
		index += zp_cluster_length(layout.Get(), index);
		if (index >= (int)wide.size()) break;
		offsets[written++] = zp_byte_offset(wide, index);
	}
	if (len > 0) offsets[written++] = len;
	return written;
}

extern "C" int zp_wrap_starts(void *ptr, const char *text, int len, double size, double width,
	int32_t *offsets, int capacity, int ui_font) {
	(void)ui_font;
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!std::isfinite(width) || width <= 0 || width > 2097151.0) {
		zp_fail(h, "Invalid line wrap width");
		return -1;
	}
	ComPtr<IDWriteTextLayout> layout = zp_make_layout(h, text, len, size, width, true, 0);
	if (!layout) return -1;
	UINT32 line_count = 0;
	layout->GetLineMetrics(nullptr, 0, &line_count);
	int count = 1;
	if (capacity > 0) offsets[0] = 0;
	if (line_count > 1) {
		std::vector<DWRITE_LINE_METRICS> lines(line_count);
		layout->GetLineMetrics(lines.data(), line_count, &line_count);
		std::wstring wide = zp_wide(text, len);
		int wide_start = 0;
		int previous = 0;
		for (UINT32 index = 0; index + 1 < line_count; index++) {
			wide_start += (int)lines[index].length;
			int start = zp_byte_offset(wide, wide_start);
			if (start <= previous || start >= len) continue;
			if (count < capacity) offsets[count] = start;
			count++;
			previous = start;
		}
	}
	return count;
}

// --- Clip and origin stacks ------------------------------------------------

extern "C" int zp_clip(void *ptr, double x, double y, double width, double height) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (h->clip_depth >= ZP_STACK_LIMIT) return zp_fail(h, "Native clip stack limit exceeded");
	if (width < 0 || height < 0) return zp_fail(h, "Clip dimensions must be nonnegative");
	if (!zp_ensure_draw(h)) return 0;
	zp_host::StackEntry &entry = h->stack[h->clip_depth];
	h->target->GetTransform(&entry.matrix);
	entry.origin_x = h->origin_x;
	entry.origin_y = h->origin_y;
	entry.clip = true;
	h->clip_depth++;
	h->target->PushAxisAlignedClip(D2D1::RectF((FLOAT)x, (FLOAT)y, (FLOAT)(x + width), (FLOAT)(y + height)),
		D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
	return 1;
}

extern "C" int zp_push_origin(void *ptr, double x, double y) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (h->clip_depth >= ZP_STACK_LIMIT) return zp_fail(h, "Native clip stack limit exceeded");
	if (!zp_ensure_draw(h)) return 0;
	zp_host::StackEntry &entry = h->stack[h->clip_depth];
	h->target->GetTransform(&entry.matrix);
	entry.origin_x = h->origin_x;
	entry.origin_y = h->origin_y;
	entry.clip = false;
	h->clip_depth++;
	h->origin_x += x;
	h->origin_y += y;
	h->target->SetTransform(D2D1::Matrix3x2F::Translation((FLOAT)h->origin_x, (FLOAT)h->origin_y) *
		D2D1::Matrix3x2F::Scale((FLOAT)h->scale, (FLOAT)h->scale));
	return 1;
}

extern "C" int zp_unclip(void *ptr) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	return zp_unclip(h);
}

// --- Raster lifecycle ------------------------------------------------------

static void zp_release_target(zp_host *h) {
	h->brush.Reset();
	if (h->target) {
		if (h->drawing) {
			h->target->EndDraw();
			h->drawing = false;
		}
		h->target.Reset();
	}
	if (h->bitmap) {
		if (h->dc) SelectObject(h->dc, h->previous_bitmap);
		DeleteObject(h->bitmap);
		h->bitmap = nullptr;
		h->bits = nullptr;
	}
	if (h->dc) {
		DeleteDC(h->dc);
		h->dc = nullptr;
	}
}

static int zp_create_target(zp_host *h) {
	zp_release_target(h);
	h->pixel_width = (int)std::ceil(h->width * h->scale);
	h->pixel_height = (int)std::ceil(h->height * h->scale);
	if (!zp_dimensions(h->pixel_width, h->pixel_height)) {
		return zp_fail(h, "Window dimensions exceed native surface limits");
	}
	BITMAPINFO info{};
	info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
	info.bmiHeader.biWidth = h->pixel_width;
	info.bmiHeader.biHeight = -h->pixel_height;
	info.bmiHeader.biPlanes = 1;
	info.bmiHeader.biBitCount = 32;
	info.bmiHeader.biCompression = BI_RGB;
	h->dc = CreateCompatibleDC(nullptr);
	if (!h->dc) return zp_fail(h, "Cannot create native drawing context");
	h->bitmap = CreateDIBSection(h->dc, &info, DIB_RGB_COLORS, &h->bits, nullptr, 0);
	if (!h->bitmap || !h->bits) return zp_fail(h, "Cannot create native bitmap");
	h->previous_bitmap = SelectObject(h->dc, h->bitmap);
	D2D1_RENDER_TARGET_PROPERTIES properties = D2D1::RenderTargetProperties(
		D2D1_RENDER_TARGET_TYPE_DEFAULT,
		D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
		96, 96);
	HRESULT result = h->d2d_factory->CreateDCRenderTarget(&properties, h->target.GetAddressOf());
	if (FAILED(result) || !h->target) return zp_fail(h, "Cannot create Direct2D render target");
	RECT rect = { 0, 0, h->pixel_width, h->pixel_height };
	result = h->target->BindDC(h->dc, &rect);
	if (FAILED(result)) return zp_fail(h, "Cannot bind Direct2D render target");
	h->target->SetDpi(96, 96);
	h->target->SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
	result = h->target->CreateSolidColorBrush(D2D1::ColorF(D2D1::ColorF::Black), h->brush.GetAddressOf());
	if (FAILED(result) || !h->brush) return zp_fail(h, "Cannot create Direct2D brush");
	return 1;
}

extern "C" int zp_resize(void *ptr, int width, int height) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (!zp_dimensions(width, height)) return zp_fail(h, "Window dimensions exceed native surface limits");
	if (width == h->width && height == h->height && h->target) return 1;
	int previous_width = h->width;
	int previous_height = h->height;
	h->width = width;
	h->height = height;
	if (!zp_create_target(h)) {
		h->width = previous_width;
		h->height = previous_height;
		return 0;
	}
	h->clip_depth = 0;
	h->origin_x = 0;
	h->origin_y = 0;
	if (h->window) SetWindowPos(h->window, nullptr, 0, 0, width, height, SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
	return 1;
}

extern "C" int zp_resize_scaled(void *ptr, int width, int height, double scale) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (!h->headless) return zp_fail(h, "Only an image surface follows its host's scale");
	if (!(scale >= 1 && scale <= 4)) return zp_fail(h, "Window scale must be between 1 and 4");
	h->scale = scale;
	return zp_resize(ptr, width, height);
}

extern "C" int zp_pixel_size(void *ptr, int *width, int *height) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (!h->headless) return zp_fail(h, "Pixel copies require an image surface");
	*width = h->pixel_width;
	*height = h->pixel_height;
	return 1;
}

extern "C" int zp_copy_rgba(void *ptr, uint8_t *pixels, size_t len) {
	zp_host *h = static_cast<zp_host *>(ptr);
	int width = 0;
	int height = 0;
	if (!zp_pixel_size(ptr, &width, &height)) return 0;
	if (!pixels || len < (size_t)width * height * 4) return zp_fail(h, "Pixel buffer is smaller than the raster");
	if (!zp_flush(h)) return 0;
	const uint32_t *source = static_cast<const uint32_t *>(h->bits);
	for (int y = 0; y < height; y++) {
		const uint32_t *row = source + (size_t)y * h->pixel_width;
		uint8_t *out = pixels + (size_t)y * width * 4;
		for (int x = 0; x < width; x++) {
			uint32_t pixel = row[x];
			out[x * 4] = (uint8_t)(pixel >> 16);
			out[x * 4 + 1] = (uint8_t)(pixel >> 8);
			out[x * 4 + 2] = (uint8_t)pixel;
			out[x * 4 + 3] = (uint8_t)(pixel >> 24);
		}
	}
	return 1;
}

extern "C" int zp_present(void *ptr) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (!zp_flush(h)) return 0;
	if (h->window) {
		HDC window_dc = GetDC(h->window);
		if (!window_dc) return zp_fail(h, "Cannot acquire the native window context");
		BitBlt(window_dc, 0, 0, h->width, h->height, h->dc, 0, 0, SRCCOPY);
		ReleaseDC(h->window, window_dc);
	}
	return 1;
}

extern "C" int zp_write_png(void *ptr, const char *path) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (!zp_flush(h)) return 0;
	int wide_len = MultiByteToWideChar(CP_UTF8, 0, path, -1, nullptr, 0);
	if (wide_len <= 0) return zp_fail(h, "Cannot encode the output path");
	std::wstring wide((size_t)wide_len, L'\0');
	MultiByteToWideChar(CP_UTF8, 0, path, -1, &wide[0], wide_len);
	ComPtr<IWICImagingFactory> factory;
	ComPtr<IWICStream> stream;
	ComPtr<IWICBitmapEncoder> encoder;
	ComPtr<IWICBitmapFrameEncode> frame;
	ComPtr<IPropertyBag2> properties;
	HRESULT result = CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER,
		__uuidof(IWICImagingFactory), (void **)factory.GetAddressOf());
	if (FAILED(result)) return zp_fail(h, "Cannot create the PNG encoder factory");
	result = factory->CreateStream(stream.GetAddressOf());
	if (FAILED(result)) return zp_fail(h, "Cannot create the PNG stream");
	result = stream->InitializeFromFilename(wide.c_str(), GENERIC_WRITE);
	if (FAILED(result)) return zp_fail(h, "Cannot open the PNG output path");
	result = factory->CreateEncoder(GUID_ContainerFormatPng, nullptr, encoder.GetAddressOf());
	if (FAILED(result)) return zp_fail(h, "Cannot create the PNG encoder");
	result = encoder->Initialize(stream.Get(), WICBitmapEncoderNoCache);
	if (FAILED(result)) return zp_fail(h, "Cannot initialize the PNG encoder");
	result = encoder->CreateNewFrame(frame.GetAddressOf(), properties.GetAddressOf());
	if (FAILED(result)) return zp_fail(h, "Cannot create the PNG frame");
	result = frame->Initialize(properties.Get());
	if (FAILED(result)) return zp_fail(h, "Cannot initialize the PNG frame");
	result = frame->SetSize((UINT)h->pixel_width, (UINT)h->pixel_height);
	if (FAILED(result)) return zp_fail(h, "Cannot size the PNG frame");
	WICPixelFormatGUID format = GUID_WICPixelFormat32bppBGRA;
	result = frame->SetPixelFormat(&format);
	if (FAILED(result)) return zp_fail(h, "Cannot select the PNG pixel format");
	result = frame->WritePixels((UINT)h->pixel_height, (UINT)h->pixel_width * 4,
		(UINT)(h->pixel_width * h->pixel_height * 4), static_cast<BYTE *>(h->bits));
	if (FAILED(result)) return zp_fail(h, "Cannot write the PNG pixels");
	result = frame->Commit();
	if (FAILED(result)) return zp_fail(h, "Cannot commit the PNG frame");
	result = encoder->Commit();
	if (FAILED(result)) return zp_fail(h, "Cannot commit the PNG image");
	return 1;
}

extern "C" uint64_t zp_ink_pixels(void *ptr) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h || !h->headless) {
		zp_fail(h, "Pixel inspection requires an image surface");
		return UINT64_MAX;
	}
	if (!zp_flush(h)) return UINT64_MAX;
	const uint32_t *pixels = static_cast<const uint32_t *>(h->bits);
	uint32_t first = pixels[0];
	uint64_t count = 0;
	for (int y = 0; y < h->pixel_height; y++) {
		for (int x = 0; x < h->pixel_width; x++) {
			if (pixels[(size_t)y * h->pixel_width + x] != first) count++;
		}
	}
	return count;
}

extern "C" uint64_t zp_pixel_checksum(void *ptr) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h || !h->headless) {
		zp_fail(h, "Pixel inspection requires an image surface");
		return UINT64_MAX;
	}
	if (!zp_flush(h)) return UINT64_MAX;
	const uint8_t *bytes = static_cast<const uint8_t *>(h->bits);
	uint64_t hash = 1469598103934665603ULL;
	for (int y = 0; y < h->pixel_height; y++) {
		for (int x = 0; x < h->pixel_width * 4; x++) {
			hash ^= bytes[(size_t)y * h->pixel_width * 4 + x];
			hash *= 1099511628211ULL;
		}
	}
	return hash;
}

// --- Clipboard -------------------------------------------------------------

extern "C" int zp_clipboard_set(void *ptr, const char *text, int len) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (h->headless) return zp_fail(h, "OS clipboard requires a native window");
	if (!zp_valid_text(h, text, len, 16.0)) return zp_fail(h, "Clipboard text must be valid UTF-8 and at most 16 MiB");
	h->clipboard_text.assign(text, (size_t)len);
	if (!OpenClipboard(h->window)) return zp_fail(h, "Cannot open the OS clipboard");
	EmptyClipboard();
	HGLOBAL memory = GlobalAlloc(GMEM_MOVEABLE, (SIZE_T)len + 1);
	if (!memory) {
		CloseClipboard();
		return zp_fail(h, "Cannot allocate clipboard memory");
	}
	void *destination = GlobalLock(memory);
	if (destination) {
		if (len > 0) std::memcpy(destination, text, (size_t)len);
		static_cast<char *>(destination)[len] = 0;
	}
	GlobalUnlock(memory);
	if (!SetClipboardData(CF_UNICODETEXT, memory)) {
		GlobalFree(memory);
		CloseClipboard();
		return zp_fail(h, "Cannot set the OS clipboard");
	}
	CloseClipboard();
	return 1;
}

extern "C" int zp_clipboard_request(void *ptr) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (h->headless) return zp_fail(h, "OS clipboard requires a native window");
	if (!h->pending_text.empty()) return zp_fail(h, "A clipboard read is already pending");
	if (!OpenClipboard(h->window)) return zp_fail(h, "Cannot open the OS clipboard");
	HANDLE data = GetClipboardData(CF_UNICODETEXT);
	if (!data) {
		CloseClipboard();
		return zp_fail(h, "The OS clipboard has no text owner");
	}
	const WCHAR *wide = static_cast<const WCHAR *>(GlobalLock(data));
	int length = wide ? (int)wcslen(wide) : 0;
	if (length > (int)(ZP_CLIP_LIMIT / 4)) {
		GlobalUnlock(data);
		CloseClipboard();
		return zp_fail(h, "Clipboard text exceeds 16 MiB");
	}
	int bytes = wide ? WideCharToMultiByte(CP_UTF8, 0, wide, length, nullptr, 0, nullptr, nullptr) : 0;
	h->pending_text.assign((size_t)(bytes > 0 ? bytes : 0), '\0');
	if (bytes > 0) WideCharToMultiByte(CP_UTF8, 0, wide, length, &h->pending_text[0], bytes, nullptr, nullptr);
	if (wide) GlobalUnlock(data);
	CloseClipboard();
	return 1;
}

// --- Native window and event loop ------------------------------------------

extern "C" int zp_title(void *ptr, const char *title) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return zp_fail(nullptr, "native window has been released");
	if (h->headless) return zp_fail(h, "headless surfaces have no OS window title");
	if (!title) return zp_fail(h, "Title is missing");
	int wide_len = MultiByteToWideChar(CP_UTF8, 0, title, -1, nullptr, 0);
	std::wstring wide((size_t)wide_len, L'\0');
	MultiByteToWideChar(CP_UTF8, 0, title, -1, &wide[0], wide_len);
	SetWindowTextW(h->window, wide.c_str());
	return 1;
}

static uint64_t zp_key_code(WPARAM key) {
	switch (key) {
		case VK_BACK: return 0xff08;
		case VK_TAB: return 0xff09;
		case VK_RETURN: return 0xff0d;
		case VK_ESCAPE: return 0xff1b;
		case VK_HOME: return 0xff50;
		case VK_LEFT: return 0xff51;
		case VK_UP: return 0xff52;
		case VK_RIGHT: return 0xff53;
		case VK_DOWN: return 0xff54;
		case VK_PRIOR: return 0xff55;
		case VK_NEXT: return 0xff56;
		case VK_END: return 0xff57;
		case VK_APPS: return 0xff67;
		case VK_F2: return 0xffbf;
		case VK_F5: return 0xffc2;
		case VK_F10: return 0xffc7;
		case VK_CONTROL: return 0xffe3;
		case VK_DELETE: return 0xffff;
		default: return (uint64_t)key;
	}
}

static unsigned int zp_modifiers() {
	unsigned int modifiers = 0;
	if (GetKeyState(VK_SHIFT) & 0x8000) modifiers |= 1;
	if (GetKeyState(VK_CONTROL) & 0x8000) modifiers |= 4;
	if (GetKeyState(VK_MENU) & 0x8000) modifiers |= 8;
	if ((GetKeyState(VK_LWIN) & 0x8000) || (GetKeyState(VK_RWIN) & 0x8000)) modifiers |= 64;
	return modifiers;
}

static void zp_append_event_text(zp_event *event, const WCHAR *wide, int wide_len) {
	if (wide_len <= 0) return;
	int bytes = WideCharToMultiByte(CP_UTF8, 0, wide, wide_len, nullptr, 0, nullptr, nullptr);
	if (bytes <= 0) return;
	char *joined = event->text
		? (char *)std::realloc(event->text, event->text_len + (size_t)bytes + 1)
		: (char *)std::malloc((size_t)bytes + 1);
	if (!joined) return;
	WideCharToMultiByte(CP_UTF8, 0, wide, wide_len, joined + event->text_len, bytes, nullptr, nullptr);
	event->text = joined;
	event->text_len += (size_t)bytes;
	event->text[event->text_len] = 0;
}

static LRESULT CALLBACK zp_window_proc(HWND window, UINT message, WPARAM wparam, LPARAM lparam) {
	zp_host *h = zp_window_host;
	if (!h) return DefWindowProcW(window, message, wparam, lparam);
	zp_event *event = &h->pending_event;
	switch (message) {
		case WM_CLOSE:
			event->kind = ZP_CLOSE;
			return 0;
		case WM_DESTROY:
			h->window = nullptr;
			return 0;
		case WM_SIZE:
			event->kind = ZP_RESIZE;
			event->width = LOWORD(lparam);
			event->height = HIWORD(lparam);
			return 0;
		case WM_SETFOCUS:
			event->kind = ZP_FOCUS;
			event->focused = 1;
			return 0;
		case WM_KILLFOCUS:
			event->kind = ZP_FOCUS;
			event->focused = 0;
			return 0;
		case WM_KEYDOWN:
		case WM_SYSKEYDOWN:
			if (event->kind) return 0;
			event->kind = ZP_KEY;
			event->key = zp_key_code(wparam);
			event->modifiers = zp_modifiers();
			return 0;
		case WM_CHAR:
			if (event->kind == ZP_KEY && wparam >= 32) {
				WCHAR wide = (WCHAR)wparam;
				zp_append_event_text(event, &wide, 1);
				event->direct_text = 1;
			}
			return 0;
		case WM_LBUTTONDOWN:
		case WM_RBUTTONDOWN:
		case WM_MBUTTONDOWN: {
			if (event->kind) return 0;
			event->kind = ZP_MOUSE_DOWN;
			event->x = GET_X_LPARAM(lparam);
			event->y = GET_Y_LPARAM(lparam);
			event->button = message == WM_LBUTTONDOWN ? 1 : message == WM_MBUTTONDOWN ? 2 : 3;
			DWORD now = GetMessageTime();
			POINT point = { (LONG)event->x, (LONG)event->y };
			if (event->button == 1 && h->click_count > 0 && now - h->click_time <= 400 &&
				std::abs(point.x - h->click_point.x) <= 5 && std::abs(point.y - h->click_point.y) <= 5) {
				if (h->click_count < 3) h->click_count++;
			} else {
				h->click_count = 1;
			}
			h->click_point = point;
			h->click_time = now;
			event->click_count = h->click_count;
			return 0;
		}
		case WM_LBUTTONUP:
		case WM_RBUTTONUP:
		case WM_MBUTTONUP:
			if (event->kind) return 0;
			event->kind = ZP_MOUSE_UP;
			event->x = GET_X_LPARAM(lparam);
			event->y = GET_Y_LPARAM(lparam);
			event->button = message == WM_LBUTTONUP ? 1 : message == WM_MBUTTONUP ? 2 : 3;
			return 0;
		case WM_MOUSEMOVE:
			if (event->kind) return 0;
			if (!h->tracking_mouse) {
				TRACKMOUSEEVENT track{ sizeof(TRACKMOUSEEVENT), TME_LEAVE, window, 0 };
				if (TrackMouseEvent(&track)) h->tracking_mouse = true;
			}
			event->kind = ZP_MOUSE_MOVE;
			event->x = GET_X_LPARAM(lparam);
			event->y = GET_Y_LPARAM(lparam);
			return 0;
		case WM_MOUSEWHEEL:
			if (event->kind) return 0;
			event->kind = ZP_SCROLL;
			event->dy = -(double)GET_WHEEL_DELTA_WPARAM(wparam) / WHEEL_DELTA;
			return 0;
		case WM_MOUSELEAVE:
			h->tracking_mouse = false;
			if (event->kind) return 0;
			event->kind = ZP_MOUSE_LEAVE;
			return 0;
		case WM_PAINT: {
			PAINTSTRUCT paint;
			HDC dc = BeginPaint(window, &paint);
			BitBlt(dc, 0, 0, h->width, h->height, h->dc, 0, 0, SRCCOPY);
			EndPaint(window, &paint);
			return 0;
		}
	}
	return DefWindowProcW(window, message, wparam, lparam);
}

static int zp_create_window(zp_host *h, const char *title) {
	HINSTANCE instance = GetModuleHandleW(nullptr);
	WNDCLASSEXW cls{};
	cls.cbSize = sizeof(cls);
	cls.lpfnWndProc = zp_window_proc;
	cls.hInstance = instance;
	cls.hCursor = LoadCursor(nullptr, IDC_ARROW);
	cls.lpszClassName = L"ZedVNativeWindow";
	if (!RegisterClassExW(&cls) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) {
		return zp_fail(h, "Cannot register the native window class");
	}
	zp_window_host = h;
	h->window = CreateWindowExW(0, cls.lpszClassName, L"Zed V", WS_OVERLAPPEDWINDOW | WS_VISIBLE,
		CW_USEDEFAULT, CW_USEDEFAULT, h->width, h->height, nullptr, nullptr, instance, nullptr);
	if (!h->window) return zp_fail(h, "Cannot create the native window");
	zp_title(h, title);
	ShowWindow(h->window, SW_SHOW);
	UpdateWindow(h->window);
	return 1;
}

extern "C" void zp_event_clear(zp_event *event) {
	if (event) {
		std::free(event->text);
		std::memset(event, 0, sizeof(*event));
	}
}

extern "C" int zp_poll(void *ptr, int wait_ms, zp_event *out) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!out) return -1;
	std::memset(out, 0, sizeof(*out));
	if (!h) {
		zp_fail(nullptr, "native window has been released");
		return -1;
	}
	if (!h->pending_text.empty()) {
		out->kind = ZP_CLIPBOARD;
		out->clipboard_reply = 1;
		out->text_len = h->pending_text.size();
		out->text = (char *)std::malloc(out->text_len + 1);
		if (!out->text) {
			out->text_len = 0;
			return -1;
		}
		std::memcpy(out->text, h->pending_text.c_str(), out->text_len + 1);
		h->pending_text.clear();
		return 1;
	}
	if (h->headless) return 0;
	if (!h->window) {
		out->kind = ZP_CLOSE;
		return 1;
	}
	DWORD deadline = GetTickCount() + (wait_ms < 0 ? 0 : (DWORD)wait_ms);
	for (;;) {
		MSG message;
		while (PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) {
			TranslateMessage(&message);
			DispatchMessageW(&message);
			if (h->pending_event.kind) {
				*out = h->pending_event;
				std::memset(&h->pending_event, 0, sizeof(h->pending_event));
				return 1;
			}
		}
		if (wait_ms == 0 || (int)(deadline - GetTickCount()) <= 0) return 0;
		MsgWaitForMultipleObjects(0, nullptr, FALSE, 10, QS_ALLINPUT);
	}
}

extern "C" const char *zp_error(void *ptr) {
	zp_host *h = static_cast<zp_host *>(ptr);
	return h ? h->error.c_str() : zp_open_error;
}

extern "C" void zp_close(void *ptr) {
	zp_host *h = static_cast<zp_host *>(ptr);
	if (!h) return;
	zp_release_target(h);
	for (int index = 0; index < 4; index++) h->formats[index].Reset();
	h->dwrite.Reset();
	h->d2d_factory.Reset();
	if (h->window) {
		if (zp_window_host == h) zp_window_host = nullptr;
		DestroyWindow(h->window);
		h->window = nullptr;
	}
	if (h->com_initialized) CoUninitialize();
	zp_event_clear(&h->pending_event);
	delete h;
}

extern "C" void *zp_open(const char *title, int width, int height, int headless) {
	zp_host *h = new (std::nothrow) zp_host();
	if (!h) {
		zp_fail(nullptr, "Cannot allocate native window owner");
		return nullptr;
	}
	if (!zp_dimensions(width, height)) {
		zp_fail(h, "Window dimensions exceed native surface limits");
		goto fail;
	}
	h->width = width;
	h->height = height;
	h->headless = headless != 0;
	{
		HRESULT result = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
		if (SUCCEEDED(result)) {
			h->com_initialized = true;
		} else if (result != RPC_E_CHANGED_MODE) {
			zp_fail(h, "Cannot initialize COM");
			goto fail;
		}
	}
	{
		HRESULT result = D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, __uuidof(ID2D1Factory),
			nullptr, (void **)h->d2d_factory.GetAddressOf());
		if (FAILED(result) || !h->d2d_factory) {
			zp_fail(h, "Cannot create the Direct2D factory");
			goto fail;
		}
	}
	{
		HRESULT result = DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory),
			reinterpret_cast<IUnknown **>(h->dwrite.GetAddressOf()));
		if (FAILED(result) || !h->dwrite) {
			zp_fail(h, "Cannot create the DirectWrite factory");
			goto fail;
		}
	}
	for (int style = 0; style < 4; style++) {
		HRESULT result = h->dwrite->CreateTextFormat(L"Consolas", nullptr,
			style & 1 ? DWRITE_FONT_WEIGHT_BOLD : DWRITE_FONT_WEIGHT_NORMAL,
			style & 2 ? DWRITE_FONT_STYLE_ITALIC : DWRITE_FONT_STYLE_NORMAL,
			DWRITE_FONT_STRETCH_NORMAL, 14.0f, L"en-us", h->formats[style].GetAddressOf());
		if (FAILED(result) || !h->formats[style]) {
			zp_fail(h, "Cannot create the native text format");
			goto fail;
		}
		h->formats[style]->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
		h->formats[style]->SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_NEAR);
		h->formats[style]->SetTextAlignment(DWRITE_TEXT_ALIGNMENT_LEADING);
	}
	if (!zp_create_target(h)) goto fail;
	if (!h->headless) {
		if (!zp_create_window(h, title ? title : "Zed V")) goto fail;
	}
	return h;
fail:
	std::snprintf(zp_open_error, sizeof(zp_open_error), "%s", h->error.empty() ? "Native initialization failed" : h->error.c_str());
	zp_close(h);
	return nullptr;
}
