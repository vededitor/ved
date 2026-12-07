// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_V_DISK_STAMP_H
#define ZED_V_DISK_STAMP_H
#include <errno.h>
#include <stdint.h>
#include <sys/stat.h>

typedef struct zed_v_disk_stamp {
    uint64_t device, inode, size;
    int64_t modified_sec, modified_nsec, changed_sec, changed_nsec;
    uint32_t mode;
} zed_v_disk_stamp;

static int zed_v_read_stamp(const char *path, int fd, zed_v_disk_stamp *out) {
    struct stat info;
    if ((fd < 0 ? lstat(path, &info) : fstat(fd, &info)) != 0) return errno;
    out->device = info.st_dev;
    out->inode = info.st_ino;
    out->size = info.st_size;
    out->mode = info.st_mode;
#ifdef __APPLE__
    out->modified_sec = info.st_mtimespec.tv_sec;
    out->modified_nsec = info.st_mtimespec.tv_nsec;
    out->changed_sec = info.st_ctimespec.tv_sec;
    out->changed_nsec = info.st_ctimespec.tv_nsec;
#else
    out->modified_sec = info.st_mtim.tv_sec;
    out->modified_nsec = info.st_mtim.tv_nsec;
    out->changed_sec = info.st_ctim.tv_sec;
    out->changed_nsec = info.st_ctim.tv_nsec;
#endif
    return 0;
}
#endif
