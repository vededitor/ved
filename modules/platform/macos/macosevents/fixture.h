static int macosevents_release_count = 0;
static void macosevents_reset(void) { macosevents_release_count = 0; }
static void macosevents_release(unsigned long long owner) { (void) owner; ++macosevents_release_count; }
static int macosevents_releases(void) { return macosevents_release_count; }
