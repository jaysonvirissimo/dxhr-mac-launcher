// The cost of guest-to-host calls in mac32, one line per call. A 32-bit test program:
// copy it into tests/ of a scratch clone of the fork, build it there with the test flags
// (DEVELOPER_DIR=/Applications/Xcode-26.2.app/Contents/Developer make -C tests
// build/callcost) and run it with the engine: Mac32.app/Contents/MacOS/mac32
// tests/build/callcost. The calls are the ones DXHR makes most often (see "Shader cache,
// stutter and CPU profile" in findings.md); the "loop" line is guest code alone.
// Output: one "name ns_per_call" line each, for baseline/hostcalls-<date>.csv.
#include <stdio.h>
#include <string.h>
#include <pthread.h>
#include <sys/time.h>

typedef unsigned int GLenum;
extern int CGLChoosePixelFormat(const int *attributes, void **pixel_format, int *count);
extern int CGLCreateContext(void *pixel_format, void *share, void **context);
extern int CGLSetCurrentContext(void *context);
extern void *CGLGetCurrentContext(void);
extern int CGLLockContext(void *context);
extern int CGLUnlockContext(void *context);
extern void glProgramEnvParameter4fvARB(GLenum target, unsigned index, const float *params);
extern GLenum glGetError(void);
enum { kCGLPFAAccelerated = 73, GL_VERTEX_PROGRAM_ARB = 0x8620 };

static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec + t.tv_usec / 1e6; }
static void report(const char *name, double t0, double t1, int n) { printf("%-28s %7.1f\n", name, (t1 - t0) * 1e9 / n); }
#define TIME(name, n, body) do { double t0_ = now(); for (int i = 0; i < (n); i++) { body; } report(name, t0_, now(), (n)); } while (0)

static char src[65536], dst[65536];

int main(void)
{
	enum { N = 2000000, NBIG = 200000 };
	volatile unsigned long sink = 0;
	volatile unsigned n16 = 16, n64 = 64, n256 = 256, n512 = 512, n1024 = 1024, n4096 = 4096, n65536 = 65536;	// sizes the compiler cannot see
	pthread_key_t key;
	if (pthread_key_create(&key, 0)) return 1;
	memset(src, 'a', sizeof src);
	memset(dst, 'a', sizeof dst);

	TIME("loop", N, sink += (unsigned long)i * 3);
	TIME("pthread_self", N, sink += (unsigned long)pthread_self());
	TIME("pthread_getspecific", N, sink += (unsigned long)pthread_getspecific(key));
	TIME("pthread_setspecific", N, pthread_setspecific(key, (void *)(unsigned long)i));
	TIME("memcmp 16", N, sink += (unsigned long)memcmp(src, dst, n16));
	TIME("memcmp 64", N, sink += (unsigned long)memcmp(src, dst, n64));
	TIME("memcmp 256", N, sink += (unsigned long)memcmp(src, dst, n256));
	TIME("memcmp 1024", N / 4, sink += (unsigned long)memcmp(src, dst, n1024));
	TIME("memcpy 16", N, memcpy(dst, src, n16));
	TIME("memcpy 256", N, memcpy(dst, src, n256));
	TIME("memcpy 512", N / 2, memcpy(dst, src, n512));
	TIME("memcpy 1024", N / 4, memcpy(dst, src, n1024));
	TIME("memcpy 4096", NBIG, memcpy(dst, src, n4096));
	TIME("memcpy 65536", NBIG / 10, memcpy(dst, src, n65536));
	TIME("bzero 64", N, bzero(dst, n64));
	TIME("bzero 1024", N / 4, bzero(dst, n1024));

	const int attributes[] = { kCGLPFAAccelerated, 0 };	// legacy profile, as DXHR uses
	void *format = 0, *context = 0;
	int count = 0;
	if (CGLChoosePixelFormat(attributes, &format, &count) || !format) return 2;
	if (CGLCreateContext(format, 0, &context) || !context || CGLSetCurrentContext(context)) return 3;
	const float v[4] = { 1, 2, 3, 4 };
	TIME("CGLGetCurrentContext", N, sink += (unsigned long)CGLGetCurrentContext());
	TIME("CGLLockContext+Unlock pair", N, (CGLLockContext(context), CGLUnlockContext(context)));
	if (CGLLockContext(context)) return 5;	// held: the pairs below are nested
	TIME("CGLLock+Unlock, nested", N, (CGLLockContext(context), CGLUnlockContext(context)));
	if (CGLUnlockContext(context)) return 6;
	TIME("CGLSetCurrentContext", N, CGLSetCurrentContext(context));
	TIME("glProgramEnvParameter4fvARB", N, glProgramEnvParameter4fvARB(GL_VERTEX_PROGRAM_ARB, i & 15, v));
	if (glGetError()) return 4;
	return 0;
}
