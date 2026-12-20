/*
 * walkfarm.c - walkable farms (aoe1-on-browser, a Definitive Edition change).
 *
 * UPatch HD's EMPIRESX.EXE: a unit's footprint goes into the pathing grids (the per-tile blocked counts and bit masks, DAT_007d205c)
 * in 0x4AAA10 and comes out in 0x4AAB20 (virtual methods of the object holder; this = ecx, this+8 = the unit type, thiscall
 * (object, char, int) ret 0xC). They return at once for the Farm (unit id 50), so the Farm never blocks a villager. The unstamp is
 * skipped too: the counts are shared by whatever else stands on a tile, and unstamping what was never stamped would free those.
 * Placement still treats the farm's tiles as taken (that is another check, 0x42A280 and the DAT_007d205c masks of other objects).
 *
 * overrides.txt renames the lifted bodies to sub_XXXXXXXX_lifted (only in this exe: sig=); at another address the host's functions
 * are weak and the lift's own win. AOE1_FARMS_BLOCK=1 (natively) puts the original behaviour back, for comparing.
 */
#include <stdio.h>
#include <stdlib.h>

#include "win32hle.h"

#define FARM_ID 50

__attribute__((weak)) void sub_004AAA10_lifted(void);
__attribute__((weak)) void sub_004AAB20_lifted(void);

static int g_blocks = -1;

static int is_farm(void) {
    if (g_blocks < 0) { const char *e = getenv("AOE1_FARMS_BLOCK"); g_blocks = e && *e == '1'; }
    if (g_blocks) return 0;
    uint32_t obj = g_ecx, type = obj ? MEM32(obj + 8) : 0;
    if (getenv("AOE1_FARM_TRACE")) fprintf(stderr, "[farm] ecx %08x type %08x id %d\n", obj, type, type ? MEM16(type + 0x10) : -1);
    return type && MEM16(type + 0x10) == FARM_ID;
}

__attribute__((weak)) void sub_004AAA10(void) {
    if (!sub_004AAA10_lifted) return;
    if (is_farm()) { g_eax = 0; g_esp += 4 + 12; return; }     /* ret 0xC */
    sub_004AAA10_lifted();
}

__attribute__((weak)) void sub_004AAB20(void) {
    if (!sub_004AAB20_lifted) return;
    if (is_farm()) { g_esp += 4 + 12; return; }
    sub_004AAB20_lifted();
}
