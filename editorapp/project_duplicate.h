// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef ZED_V_PROJECT_DUPLICATE_H
#define ZED_V_PROJECT_DUPLICATE_H

#include "project_rename.h"
#include <dirent.h>
#include <limits.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int zed_v_open_copy_directory(int parent, const char *name) {
    return openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
}

static int zed_v_copy_bytes(int source, int destination) {
    char buffer[64 * 1024];
    for (;;) {
        ssize_t size = read(source, buffer, sizeof(buffer));
        if (size == 0) return 0;
        if (size < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        for (ssize_t offset = 0; offset < size;) {
            ssize_t count = write(destination, buffer + offset, size - offset);
            if (count < 0 && errno == EINTR) continue;
            if (count <= 0) {
                if (count == 0) errno = EIO;
                return -1;
            }
            offset += count;
        }
    }
}

static int zed_v_copy_regular_file(int source_parent, const char *source,
                                  int destination_parent, const char *destination) {
    int input = openat(source_parent, source, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    if (input < 0) return -1;
    struct stat metadata;
    int result = fstat(input, &metadata);
    if (result == 0 && !S_ISREG(metadata.st_mode)) {
        errno = EINVAL;
        result = -1;
    }
    if (result == 0) {
        int output = openat(destination_parent, destination, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
        if (output < 0) {
            result = -1;
        } else {
            result = zed_v_copy_bytes(input, output);
            if (result == 0) result = fchmod(output, metadata.st_mode & 0777);
            int saved = errno;
            if (close(output) != 0 && result == 0) {
                saved = errno;
                result = -1;
            }
            errno = saved;
        }
    }
    int saved = errno;
    close(input);
    errno = saved;
    return result;
}

static int zed_v_copy_project_item(int source_parent, const char *source,
                                   int destination_parent, const char *destination,
                                   const struct stat *stage);

static int zed_v_is_copy_stage_name(const char *name) {
    static const char prefix[] = ".zed-v-copy-";
    static const char digits[] = "0123456789";
    if (strncmp(name, prefix, sizeof(prefix) - 1) != 0) return 0;
    const char *pid = name + sizeof(prefix) - 1;
    const char *separator = pid + strspn(pid, digits);
    return separator != pid && *separator == '-' && separator[1] &&
           separator[1 + strspn(separator + 1, digits)] == '\0';
}

static int zed_v_copy_project_directory(int source_parent, const char *source,
                                        int destination_parent, const char *destination, mode_t mode,
                                        const struct stat *stage) {
    int input = zed_v_open_copy_directory(source_parent, source);
    if (input < 0) return -1;
    DIR *directory = fdopendir(input);
    if (!directory) {
        int saved = errno;
        close(input);
        errno = saved;
        return -1;
    }
    int result = mkdirat(destination_parent, destination, 0700);
    if (result == 0) {
        int output = zed_v_open_copy_directory(destination_parent, destination);
        if (output < 0) {
            result = -1;
        } else {
            while (result == 0) {
                errno = 0;
                struct dirent *entry = readdir(directory);
                if (!entry) {
                    if (errno != 0) result = -1;
                    break;
                }
                const char *name = entry->d_name;
                if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) continue;
                if (zed_v_is_copy_stage_name(name)) continue;
                result = zed_v_copy_project_item(input, name, output, name, stage);
            }
            if (result == 0) result = fchmod(output, mode & 0777);
            int saved = errno;
            close(output);
            errno = saved;
        }
    }
    int saved = errno;
    closedir(directory);
    errno = saved;
    return result;
}

static int zed_v_copy_project_item(int source_parent, const char *source,
                                   int destination_parent, const char *destination,
                                   const struct stat *stage) {
    struct stat metadata;
    if (fstatat(source_parent, source, &metadata, AT_SYMLINK_NOFOLLOW) != 0) return -1;
    // A directory can move during a copy. Never recurse into this job's stage.
    if (metadata.st_dev == stage->st_dev && metadata.st_ino == stage->st_ino) return 0;
    if (S_ISREG(metadata.st_mode)) {
        return zed_v_copy_regular_file(source_parent, source, destination_parent, destination);
    }
    if (S_ISDIR(metadata.st_mode)) {
        return zed_v_copy_project_directory(source_parent, source, destination_parent, destination,
                                             metadata.st_mode, stage);
    }
    if (S_ISLNK(metadata.st_mode)) {
        char link[PATH_MAX + 1];
        ssize_t size = readlinkat(source_parent, source, link, sizeof(link) - 1);
        if (size < 0) return -1;
        if ((size_t)size == sizeof(link) - 1) {
            errno = ENAMETOOLONG;
            return -1;
        }
        link[size] = '\0';
        return symlinkat(link, destination_parent, destination);
    }
    errno = ENOTSUP;
    return -1;
}

// This only visits entries beneath the operation's private staging folder.
static void zed_v_remove_copy_stage_item(int parent, const char *name) {
    struct stat metadata;
    if (fstatat(parent, name, &metadata, AT_SYMLINK_NOFOLLOW) != 0) return;
    if (!S_ISDIR(metadata.st_mode)) {
        unlinkat(parent, name, 0);
        return;
    }
    if (fchmodat(parent, name, 0700, 0) != 0) return;
    int fd = zed_v_open_copy_directory(parent, name);
    if (fd < 0) return;
    DIR *directory = fdopendir(fd);
    if (!directory) {
        close(fd);
        return;
    }
    struct dirent *entry;
    while ((entry = readdir(directory)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
        zed_v_remove_copy_stage_item(fd, entry->d_name);
    }
    closedir(directory);
    unlinkat(parent, name, AT_REMOVEDIR);
}

static int zed_v_open_duplicate_stage(int parent, char *stage, size_t capacity) {
    for (unsigned int number = 0;; ++number) {
        snprintf(stage, capacity, ".zed-v-copy-%ld-%u", (long)getpid(), number);
        if (mkdirat(parent, stage, 0700) == 0) break;
        if (errno != EEXIST) return -1;
    }
    int staging = zed_v_open_copy_directory(parent, stage);
    if (staging < 0) {
        int saved = errno;
        unlinkat(parent, stage, AT_REMOVEDIR);
        errno = saved;
    }
    return staging;
}

typedef struct {
    pthread_t thread;
    atomic_int ready;
    int source_parent;
    int parent;
    int folder;
    int keep_original_name;
    int stem_size;
    int error;
    int joined;
    uint64_t device;
    uint64_t inode;
    char *source;
    char *reserved;
    char *destination;
} ZedVProjectDuplicate;

static int zed_v_duplicate_name_reserved(const char *reserved, const char *name) {
    for (const char *item = reserved; *item; item += strlen(item) + 1) {
        if (strcmp(item, name) == 0) return 1;
    }
    return 0;
}

static int zed_v_project_copy_parent_check(int parent, const struct stat *source) {
    int directory = fcntl(parent, F_DUPFD_CLOEXEC, 0);
    if (directory < 0) return errno;
    int error = 0;
    for (;;) {
        struct stat child, ancestor;
        if (fstat(directory, &child) != 0) { error = errno; break; }
        if (child.st_dev == source->st_dev && child.st_ino == source->st_ino) { error = EINVAL; break; }
        int next = zed_v_open_copy_directory(directory, "..");
        if (next < 0) { error = errno; break; }
        close(directory);
        directory = next;
        if (fstat(directory, &ancestor) != 0) { error = errno; break; }
        if (ancestor.st_dev == child.st_dev && ancestor.st_ino == child.st_ino) break;
    }
    close(directory);
    return error;
}

static int zed_v_project_copy_source_check(const ZedVProjectDuplicate *job) {
    struct stat source;
    if (fstatat(job->source_parent, job->source, &source, AT_SYMLINK_NOFOLLOW) != 0) return errno;
    if (job->inode && (job->device != (uint64_t)source.st_dev || job->inode != (uint64_t)source.st_ino)) {
        return ESTALE;
    }
    if (job->folder) {
        if (!S_ISDIR(source.st_mode)) return ENOTDIR;
        return job->keep_original_name ? zed_v_project_copy_parent_check(job->parent, &source) : 0;
    }
    return (S_ISREG(source.st_mode) || S_ISLNK(source.st_mode)) ? 0 : EINVAL;
}

static void *zed_v_run_project_duplicate(void *argument) {
    ZedVProjectDuplicate *job = argument;
    const char *extension = job->source + job->stem_size;
    size_t capacity = strlen(job->source) + 32;
    char stage[64];
    int staging = -1;
    job->error = zed_v_project_copy_source_check(job);
    for (unsigned int number = 0; !job->error; ++number) {
        if (job->keep_original_name && number == 0) {
            snprintf(job->destination, capacity, "%s", job->source);
        } else if (number == (unsigned int)job->keep_original_name) {
            snprintf(job->destination, capacity, "%.*s copy%s", job->stem_size, job->source, extension);
        } else {
            snprintf(job->destination, capacity, "%.*s copy %u%s", job->stem_size, job->source,
                     number - job->keep_original_name, extension);
        }
        if (zed_v_duplicate_name_reserved(job->reserved, job->destination)) continue;
        struct stat metadata;
        if (fstatat(job->parent, job->destination, &metadata, AT_SYMLINK_NOFOLLOW) == 0) continue;
        if (errno != ENOENT) {
            job->error = errno;
            break;
        }
        if (staging < 0) {
            staging = zed_v_open_duplicate_stage(job->parent, stage, sizeof(stage));
            struct stat identity;
            if (staging < 0 || fstat(staging, &identity) != 0 ||
                zed_v_copy_project_item(job->source_parent, job->source, staging, "entry", &identity) != 0) {
                job->error = errno;
                break;
            }
        }
        // Another worker may have published this name during the copy.
        // Keep the staged entry and retry only the exclusive rename.
        if (zed_v_rename_project_entry(staging, "entry", job->parent, job->destination, job->folder) == 0) break;
        if (errno == EEXIST || errno == ENOTEMPTY) continue;
        job->error = errno;
        break;
    }
    if (staging >= 0) {
        if (job->error) zed_v_remove_copy_stage_item(staging, "entry");
        close(staging);
        unlinkat(job->parent, stage, AT_REMOVEDIR);
    }
    atomic_store_explicit(&job->ready, 1, memory_order_release);
    return NULL;
}

static ZedVProjectDuplicate *zed_v_start_project_duplicate(int source_parent, int parent, const char *source,
                                                          int stem_size, int folder, int keep_original_name,
                                                          uint64_t device, uint64_t inode,
                                                          const char *reserved, int reserved_size) {
    ZedVProjectDuplicate *job = calloc(1, sizeof(*job));
    if (!job) return NULL;
    job->parent = fcntl(parent, F_DUPFD_CLOEXEC, 0);
    if (job->parent < 0) {
        int error = errno;
        free(job);
        errno = error;
        return NULL;
    }
    job->source_parent = fcntl(source_parent, F_DUPFD_CLOEXEC, 0);
    if (job->source_parent < 0) {
        int error = errno;
        close(job->parent);
        free(job);
        errno = error;
        return NULL;
    }
    job->folder = folder;
    job->keep_original_name = keep_original_name;
    job->device = device;
    job->inode = inode;
    job->stem_size = stem_size;
    job->source = strdup(source);
    job->reserved = malloc((size_t)reserved_size + 1);
    job->destination = malloc(strlen(source) + 32);
    int error = ENOMEM;
    if (job->source && job->reserved && job->destination) {
        memcpy(job->reserved, reserved, (size_t)reserved_size);
        job->reserved[reserved_size] = '\0';
        atomic_init(&job->ready, 0);
        error = pthread_create(&job->thread, NULL, zed_v_run_project_duplicate, job);
        if (error == 0) return job;
    }
    close(job->parent);
    close(job->source_parent);
    free(job->source);
    free(job->reserved);
    free(job->destination);
    free(job);
    errno = error;
    return NULL;
}

static int zed_v_project_duplicate_ready(const ZedVProjectDuplicate *job) {
    return atomic_load_explicit(&job->ready, memory_order_acquire);
}

static const char *zed_v_project_duplicate_result(const ZedVProjectDuplicate *job, int *error) {
    *error = job->error;
    return job->destination;
}

static char *zed_v_project_duplicate_parent_path(const ZedVProjectDuplicate *job, const char *original) {
    struct stat parent, candidate;
    if (fstat(job->parent, &parent) != 0) return NULL;
    // Keep the workspace's spelling of the path if it still names this directory.
    if (lstat(original, &candidate) == 0 &&
        candidate.st_dev == parent.st_dev && candidate.st_ino == parent.st_ino) {
        return strdup(original);
    }
    char path[PATH_MAX + 1];
#ifdef __APPLE__
    if (fcntl(job->parent, F_GETPATH, path) != 0) return NULL;
#else
    char descriptor[64];
    snprintf(descriptor, sizeof(descriptor), "/proc/self/fd/%d", job->parent);
    ssize_t length = readlink(descriptor, path, sizeof(path) - 1);
    if (length < 0) return NULL;
    if (length == sizeof(path) - 1) {
        errno = ENAMETOOLONG;
        return NULL;
    }
    path[length] = '\0';
#endif
    if (path[0] == '/' && lstat(path, &candidate) == 0 &&
        candidate.st_dev == parent.st_dev && candidate.st_ino == parent.st_ino) {
        return strdup(path);
    }
    errno = ENOENT;
    return NULL;
}

static void zed_v_wait_project_duplicate(ZedVProjectDuplicate *job) {
    if (!job->joined) {
        pthread_join(job->thread, NULL);
        job->joined = 1;
    }
}

static void zed_v_free_project_duplicate(ZedVProjectDuplicate *job) {
    zed_v_wait_project_duplicate(job);
    close(job->parent);
    close(job->source_parent);
    free(job->source);
    free(job->reserved);
    free(job->destination);
    free(job);
}
#endif
