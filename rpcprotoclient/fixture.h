#ifndef VED_RPC_FIXTURE_H
#define VED_RPC_FIXTURE_H
#include <stdint.h>
static int rpc_sent,rpc_errors,rpc_ends,rpc_steps,rpc_failure,rpc_releases;
static uint32_t rpc_response_id;
static void rpc_reset(void){rpc_sent=rpc_errors=rpc_ends=rpc_steps=rpc_failure=rpc_releases=0;rpc_response_id=0;}
static void rpc_send(int error,int end,uint32_t id){rpc_sent++;rpc_errors+=error;rpc_ends+=end;rpc_response_id=id;}
static void rpc_fail(int value){rpc_failure=value;}
static int rpc_failed(void){return rpc_failure;}
static int rpc_step(void){return rpc_steps++;}
static int rpc_sent_count(void){return rpc_sent;}
static int rpc_error_count(void){return rpc_errors;}
static int rpc_end_count(void){return rpc_ends;}
static uint32_t rpc_response(void){return rpc_response_id;}
static void rpc_release(uint64_t id){(void)id;rpc_releases++;}
static int rpc_release_count(void){return rpc_releases;}
#endif
