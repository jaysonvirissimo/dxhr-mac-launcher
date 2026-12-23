// Does OpenGL get faster when glProgramLocalParameters4fvEXT sends only the vectors that changed?
// Imitates the calls of a Detroit street frame of the game (counted 2026-12-23) without the game:
// 2,122 draws, 876 program binds, 2,802 calls of 126 vectors, about 7% of them new.
// clang -arch x86_64 -O2 -DGL_SILENCE_DEPRECATION -framework OpenGL tools/local-params.c -o local-params && ./local-params [seconds]
// Modes: full = as the game does; range = compare with a copy, send from the first to the last changed vector;
// runs = send each run of changed vectors; none = send nothing (the most that could be saved).
// The changed vectors are together ("block") or spread over the call ("spread"): the game's pattern is not known.
#include <OpenGL/OpenGL.h>
#include <OpenGL/gl.h>
#include <OpenGL/glext.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
enum { PROGRAMS = 60, VECS = 126, DRAWS = 2122, CALLS = 2802, BINDS = 876, CHANGED = 9, FULL = 0, RANGE, RUNS, NONE, MODES };
static const char *mode_name[] = { "full", "range", "runs", "none" };
static GLuint vp[PROGRAMS], fp;
static float now[PROGRAMS][VECS][4], sent[PROGRAMS][VECS][4];
static unsigned rnd = 1;
static unsigned r(void) { return rnd = rnd * 1664525 + 1013904223; }
static double ms(void) { static double k; if (!k) { mach_timebase_info_data_t t; mach_timebase_info(&t); k = (double)t.numer / t.denom / 1e6; } return mach_absolute_time() * k; }
static double cpu(int who) { struct rusage u; getrusage(who, &u); return (u.ru_utime.tv_sec + u.ru_stime.tv_sec) * 1e3 + (u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e3; }
// (CLOCK_THREAD_CPUTIME_ID is wrong under Rosetta)
static double me(void)
{
	static mach_port_t t; thread_basic_info_data_t b; mach_msg_type_number_t n = THREAD_BASIC_INFO_COUNT;
	if (!t) t = mach_thread_self();
	thread_info(t, THREAD_BASIC_INFO, (thread_info_t)&b, &n);
	return (b.user_time.seconds + b.system_time.seconds) * 1e3 + (b.user_time.microseconds + b.system_time.microseconds) / 1e3;
}
static int indices = 300;	// few in the timed part, so that the GPU is not the limit
static void change(int p, int spread)
{
	int at = r() % (VECS - CHANGED);
	for (int i = 0; i < CHANGED; i++) now[p][spread ? (at + i * 14) % VECS : at + i][r() >> 30] += 0.001f;
}
static void send(int p, int mode)
{
	if (mode == FULL) { glProgramLocalParameters4fvEXT(GL_VERTEX_PROGRAM_ARB, 0, VECS, now[p][0]); memcpy(sent[p], now[p], sizeof sent[p]); return; }
	if (mode == NONE) return;
	int first = -1, last = -1;
	for (int i = 0; i < VECS; i++) {
		int same = !memcmp(now[p][i], sent[p][i], 16);
		if (!same) { if (first < 0) first = i; last = i; }
		if (mode == RUNS && first >= 0 && (same || i == VECS - 1)) {
			glProgramLocalParameters4fvEXT(GL_VERTEX_PROGRAM_ARB, first, last - first + 1, now[p][first]);
			memcpy(sent[p][first], now[p][first], (last - first + 1) * 16); first = -1;
		}
	}
	if (mode == RANGE && first >= 0) { glProgramLocalParameters4fvEXT(GL_VERTEX_PROGRAM_ARB, first, last - first + 1, now[p][first]); memcpy(sent[p][first], now[p][first], (last - first + 1) * 16); }
}
static void frame(int mode, int spread)
{
	int p = 0, calls = 0, binds = 0;
	for (int d = 0; d < DRAWS; d++) {
		if ((long)d * BINDS / DRAWS >= binds) { p = r() % PROGRAMS; glBindProgramARB(GL_VERTEX_PROGRAM_ARB, vp[p]); binds++; }
		for (; calls < (long)(d + 1) * CALLS / DRAWS; calls++) { change(p, spread); send(p, mode); }
		glDrawElementsBaseVertex(GL_TRIANGLES, indices, GL_UNSIGNED_SHORT, 0, (d % 8) * 100);
	}
	glFlush();
}
static GLuint program(GLenum target, const char *text)
{
	GLuint n; GLint at;
	glGenProgramsARB(1, &n); glBindProgramARB(target, n);
	glProgramStringARB(target, GL_PROGRAM_FORMAT_ASCII_ARB, (GLsizei)strlen(text), text);
	glGetIntegerv(GL_PROGRAM_ERROR_POSITION_ARB, &at);
	if (at >= 0) { printf("program error at %d: %s\n", at, glGetString(GL_PROGRAM_ERROR_STRING_ARB)); exit(1); }
	return n;
}
enum { SIDE = 64 };
static void picture(int mode, int spread, unsigned char *out)
{
	rnd = 7; memset(now, 0, sizeof now); memset(sent, 0, sizeof sent);
	for (int p = 0; p < PROGRAMS; p++) { glBindProgramARB(GL_VERTEX_PROGRAM_ARB, vp[p]); for (int i = 0; i < VECS; i++) for (int c = 0; c < 4; c++) now[p][i][c] = sent[p][i][c] = (r() % 1000) / 1000.f; glProgramLocalParameters4fvEXT(GL_VERTEX_PROGRAM_ARB, 0, VECS, now[p][0]); }
	glClear(GL_COLOR_BUFFER_BIT);
	for (int i = 0; i < 3; i++) frame(mode, spread);
	glReadPixels(0, 0, SIDE, SIDE, GL_RGBA, GL_UNSIGNED_BYTE, out);
}
int main(int argc, char **argv)
{
	double seconds = argc > 1 ? atof(argv[1]) : 25;
	CGLPixelFormatAttribute a[] = { kCGLPFAAccelerated, 0 };
	CGLPixelFormatObj f; CGLContextObj c; GLint n;
	if (CGLChoosePixelFormat(a, &f, &n) || CGLCreateContext(f, NULL, &c) || CGLSetCurrentContext(c) || CGLEnable(c, kCGLCEMPEngine)) { puts("no context"); return 1; }
	printf("%s, %s\n", glGetString(GL_RENDERER), glGetString(GL_VERSION));
	GLuint fb, tex, b[2];
	glGenTextures(1, &tex); glBindTexture(GL_TEXTURE_2D, tex); glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, SIDE, SIDE, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
	glGenFramebuffersEXT(1, &fb); glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, fb); glFramebufferTexture2DEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT, GL_TEXTURE_2D, tex, 0);
	if (glCheckFramebufferStatusEXT(GL_FRAMEBUFFER_EXT) != GL_FRAMEBUFFER_COMPLETE_EXT) { puts("no framebuffer"); return 1; }
	glBindTexture(GL_TEXTURE_2D, 0); glViewport(0, 0, SIDE, SIDE);
	static float v[1000][4]; static unsigned short e[300];
	for (int i = 0; i < 1000; i++) { v[i][0] = (r() % 200) / 100.f - 1; v[i][1] = (r() % 200) / 100.f - 1; v[i][2] = r() % 42 * 3; v[i][3] = 1; }
	for (int i = 0; i < 300; i++) e[i] = r() % 300;
	glGenBuffers(2, b); glBindBuffer(GL_ARRAY_BUFFER, b[0]); glBufferData(GL_ARRAY_BUFFER, sizeof v, v, GL_STATIC_DRAW);
	glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, b[1]); glBufferData(GL_ELEMENT_ARRAY_BUFFER, sizeof e, e, GL_STATIC_DRAW);
	glEnableVertexAttribArray(0); glVertexAttribPointer(0, 4, GL_FLOAT, 0, 16, NULL);
	// like skinning: three vectors chosen by the vertex, so that OpenGL must have all of them ready
	for (int p = 0; p < PROGRAMS; p++) {
		char t[700];
		snprintf(t, sizeof t, "!!ARBvp1.0\nPARAM m[126] = { program.local[0..125] };\nADDRESS A;\nTEMP q, w;\nARL A.x, vertex.attrib[0].z;\nMOV q, vertex.attrib[0];\nMOV q.z, 0;\n"
			"MOV w.w, 1;\nDP4 w.x, q, m[A.x];\nDP4 w.y, q, m[A.x+1];\nMUL w.z, m[A.x+2].x, %d.0;\nMUL w.z, w.z, 0.001;\nMOV result.position, w;\nMOV result.color, m[A.x+2];\nEND\n", p % 7 + 1);
		vp[p] = program(GL_VERTEX_PROGRAM_ARB, t);
	}
	fp = program(GL_FRAGMENT_PROGRAM_ARB, "!!ARBfp1.0\nMOV result.color, fragment.color;\nEND\n");
	glEnable(GL_VERTEX_PROGRAM_ARB); glEnable(GL_FRAGMENT_PROGRAM_ARB);
	// the picture must be the same in all modes that send
	static unsigned char want[SIDE * SIDE * 4], got[SIDE * SIDE * 4];
	for (int spread = 0; spread < 2; spread++) {
		picture(FULL, spread, want); int drawn = 0;
		for (int i = 0; i < SIDE * SIDE; i++) drawn += want[i * 4] || want[i * 4 + 1] || want[i * 4 + 2];
		for (int m = RANGE; m <= RUNS; m++) { picture(m, spread, got); printf("picture, %s, %s: %s\n", spread ? "spread" : "block", mode_name[m], memcmp(want, got, sizeof want) ? "DIFFERENT" : "same"); }
		printf("  %d of %d pixels drawn\n", drawn, SIDE * SIDE);
	}
	if (glGetError()) { puts("GL error"); return 1; }
	indices = 3;
	// rounds of 12 frames for each mode, in an order that goes forward and back
	static double wall[2][MODES][4000], mine[2][MODES], all[2][MODES]; int rounds = 0;
	for (double t0 = ms(); ms() - t0 < seconds * 1e3 && rounds < 4000; rounds++)
		for (int k = 0; k < 2 * MODES; k++) {
			int j = rounds % 2 ? 2 * MODES - 1 - k : k, m = j % MODES, spread = j / MODES;
			frame(m, spread); glFinish();
			double w = ms(), t = me(), p = cpu(RUSAGE_SELF);
			for (int i = 0; i < 12; i++) frame(m, spread);
			mine[spread][m] += me() - t; glFinish();
			wall[spread][m][rounds] = (ms() - w) / 12; all[spread][m] += cpu(RUSAGE_SELF) - p;
		}
	printf("%d rounds; ms per frame: whole frame (median, and middle half), processor time of the caller, of the other threads\n", rounds);
	for (int s = 0; s < 2; s++) for (int m = 0; m < MODES; m++) {
		double *x = wall[s][m]; for (int i = 1; i < rounds; i++) for (int j = i; j && x[j] < x[j - 1]; j--) { double y = x[j]; x[j] = x[j - 1]; x[j - 1] = y; }
		printf("%-7s %-6s %7.2f  (%.2f to %.2f)  %7.2f %7.2f\n", s ? "spread" : "block", mode_name[m], x[rounds / 2], x[rounds / 4], x[rounds * 3 / 4], mine[s][m] / rounds / 12, (all[s][m] - mine[s][m]) / rounds / 12);
	}
	return 0;
}
