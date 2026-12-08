static int svg_live = 0, svg_reads = 0, svg_selects = 0, svg_system_loads = 0;
static void svg_reset(void) { svg_live = svg_reads = svg_selects = svg_system_loads = 0; }
static unsigned long long svg_create(void) { ++svg_live; return 1; }
static void svg_release(unsigned long long id) { (void)id; --svg_live; }
static int svg_live_count(void) { return svg_live; }
static void svg_read(void) { ++svg_reads; }
static int svg_read_count(void) { return svg_reads; }
static void svg_select(void) { ++svg_selects; }
static int svg_select_count(void) { return svg_selects; }
static void svg_system_load(void) { ++svg_system_loads; }
static int svg_system_load_count(void) { return svg_system_loads; }
