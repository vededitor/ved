#ifndef ZED_V_CANONICAL_PATH_NATIVE_H
#define ZED_V_CANONICAL_PATH_NATIVE_H
#include <stdint.h>
#include <errno.h>
#if defined(__linux__)
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#ifndef O_PATH
#define O_PATH 010000000
#endif
#ifndef O_CLOEXEC
#define O_CLOEXEC 02000000
#endif
#ifndef O_NOFOLLOW
#define O_NOFOLLOW 0400000
#endif
#ifndef F_DUPFD_CLOEXEC
#define F_DUPFD_CLOEXEC 1030
#endif
#endif

static int zed_canonical_errno(void) { return errno; }

/* Narrow platform bindings only; path verification and ownership live in V. */
static int zed_canonical_open(const char *path, int nofollow) {
#if defined(__linux__)
    return open(path, O_PATH | O_CLOEXEC | (nofollow ? O_NOFOLLOW : 0));
#else
    (void)path; (void)nofollow; errno = ENOSYS; return -1;
#endif
}
static int zed_canonical_identity(int fd, uint64_t *device, uint64_t *inode, int *is_link) {
#if defined(__linux__)
    struct stat result;
    if (fstat(fd, &result) != 0) return -1;
    *device = (uint64_t)result.st_dev;
    *inode = (uint64_t)result.st_ino;
    *is_link = (result.st_mode & S_IFMT) == S_IFLNK;
    return 0;
#else
    (void)fd; (void)device; (void)inode; (void)is_link; errno = ENOSYS; return -1;
#endif
}
static int zed_canonical_duplicate(int fd) {
#if defined(__linux__)
    return fcntl(fd, F_DUPFD_CLOEXEC, 0);
#else
    (void)fd; errno = ENOSYS; return -1;
#endif
}
static void zed_canonical_close(int fd) {
#if defined(__linux__)
    (void)close(fd);
#else
    (void)fd;
#endif
}
static int zed_canonical_descriptor_flags(int fd) {
#if defined(__linux__)
    return fcntl(fd, F_GETFD);
#else
    (void)fd; errno = ENOSYS; return -1;
#endif
}
#endif
