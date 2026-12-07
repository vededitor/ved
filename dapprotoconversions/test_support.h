#ifndef ZED_DAP_CONVERSION_TEST_SUPPORT
#define ZED_DAP_CONVERSION_TEST_SUPPORT
static int zed_dap_conversion_sequence;
static void zed_dap_conversion_reset(void) { zed_dap_conversion_sequence = 0; }
static int zed_dap_conversion_next(void) { return zed_dap_conversion_sequence++; }
#endif
