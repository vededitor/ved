#ifndef ZED_V_EDITOR_PERSISTENCE_SQLITE_TEST_ABI_H
#define ZED_V_EDITOR_PERSISTENCE_SQLITE_TEST_ABI_H
/* SQLite's public allocation counter checks real connection destruction. */
long long sqlite3_memory_used(void);
#endif
