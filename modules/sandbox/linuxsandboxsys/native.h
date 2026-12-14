// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_LINUX_SANDBOX_SYS_H
#define ZED_LINUX_SANDBOX_SYS_H
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

static int zss_poll(int fd, short events) {
    struct pollfd p = { .fd = fd, .events = events };
    return poll(&p, 1, 250);
}

static int zss_getopt(int fd, int level, int name, int *value) {
    socklen_t len = sizeof(*value);
    return getsockopt(fd, level, name, value, &len);
}

static int zss_setopt(int fd, int level, int name, int value) {
    return setsockopt(fd, level, name, &value, sizeof(value));
}

static int zss_socket(int domain, int kind, int protocol) {
#ifdef SOCK_CLOEXEC
    return socket(domain, kind | SOCK_CLOEXEC, protocol);
#else
    int fd = socket(domain, kind, protocol);
    if (fd >= 0 && fcntl(fd, F_SETFD, FD_CLOEXEC) < 0) {
        int saved = errno;
        close(fd);
        errno = saved;
        return -1;
    }
    return fd;
#endif
}

#ifdef __linux__
#include <sys/mount.h>
#include <sys/prctl.h>
#include <sys/syscall.h>

static int zss_mount(const char *source, const char *target, const char *fs,
                     unsigned long flags, const char *data) {
    return mount(source, target, fs, flags, data);
}

static int zss_setattr(const char *target, uint64_t attributes, int recursive) {
    struct { uint64_t attr_set, attr_clr, propagation, userns_fd; } attr = { attributes, 0, 0, 0 };
    return syscall(442, AT_FDCWD, target, recursive ? 0x8000 : 0, &attr, sizeof(attr));
}

static int zss_pidfd_open(int pid) { return syscall(434, pid, 0); }
static int zss_pidfd_getfd(int pidfd, int fd) { return syscall(438, pidfd, fd, 0); }
static int zss_pdeathsig(void) { return prctl(PR_SET_PDEATHSIG, SIGKILL, 0, 0, 0); }
#else
static int zss_mount(const char *source, const char *target, const char *fs,
                     unsigned long flags, const char *data) { errno = ENOSYS; return -1; }
static int zss_setattr(const char *target, uint64_t attributes, int recursive) { errno = ENOSYS; return -1; }
static int zss_pidfd_open(int pid) { errno = ENOSYS; return -1; }
static int zss_pidfd_getfd(int pidfd, int fd) { errno = ENOSYS; return -1; }
static int zss_pdeathsig(void) { errno = ENOSYS; return -1; }
#endif
#endif
