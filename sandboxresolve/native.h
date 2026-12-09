#ifndef ZED_V_SANDBOX_RESOLVE_NATIVE_H
#define ZED_V_SANDBOX_RESOLVE_NATIVE_H
#include <sys/stat.h>
#include <sys/vfs.h>
#include <sys/syscall.h>
#include <unistd.h>
#include <fcntl.h>
#include <stdint.h>
#include <errno.h>
/* ABI-only adapters for the untranslated sys module. Policy remains in V. */
static int zsr_errno(void) { return errno; }
static int zsr_open(const char *path, int flags) { return open(path, flags); }
static int zsr_openat(int dir, const char *path, int flags) { return openat(dir, path, flags, 0); }
struct zsr_open_how { uint64_t flags, mode, resolve; };
static int zsr_openat2(int root, const char *path, uint64_t flags, uint64_t resolve) {
    struct zsr_open_how how = {flags, 0, resolve};
    return (int)syscall(437, root, path, &how, sizeof(how));
}
static int zsr_stat(int fd, uint64_t *dev, uint64_t *ino, uint32_t *mode) {
    struct stat value;
    if (fstat(fd, &value) < 0) return -1;
    *dev = (uint64_t)value.st_dev; *ino = (uint64_t)value.st_ino; *mode = (uint32_t)value.st_mode;
    return 0;
}
static int zsr_statfs(int fd, int64_t *kind) {
    struct statfs value;
    if (fstatfs(fd, &value) < 0) return -1;
    *kind = (int64_t)value.f_type;
    return 0;
}
static int zsr_readlinkat(int fd, const char *path, unsigned char *bytes, int len) {
    return (int)readlinkat(fd, path, (char *)bytes, (size_t)len);
}
static int zsr_duplicate(int fd) { return fcntl(fd, F_DUPFD_CLOEXEC, 0); }
static int zsr_close(int fd) { return close(fd); }
#endif
