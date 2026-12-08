#ifndef ZED_V_SANDBOX_RUNTIME_NATIVE_H
#define ZED_V_SANDBOX_RUNTIME_NATIVE_H
#include <sys/socket.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdint.h>
#include <stdatomic.h>
static int lsr_pair(int *fds) { return socketpair(AF_UNIX,SOCK_SEQPACKET|SOCK_CLOEXEC,0,fds); }
static int lsr_duplicate(int fd) { return fcntl(fd,F_DUPFD_CLOEXEC,64); }
static int lsr_shutdown(int fd) { return shutdown(fd,SHUT_WR); }
static int lsr_mkdir(const char *path) { return mkdir(path,0700); }
static uint64_t lsr_temp_id(void) { static _Atomic uint64_t next; return atomic_fetch_add(&next,1); }
#endif
