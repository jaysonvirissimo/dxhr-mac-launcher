// Samples every thread of a game in a scratch engine: x86 instruction pointer and stack.
// Put it in src/ of a scratch clone of the fork, add it to SRC in the Makefile, make app.
// MAC32_GSAMPLE=<out>; starts when <out>.go appears, runs 20 s (MAC32_GSAMPLE_MS).
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <mach/mach_time.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <dlfcn.h>
#include <sys/mman.h>
#define FR 20
#define LOW_END 0xf0000000u	// mac32 keeps the memory below this for the 32-bit program (src/mac32.h)
struct rec { float ms; unsigned thr; unsigned char run, n; uint64_t pc[FR + 1]; };
static struct { uint64_t id; char name[64]; double cpu0, cpu1; } T[512]; static int nt;
static int rd(uint64_t a, void *p, size_t n) { mach_vm_size_t g = 0; return mach_vm_read_overwrite(mach_task_self(), a, n, (mach_vm_address_t)p, &g) == 0 && g == n; }
static int cmp(const void *a, const void *b) { uint64_t x = *(uint64_t *)a, y = *(uint64_t *)b; return x < y ? -1 : x > y; }
static double cpu(thread_t t) { thread_basic_info_data_t b; mach_msg_type_number_t c = THREAD_BASIC_INFO_COUNT; if (thread_info(t, THREAD_BASIC_INFO, (thread_info_t)&b, &c)) return 0; return b.user_time.seconds + b.system_time.seconds + (b.user_time.microseconds + b.system_time.microseconds) / 1e6; }
// Does the frame pointer have 32 bits? The address of the code alone does not tell: system code (OpenGL makes
// some of its own) can lie between LOW_END and 4 GB. There, a 64-bit code segment with a stack above 4 GB is native.
static int narrow(const x86_thread_state64_t *s, unsigned native)
{
	if (s->__rip >> 32) return 0;
	return s->__rip < LOW_END || (s->__cs & 0xffff) != native || !(s->__rsp >> 32) || !(s->__rbp >> 32);
}
static void *go(void *arg)
{
	unsigned short cs; __asm__("movw %%cs, %0" : "=r"(cs));
	const char *out = arg; double dur = getenv("MAC32_GSAMPLE_MS") ? atof(getenv("MAC32_GSAMPLE_MS")) : 20000; char flag[1024]; snprintf(flag, sizeof flag, "%s.go", out);
	while (access(flag, F_OK)) usleep(100000);
	size_t max = 400000, n = 0; struct rec *R = mmap(0, max * sizeof *R, 3, MAP_ANON | MAP_PRIVATE, -1, 0);
	mach_timebase_info_data_t tb; mach_timebase_info(&tb); double k = (double)tb.numer / tb.denom / 1e6;
	thread_act_array_t th = 0; mach_msg_type_number_t nth = 0; int map[1024]; thread_t me = mach_thread_self();
	uint64_t t0 = mach_absolute_time(); unsigned tick = 0; double ms = 0;
	for (; ms < dur && n + 1024 < max; tick++) {
		if (tick % 50 == 0) {
			for (unsigned i = 0; i < nth; i++) mach_port_deallocate(mach_task_self(), th[i]);
			if (th) vm_deallocate(mach_task_self(), (vm_address_t)th, nth * sizeof *th);
			nth = 0; task_threads(mach_task_self(), &th, &nth); if (nth > 1024) nth = 1024;
			for (unsigned i = 0; i < nth; i++) {
				thread_identifier_info_data_t id; mach_msg_type_number_t c = THREAD_IDENTIFIER_INFO_COUNT; map[i] = -1;
				if (th[i] == me || thread_info(th[i], THREAD_IDENTIFIER_INFO, (thread_info_t)&id, &c)) continue;
				int j = 0; while (j < nt && T[j].id != id.thread_id) j++;
				if (j == nt) { if (nt == 512) continue; nt++; T[j].id = id.thread_id; T[j].cpu0 = cpu(th[i]);
					thread_extended_info_data_t x; c = THREAD_EXTENDED_INFO_COUNT; if (!thread_info(th[i], THREAD_EXTENDED_INFO, (thread_info_t)&x, &c)) strlcpy(T[j].name, x.pth_name, 64); }
				T[j].cpu1 = cpu(th[i]); map[i] = j;
			}
		}
		ms = (mach_absolute_time() - t0) * k;
		for (unsigned i = 0; i < nth; i++) {
			if (map[i] < 0) continue;
			thread_basic_info_data_t b; mach_msg_type_number_t c = THREAD_BASIC_INFO_COUNT;
			if (thread_info(th[i], THREAD_BASIC_INFO, (thread_info_t)&b, &c)) continue;
			int run = b.run_state == TH_STATE_RUNNING; if (!run && tick % 10) continue;
			if (thread_suspend(th[i])) continue;
			x86_thread_state64_t s; c = x86_THREAD_STATE64_COUNT; struct rec *r = R + n;
			if (!thread_get_state(th[i], x86_THREAD_STATE64, (thread_state_t)&s, &c)) {
				r->ms = ms; r->thr = map[i]; r->run = run; r->n = 1; r->pc[0] = s.__rip; uint64_t bp = s.__rbp;
				int g = narrow(&s, cs); if (g) bp = (uint32_t)bp;
				while (r->n <= FR && bp > 4096) {
					uint64_t nx, pc;
					if (g) { uint32_t w[2]; if (!rd(bp, w, 8)) break; nx = w[0]; pc = w[1]; }
					else { uint64_t w[2]; if (!rd(bp, w, 16)) break; nx = w[0]; pc = w[1]; }
					if (!pc) break; r->pc[r->n++] = pc; if (nx <= bp) break; bp = nx;
				}
				n++;
			}
			thread_resume(th[i]);
		}
		usleep(2000);
	}
	FILE *f = fopen(out, "w"); fprintf(f, "# ms %.1f ticks %u samples %zu\n", ms, tick, n);
	for (int i = 0; i < nt; i++) fprintf(f, "T %d %llx %.4f %s\n", i, T[i].id, T[i].cpu1 - T[i].cpu0, T[i].name);
	size_t m = 0; uint64_t *U = malloc(n * (FR + 1) * 8 + 8);
	for (size_t i = 0; i < n; i++) for (int j = 0; j < R[i].n; j++) if (R[i].pc[j] >> 32) U[m++] = R[i].pc[j];
	qsort(U, m, 8, cmp);
	for (size_t i = 0; i < m; i++) if (!i || U[i] != U[i - 1]) { Dl_info d; if (dladdr((void *)U[i], &d)) { const char *b = strrchr(d.dli_fname, '/'); fprintf(f, "A %llx %s`%s+%llu\n", U[i], b ? b + 1 : "?", d.dli_sname ? d.dli_sname : "?", U[i] - (uint64_t)d.dli_saddr); } }
	for (size_t i = 0; i < n; i++) { fprintf(f, "S %.1f %u %d", R[i].ms, R[i].thr, R[i].run); for (int j = 0; j < R[i].n; j++) fprintf(f, " %llx", R[i].pc[j]); fputc('\n', f); }
	fprintf(f, "# end\n"); fclose(f); munmap(R, max * sizeof *R); free(U); return 0;
}
__attribute__((constructor)) static void init(void) { char *o = getenv("MAC32_GSAMPLE"); pthread_t t; if (o) pthread_create(&t, 0, go, o); }
