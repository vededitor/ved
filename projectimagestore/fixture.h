#ifndef PROJECTIMAGESTORE_FIXTURE_H
#define PROJECTIMAGESTORE_FIXTURE_H
static int pi_values[100];
static void pi_reset(void) { for(int i=0;i<100;i++) pi_values[i]=0; pi_values[0]=1; pi_values[11]=12; }
static int pi_get(int n) { return pi_values[n]; }
static void pi_set(int n,int value) { pi_values[n]=value; }
static void pi_inc(int n) { pi_values[n]++; }
#endif
