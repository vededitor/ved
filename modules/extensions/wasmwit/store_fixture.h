#ifndef ZED_V_WASMWIT_STORE_FIXTURE_H
#define ZED_V_WASMWIT_STORE_FIXTURE_H
/* The fixture models the native exclusive Store borrow carried by a future. */
typedef struct WitStoreLease { uint64_t store; } WitStoreLease;
static uint64_t wit_busy_stores[256];
static int wit_store_busy(uint64_t store) {
    for (int i = 0; i < 256; ++i) if (wit_busy_stores[i] == store) return 1;
    return 0;
}
static uint64_t wit_store_job(uint64_t store, int outcome) {
    assert(store != 0 && !wit_store_busy(store));
    for (int i = 0; i < 256; ++i) if (!wit_busy_stores[i]) {
        wit_busy_stores[i] = store;
        uint64_t job = runtime_test_allocate(1, outcome, sizeof(WitStoreLease));
        ((WitStoreLease*)runtime_test_context(job))->store = store;
        return job;
    }
    abort();
}
static void wit_store_job_release(uint64_t job) {
    uint64_t store = ((WitStoreLease*)runtime_test_context(job))->store;
    int found = 0;
    for (int i = 0; i < 256; ++i) if (wit_busy_stores[i] == store) {
        wit_busy_stores[i] = 0;
        found = 1;
        break;
    }
    assert(found);
    runtime_test_release(job);
}
#endif
