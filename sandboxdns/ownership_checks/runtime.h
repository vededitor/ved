#ifndef SANDBOXDNS_TEST_RUNTIME_H
#define SANDBOXDNS_TEST_RUNTIME_H
#include <stdint.h>
#include <string.h>
static int dns_values[64][32];
static unsigned char dns_input[64][32768];
static unsigned char dns_output[64][32768];
static int dns_released[512];
static void dns_reset(int id) { memset(dns_values[id],0,sizeof(dns_values[id])); memset(dns_input[id],0,sizeof(dns_input[id])); memset(dns_output[id],0,sizeof(dns_output[id])); }
static void dns_set(int id,int key,int value) { dns_values[id][key]=value; }
static int dns_get(int id,int key) { return dns_values[id][key]; }
static int dns_increment(int id,int key) { return ++dns_values[id][key]; }
static void dns_put_input(int id,int index,int value) { dns_input[id][index]=(unsigned char)value; }
static int dns_get_input(int id,int index) { return dns_input[id][index]; }
static void dns_put_output(int id,int index,int value) { dns_output[id][index]=(unsigned char)value; }
static int dns_get_output(int id,int index) { return dns_output[id][index]; }
static void dns_release(int id) { dns_released[id]++; }
static int dns_release_count(int id) { return dns_released[id]; }
#endif
