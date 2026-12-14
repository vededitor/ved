// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_V_PROTOCOL_FIXTURE_H
#define ZED_V_PROTOCOL_FIXTURE_H
#include <stdlib.h>
#include <sys/socket.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
static int zsp_pair(int *fds) {
#ifdef __linux__
    return socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0, fds);
#else
    return socketpair(AF_UNIX, SOCK_DGRAM, 0, fds);
#endif
}
static int zsp_temp(void) {
    char path[] = "/tmp/zed-protocol-XXXXXX";
    int fd = mkstemp(path);
    if (fd < 0) return -errno;
    unlink(path);
    return fd;
}
static int zsp_flags(int fd) { return fcntl(fd, F_GETFD); }
static int zsp_count(void) {
    int count = 0;
    for (int i = 0; i < 256; i++) if (fcntl(i, F_GETFD) >= 0) ++count;
    return count;
}
#endif
