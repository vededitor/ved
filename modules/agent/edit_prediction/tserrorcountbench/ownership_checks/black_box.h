#ifndef ZED_V_TSEC_BLACK_BOX_H
#define ZED_V_TSEC_BLACK_BOX_H
static int tsec_black_box(int value) {
    __asm__ __volatile__("" : "+r" (value) : : "memory");
    return value;
}
#endif
