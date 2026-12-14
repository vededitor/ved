#include <stdint.h>
static int agentregistrystore_releases[16];
static void agentregistrystore_reset(void) {
    for (int i = 0; i < 16; ++i) agentregistrystore_releases[i] = 0;
}
static void agentregistrystore_release(uint64_t id) {
    if (id < 16) ++agentregistrystore_releases[id];
}
static int agentregistrystore_release_count(int id) {
    return agentregistrystore_releases[id];
}
