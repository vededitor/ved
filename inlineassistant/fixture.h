/* Test-only counters; no production service is implemented here. */
#include <stdint.h>
static uint64_t ia_serial;
static int ia_created, ia_released, ia_ops_len, ia_mode, ia_auth_ready, ia_auth_polls, ia_dialog_polls, ia_dialog_choice;
static int ia_ops[4096], ia_enabled[4096], ia_starts, ia_splits, ia_last_error;
static uint64_t ia_targets[4096], ia_assists[4096];
static uint32_t ia_start_rows[256], ia_start_columns[256], ia_end_rows[256], ia_end_columns[256];
static void ia_reset(void) { ia_serial=100; ia_created=ia_released=ia_ops_len=ia_mode=ia_auth_ready=ia_auth_polls=ia_dialog_polls=ia_dialog_choice=ia_starts=ia_splits=ia_last_error=0; }
static uint64_t ia_next(void) { return ++ia_serial; }
static void ia_new_lease(void) { ++ia_created; }
static void ia_release(void) { ++ia_released; }
static int ia_create_count(void) { return ia_created; }
static int ia_release_count(void) { return ia_released; }
static void ia_record(int kind,uint64_t target,uint64_t assist,int enabled) { int n=ia_ops_len++;ia_ops[n]=kind;ia_targets[n]=target;ia_assists[n]=assist;ia_enabled[n]=enabled; }
static int ia_count(int kind) { int n=0;for(int i=0;i<ia_ops_len;i++)n+=ia_ops[i]==kind;return n; }
static uint64_t ia_last_target(int kind) { for(int i=ia_ops_len-1;i>=0;i--)if(ia_ops[i]==kind)return ia_targets[i];return 0; }
static uint64_t ia_last_assist(int kind) { for(int i=ia_ops_len-1;i>=0;i--)if(ia_ops[i]==kind)return ia_assists[i];return UINT64_MAX; }
static void ia_config(int mode,int ready) {ia_mode=mode;ia_auth_ready=ready;}
static int ia_configuration(void) {return ia_mode;}
static void ia_authenticate(void) {if(ia_auth_ready)ia_mode=0;}
static int ia_poll_auth(void) {return ia_auth_polls++>0;}
static int ia_poll_dialog(void) {return ia_dialog_polls++>0;}
static int ia_choice(void) {return ia_dialog_choice;}
static void ia_start(void) {++ia_starts;}
static int ia_start_count(void) {return ia_starts;}
static void ia_split(uint32_t sr,uint32_t sc,uint32_t er,uint32_t ec) {int n=ia_splits++;ia_start_rows[n]=sr;ia_start_columns[n]=sc;ia_end_rows[n]=er;ia_end_columns[n]=ec;}
static int ia_split_count(void) {return ia_splits;}
static uint32_t ia_split_value(int index,int field) {return field==0?ia_start_rows[index]:field==1?ia_start_columns[index]:field==2?ia_end_rows[index]:ia_end_columns[index];}
static void ia_error(void) {ia_last_error=1;}
static int ia_error_seen(void) {return ia_last_error;}
