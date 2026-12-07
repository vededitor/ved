// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_V_PROJECT_RENAME_H
#define ZED_V_PROJECT_RENAME_H

#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#ifdef __APPLE__
#include <stdio.h>
#else
#include <linux/fs.h>
#include <sys/syscall.h>
#include <unistd.h>
#endif

static int zed_v_rename_project_entry(int parent, const char *name, int new_parent, const char *new_name, int folder) {
    struct stat entry;
    if (fstatat(parent, name, &entry, AT_SYMLINK_NOFOLLOW) != 0) return -1;
    if (folder ? !S_ISDIR(entry.st_mode) : !(S_ISREG(entry.st_mode) || S_ISLNK(entry.st_mode))) {
        errno = folder ? ENOTDIR : EINVAL;
        return -1;
    }
#ifdef __APPLE__
    return renameatx_np(parent, name, new_parent, new_name, RENAME_EXCL);
#else
    return (int)syscall(SYS_renameat2, parent, name, new_parent, new_name, RENAME_NOREPLACE);
#endif
}
#endif
