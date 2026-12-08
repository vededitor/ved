#ifndef ZED_V_SSH_KERNEL_FIXTURE_H
#define ZED_V_SSH_KERNEL_FIXTURE_H
static int zed_ssh_kernel_releases[256];
static void zed_ssh_kernel_reset(void) { for(int i=0;i<256;++i) zed_ssh_kernel_releases[i]=0; }
static void zed_ssh_kernel_release(unsigned long long id) { if(id<256) zed_ssh_kernel_releases[id]++; }
static int zed_ssh_kernel_count(int id) { return zed_ssh_kernel_releases[id]; }
#endif
