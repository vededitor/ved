// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_V_SANDBOX_PACKET_H
#define ZED_V_SANDBOX_PACKET_H
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>
#ifdef __linux__
#include <sys/syscall.h>
#include <linux/memfd.h>
#endif

// Keep platform-specific ancillary-data macros and alignment in C.
union zsp_control {
    struct cmsghdr alignment;
    unsigned char bytes[CMSG_SPACE(8 * sizeof(int))];
};

static int zsp_send(int fd, const unsigned char *bytes, int len, const int *fds, int count) {
    if (count < 0 || count > 8) return -EINVAL;
    struct iovec vec = {(void *)bytes, (size_t)len};
    struct msghdr msg = {0};
    msg.msg_iov = &vec;
    msg.msg_iovlen = 1;
    union zsp_control control = {0};
    if (count) {
        msg.msg_control = control.bytes;
        msg.msg_controllen = CMSG_SPACE(count * sizeof(int));
        struct cmsghdr *c = CMSG_FIRSTHDR(&msg);
        c->cmsg_level = SOL_SOCKET;
        c->cmsg_type = SCM_RIGHTS;
        c->cmsg_len = CMSG_LEN(count * sizeof(int));
        memcpy(CMSG_DATA(c), fds, count * sizeof(int));
    }
    ssize_t n = sendmsg(fd, &msg, MSG_NOSIGNAL);
    if (n < 0) return -errno;
    return n == len ? 0 : -EIO;
}

static int zsp_receive(int fd, unsigned char *bytes, int cap, int *fds, int *count, int *truncated) {
    struct iovec vec = {bytes, (size_t)cap};
    union zsp_control control = {0};
    struct msghdr msg = {0};
    msg.msg_iov = &vec;
    msg.msg_iovlen = 1;
    msg.msg_control = control.bytes;
    msg.msg_controllen = sizeof(control.bytes);
#ifdef __linux__
    ssize_t n = recvmsg(fd, &msg, MSG_CMSG_CLOEXEC);
#else
    ssize_t n = recvmsg(fd, &msg, 0);
#endif
    if (n < 0) return -errno;
    *truncated = msg.msg_flags & (MSG_TRUNC | MSG_CTRUNC);
    *count = 0;
    int failure = 0;
    for (struct cmsghdr *c = CMSG_FIRSTHDR(&msg); c; c = CMSG_NXTHDR(&msg, c)) {
        if (c->cmsg_level != SOL_SOCKET || c->cmsg_type != SCM_RIGHTS) continue;
        for (size_t i = 0; CMSG_LEN((i + 1) * sizeof(int)) <= c->cmsg_len; ++i) {
            int received;
            memcpy(&received, (unsigned char *)CMSG_DATA(c) + i * sizeof(int), sizeof(int));
            if (*count == 8) {
                *truncated = 1;
                close(received);
                continue;
            }
#ifndef __linux__
            if (fcntl(received, F_SETFD, FD_CLOEXEC) < 0) failure = errno;
#endif
            fds[(*count)++] = received;
        }
    }
    // Even on an error the V caller takes ownership of all installed fds.
    return failure ? -failure : (int)n;
}

static int zsp_memfd(void) {
#ifdef __linux__
    int fd = syscall(SYS_memfd_create, "zed-sandbox-message", MFD_CLOEXEC);
    return fd < 0 ? -errno : fd;
#else
    return -ENOSYS;
#endif
}

static int zsp_write_body(int fd, const unsigned char *bytes, int len) {
    while (len > 0) {
        ssize_t n = write(fd, bytes, len);
        if (n < 0 && errno == EINTR) continue;
        if (n < 0) return -errno;
        if (!n) return -EIO;
        bytes += n;
        len -= n;
    }
    return lseek(fd, 0, SEEK_SET) < 0 ? -errno : 0;
}

static int zsp_read_body(int fd, unsigned char *bytes, int cap) {
    int used = 0;
    while (used < cap) {
        ssize_t n = read(fd, bytes + used, cap - used);
        if (n < 0 && errno == EINTR) continue;
        if (n < 0) return -errno;
        if (!n) break;
        used += n;
    }
    return used;
}
#endif
