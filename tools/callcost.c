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
extern void glProgramLocalParameters4fvEXT(GLenum target, unsigned index, int count, const float *params);
extern void glVertexAttribPointer(unsigned index, int size, GLenum type, int normalized, int stride, const void *p);
extern void glBindTexture(GLenum target, unsigned name), glActiveTexture(GLenum unit);
extern void glBindBuffer(GLenum target, unsigned name), glBindProgramARB(GLenum target, unsigned name);
extern unsigned char glIsEnabled(GLenum what);
enum { kCGLPFAAccelerated = 73, GL_VERTEX_PROGRAM_ARB = 0x8620 };

static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec + t.tv_usec / 1e6; }
static void report(const char *name, double t0, double t1, int n) { printf("%-28s %7.1f\n", name, (t1 - t0) * 1e9 / n); }
#define TIME(name, n, body) do { double t0_ = now(); for (int i = 0; i < (n); i++) { body; } report(name, t0_, now(), (n)); } while (0)

static char src[65536], dst[65536];

// "callcost gl" times only the OpenGL calls
int main(int argc, char **argv)
{
	enum { N = 600000, NBIG = 200000 };
	volatile unsigned long sink = 0;
	volatile unsigned n16 = 16, n64 = 64, n256 = 256, n512 = 512, n1024 = 1024, n4096 = 4096, n65536 = 65536;	// sizes the compiler cannot see
	pthread_key_t key;
	if (pthread_key_create(&key, 0)) return 1;
	memset(src, 'a', sizeof src);
	memset(dst, 'a', sizeof dst);

	if (argc < 2) {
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

	}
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
	TIME("glProgramLocalParameters4fvEXT", N, glProgramLocalParameters4fvEXT(GL_VERTEX_PROGRAM_ARB, i & 15, 1, v));
	TIME("glVertexAttribPointer", N, glVertexAttribPointer(i & 7, 4, 0x1406, 0, 16, src));
	TIME("glBindTexture", N, glBindTexture(0x0DE1, 0));
	TIME("glActiveTexture", N, glActiveTexture(0x84C0 + (i & 7)));
	TIME("glBindBuffer", N, glBindBuffer(0x8892, 0));
	TIME("glBindProgramARB", N, glBindProgramARB(GL_VERTEX_PROGRAM_ARB, 0));
	TIME("glIsEnabled, asks GL", N / 10, sink += glIsEnabled(0x0B71));
	// what the game does around a piece of drawing: lock, set, calls, unlock, clear
	CGLSetCurrentContext(0);
	TIME("acquire+release", N / 4, (CGLLockContext(context), CGLSetCurrentContext(context),
		CGLUnlockContext(context), CGLSetCurrentContext(0)));
	const float many[16] = { 1, 2, 3, 4 };
	TIME("acquire+7 GL calls+release", N / 4, {
		CGLLockContext(context); CGLSetCurrentContext(context);
		glActiveTexture(0x84C0 + (i & 7)); glBindTexture(0x0DE1, 0);
		glBindBuffer(0x8892, 0);
		glVertexAttribPointer(0, 4, 0x1406, 0, 32, src); glVertexAttribPointer(1, 4, 0x1406, 0, 32, src + 16);
		glProgramLocalParameters4fvEXT(GL_VERTEX_PROGRAM_ARB, i & 7, 4, many);
		glProgramEnvParameter4fvARB(GL_VERTEX_PROGRAM_ARB, i & 7, v);
		CGLUnlockContext(context); CGLSetCurrentContext(0);
	});
	if (CGLSetCurrentContext(context)) return 7;
	if (glGetError()) return 4;
	return 0;
}
