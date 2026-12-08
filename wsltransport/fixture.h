#ifndef ZED_WSL_FIXTURE_H
#define ZED_WSL_FIXTURE_H
static unsigned long long wsl_releases[32];
static unsigned long long wsl_events[128];
static unsigned int wsl_events_length;
static void wsl_fixture_reset(void) { for(int i=0;i<32;i++) wsl_releases[i]=0;wsl_events_length=0; }
static void wsl_fixture_event(unsigned long long id) { if(wsl_events_length<128) wsl_events[wsl_events_length++]=id; }
static void wsl_fixture_release(unsigned long long id) { if(id<32)wsl_releases[id]++;wsl_fixture_event(id); }
static unsigned long long wsl_fixture_count(unsigned long long id) {return id<32?wsl_releases[id]:0;}
static unsigned long long wsl_fixture_event_at(unsigned int i) {return i<wsl_events_length?wsl_events[i]:0;}
#endif
