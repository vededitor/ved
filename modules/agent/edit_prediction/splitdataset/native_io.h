#ifndef ZED_SPLIT_DATASET_IO_H
#define ZED_SPLIT_DATASET_IO_H
#include <stdio.h>
#include <stddef.h>
static void *zed_split_open(const char *path, int writing) {
    return fopen(path, writing ? "wb" : "rb");
}
static void *zed_split_stdin(void) { return stdin; }
static int zed_split_read(void *stream, unsigned char *bytes, int capacity) {
    size_t count = fread(bytes, 1, (size_t)capacity, (FILE *)stream);
    return ferror((FILE *)stream) ? -1 : (int)count;
}
static int zed_split_write(void *stream, const unsigned char *bytes, int length) {
    return fwrite(bytes, 1, (size_t)length, (FILE *)stream) == (size_t)length ? 0 : -1;
}
static int zed_split_flush(void *stream) { return fflush((FILE *)stream); }
static void zed_split_close(void *stream) { if (stream) fclose((FILE *)stream); }
#endif
