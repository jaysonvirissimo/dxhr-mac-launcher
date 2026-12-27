// The cost of keeping errno, per host call and per callback, on a thread that has not
// used errno and on one that has. A 32-bit test program: build and run it as callcost.c.
// Output: one "name ns" line each, the fastest of 15 rounds.
#include <stdio.h>
#include <pthread.h>
#include <sys/time.h>
#include <unistd.h>
extern int *__error(void);
extern void *CGLGetCurrentContext(void);
static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec * 1e6 + t.tv_usec; }
static void nothing(void) { }
static double best[2][3];
static volatile unsigned sink;
#define TIME(k, n, body) do { double b_ = 1e30; for (int r = 0; r < 15; r++) { double t = now(); for (int i = 0; i < (n); i++) { body; } \
	t = (now() - t) * 1e3 / (n); if (t < b_) b_ = t; } best[used][k] = b_; } while (0)
static void *run(void *p)
{
	int used = p != 0;
	if (used) *__error() = 0;
	TIME(0, 60000, sink += (unsigned)getpid());
	TIME(1, 60000, sink += (unsigned)CGLGetCurrentContext());
	TIME(2, 20000, { pthread_once_t o = PTHREAD_ONCE_INIT; pthread_once(&o, nothing); });
	return 0;
}
int main(void)
{
	static const char *const name[] = { "getpid", "CGLGetCurrentContext", "pthread_once+callback" };
	for (int used = 0; used < 2; used++) {
		pthread_t t;
		if (pthread_create(&t, 0, run, used ? &t : 0) || pthread_join(t, 0)) return 1;
	}
	for (int used = 0; used < 2; used++) for (int k = 0; k < 3; k++) printf("%s,%s,%.2f\n", name[k], used ? "yes" : "no", best[used][k]);
	return 0;
}
