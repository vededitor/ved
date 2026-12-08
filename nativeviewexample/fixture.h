static unsigned long long nve_next = 0, nve_focus = 0;
static int nve_live = 0, nve_notifications = 0, nve_loads = 0, nve_backgrounds = 0;
static void nve_reset(void) { nve_next = nve_focus = 0; nve_live = nve_notifications = nve_loads = nve_backgrounds = 0; }
static unsigned long long nve_allocate(void) { ++nve_live; return ++nve_next; }
static void nve_release(unsigned long long id) { (void) id; --nve_live; }
static int nve_live_count(void) { return nve_live; }
static void nve_set_focus(unsigned long long id) { nve_focus = id; }
static unsigned long long nve_focused(void) { return nve_focus; }
static void nve_notify(void) { ++nve_notifications; }
static int nve_notifies(void) { return nve_notifications; }
static void nve_load(void) { ++nve_loads; }
static int nve_load_count(void) { return nve_loads; }
static void nve_background(void) { ++nve_backgrounds; }
static int nve_background_count(void) { return nve_backgrounds; }
