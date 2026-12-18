// The cost of one guest-to-host call in mac32. A 32-bit test program: copy it into
// tests/ of a scratch clone of the fork, build it there with the test flags
// (DEVELOPER_DIR=/Applications/Xcode-26.2.app/Contents/Developer make -C tests
// build/callcost) and run it with the engine: Mac32.app/Contents/MacOS/mac32
// tests/build/callcost. See "Shader cache, stutter and CPU profile" in findings.md.
#include <stdio.h>
#include <string.h>
#include <pthread.h>
#include <sys/time.h>
static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec + t.tv_usec / 1e6; }
int main(void)
{
	enum { N = 5000000 };
	volatile unsigned long sink = 0;
	char a[4] = "abc", b[4] = "abd";
	double t0 = now();
	for (int i = 0; i < N; i++) sink += (unsigned long)i * 3;	// guest code only
	double t1 = now();
	for (int i = 0; i < N; i++) sink += (unsigned long)pthread_self();
	double t2 = now();
	for (int i = 0; i < N; i++) sink += (unsigned long)memcmp(a, b, 4);
	double t3 = now();
	for (int i = 0; i < N; i++) pthread_setspecific(0, (void *)(unsigned long)i);
	double t4 = now();
	printf("loop %.1f ns  pthread_self %.1f ns  memcmp %.1f ns  pthread_setspecific %.1f ns\n",
		(t1 - t0) * 1e9 / N, (t2 - t1) * 1e9 / N, (t3 - t2) * 1e9 / N, (t4 - t3) * 1e9 / N);
	return 0;
}
