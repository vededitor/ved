#ifndef AGENT_DIFF_FIXTURE_H
#define AGENT_DIFF_FIXTURE_H
/* Native counters belong only to the independent adapter fixtures. */
static int ad_releases=0, ad_opened=0, ad_polls=0, ad_count=0;
static int ad_kinds[512]; static unsigned long long ad_targets[512],ad_buffers[512];
static void ad_reset(void){ad_releases=ad_opened=ad_polls=ad_count=0;}
static void ad_release(void){ad_releases++;}
static int ad_release_count(void){return ad_releases;}
static void ad_op(int kind,unsigned long long target,unsigned long long buffer){ad_kinds[ad_count]=kind;ad_targets[ad_count]=target;ad_buffers[ad_count]=buffer;ad_count++;}
static int ad_operations(void){return ad_count;}
static int ad_kind(int at){return ad_kinds[at];}
static unsigned long long ad_target(int at){return ad_targets[at];}
static unsigned long long ad_buffer(int at){return ad_buffers[at];}
static void ad_open(int id){ad_opened=id;}
static int ad_opened_path(void){return ad_opened;}
static int ad_poll(void){return ad_polls++;}
#endif
