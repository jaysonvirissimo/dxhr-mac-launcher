# Adds a frame log and a host-call time profile to a scratch clone of the mac32 fork
# (never the fork itself). Run from the clone root, then build. Both are off unless set:
#
#   MAC32_FRAMELOG=<file>  one line per CGLFlushDrawable (a presented frame):
#                          "t_ms frame_ms compiles links host_ms calls thread thread_ms
#                           slow_ms slow_name"
#                          compiles are glProgramStringARB (the game's shaders are ARB
#                          assembly programs) and glCompileShader calls, links glLinkProgram
#                          calls, on any thread since the previous frame. slow_ms and
#                          slow_name are the slowest single host call that ended in the frame,
#                          on any thread, leaving out calls that wait or sleep by design
#                          (names with "wait", "sleep", "ReceiveNextEvent", "RunLoop" or
#                          "RunApplicationEventLoop"). host_ms and calls are the
#                          time and number of outermost host calls on the presenting thread
#                          since its own previous frame. thread is a small number for the
#                          presenting thread, thread_ms the time since its own previous frame
#                          (more than one thread can present).
#   MAC32_HOSTPROF=<file>  every 300 frames, appends "# frame N t_ms" and one line per host
#                          function with calls so far: "calls total_ms name" (all threads,
#                          inclusive of nested calls). tools/frame-stats.rb --prof reads it.
#
# With --light, the patch only notes the time of each CGLFlushDrawable (MAC32_FRAMELOG), and
# does no work on other calls: for frame rates and 1% lows. The columns are the same, with 0
# for compiles, links, host_ms, calls and slow_ms, so tools/frame-stats.rb reads both.
#
# Times include mac32's argument conversion; the guest-to-host switch is not in them. See
# "Shader cache, stutter and CPU profile" in findings.md.
if ARGV.delete("--light")
  path = "src/apple.m"
  s = File.read(path)
  anchor = "static struct hfn apple[] = {\n"
  entry = 'G("_CGLFlushDrawable", CGLFlushDrawable, "i:o")'
  abort "anchors not found in #{path}" unless s.scan(anchor).size == 1 && s.scan(entry).size == 1
  s.sub!(entry) { 'G("_CGLFlushDrawable", w_CGLFlushDrawable_log, "i:o")' }
  s.sub!(anchor) { <<'C' + anchor }
// ---- light frame log (scratch build): MAC32_FRAMELOG ----
#include <mach/mach_time.h>
#include <pthread.h>
static CGLError w_CGLFlushDrawable_log(CGLContextObj c)
{
	static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
	static FILE *f;
	static int state, threads;
	static double tick_ms;
	static uint64_t t0, last, frames;
	static __thread uint64_t thr_last;
	static __thread int thr_id;
	CGLError e = CGLFlushDrawable(c);
	pthread_mutex_lock(&lock);
	if (!state) {
		const char *p = getenv("MAC32_FRAMELOG");
		f = p ? fopen(p, "w") : NULL;
		mach_timebase_info_data_t tb; mach_timebase_info(&tb);
		tick_ms = (double)tb.numer / tb.denom / 1e6;
		t0 = last = mach_absolute_time();
		state = 1;
	}
	if (f) {
		uint64_t now = mach_absolute_time();
		if (!thr_id) thr_id = ++threads;
		fprintf(f, "%.3f %.3f 0 0 0 0 %d %.3f 0 -\n", (now - t0) * tick_ms, (now - last) * tick_ms,
			thr_id, thr_last ? (now - thr_last) * tick_ms : 0.0);
		last = thr_last = now;
		if (++frames % 60 == 0) fflush(f);
	}
	pthread_mutex_unlock(&lock);
	return e;
}

C
  File.write(path, s)
  puts "patched #{path} (light)"
  exit
end
path = "src/thunks.c"
s = File.read(path)
def put(s, anchor, text, after: true)
  i = s.index(anchor) or abort "anchor not found: #{anchor[0, 60]}"
  i += anchor.length if after
  s.insert(i, text)
end

helpers = <<'C'

// ---- frame log and host-time profile (scratch build): MAC32_FRAMELOG, MAC32_HOSTPROF ----
#include <mach/mach_time.h>
#include <stdatomic.h>
static FILE *fl_frame, *fl_prof;
static int fl_state;			// 0 unread, 1 off, 2 on
static double fl_tick_ns;
static uint64_t fl_t0, fl_last, fl_frames;
static _Atomic uint32_t fl_compiles, fl_links;
static _Atomic uint64_t fl_calls[MAX_HFN], fl_ns[MAX_HFN];
static __thread uint64_t fl_thr_ns, fl_thr_calls, fl_thr_last;
static __thread int fl_thr_id;
static _Atomic int fl_thr_next;
static __thread int fl_depth;
static uint8_t fl_cls[MAX_HFN];		// 0 unknown, 1 other, 2 compile, 3 link, 4 flush, 5 waits
static _Atomic uint64_t fl_slow_ns;
static _Atomic uint32_t fl_slow_idx;
static int fl_class(uint32_t idx, const char *n)
{
	if (!fl_cls[idx]) {
		int c = 1;
		if (!strcmp(n, "_glProgramStringARB") || !strcmp(n, "_glCompileShader")) c = 2;
		else if (!strcmp(n, "_glLinkProgram")) c = 3;
		else if (!strcmp(n, "_CGLFlushDrawable")) c = 4;
		else if (strcasestr(n, "wait") || strcasestr(n, "sleep") || strstr(n, "ReceiveNextEvent") ||
			strstr(n, "RunLoop") || strstr(n, "RunApplicationEventLoop")) c = 5;
		fl_cls[idx] = c;
	}
	return fl_cls[idx];
}
static int fl_on(void)
{
	if (fl_state) return fl_state == 2;
	const char *f = getenv("MAC32_FRAMELOG"), *p = getenv("MAC32_HOSTPROF");
	if (f) fl_frame = fopen(f, "w");
	if (p) fl_prof = fopen(p, "w");
	mach_timebase_info_data_t tb; mach_timebase_info(&tb);
	fl_tick_ns = (double)tb.numer / tb.denom;
	fl_t0 = fl_last = mach_absolute_time();
	fl_state = (fl_frame || fl_prof) ? 2 : 1;
	return fl_state == 2;
}
static void fl_prof_dump(uint64_t now)
{
	fprintf(fl_prof, "# frame %llu t_ms %.1f\n", fl_frames, (now - fl_t0) * fl_tick_ns / 1e6);
	for (uint32_t i = 0; i < nhfn; i++) {
		uint64_t c = atomic_load(&fl_calls[i]);
		if (c) fprintf(fl_prof, "%llu %.3f %s\n", c, atomic_load(&fl_ns[i]) * fl_tick_ns / 1e6, table[i]->name);
	}
	fflush(fl_prof);
}
static void fl_frame_end(uint64_t now)
{
	fl_frames++;
	if (fl_frame) {
		fprintf(fl_frame, "%.3f %.3f %u %u %.3f %llu %d %.3f %.3f %s\n", (now - fl_t0) * fl_tick_ns / 1e6,
			(now - fl_last) * fl_tick_ns / 1e6, atomic_exchange(&fl_compiles, 0),
			atomic_exchange(&fl_links, 0), fl_thr_ns * fl_tick_ns / 1e6, fl_thr_calls,
			fl_thr_id ? fl_thr_id : (fl_thr_id = atomic_fetch_add(&fl_thr_next, 1) + 1),
			fl_thr_last ? (now - fl_thr_last) * fl_tick_ns / 1e6 : 0.0,
			atomic_exchange(&fl_slow_ns, 0) * fl_tick_ns / 1e6, table[atomic_load(&fl_slow_idx)]->name);
		if (fl_frames % 60 == 0) fflush(fl_frame);
	}
	fl_thr_ns = fl_thr_calls = 0;
	fl_thr_last = now;
	fl_last = now;
	if (fl_prof && fl_frames % 300 == 0) fl_prof_dump(now);
}
C
put(s, "void hostcall_dispatch(uint32_t idx, uint32_t *args, struct hres *r)\n", "", after: false)
s.sub!("void hostcall_dispatch(uint32_t idx, uint32_t *args, struct hres *r)\n", helpers + "\nvoid hostcall_dispatch(uint32_t idx, uint32_t *args, struct hres *r)\n")

# Time the switch on h->kind; count shader compiles and links; end a frame on CGLFlushDrawable.
old = "\tswitch (h->kind) {\n\tcase 'G': "  # the start only: the fork's stage 1 changed the G line
abort "dispatch switch not found" unless s.include?(old)
s.sub!(old, <<'C'.chomp + "\n" + old)
	uint64_t fl_start = 0;
	if (fl_on()) {
		int c = fl_class(idx, h->name);
		if (c == 2) atomic_fetch_add(&fl_compiles, 1);
		if (c == 3) atomic_fetch_add(&fl_links, 1);
		fl_depth++;
		fl_start = mach_absolute_time();
	}
C
s.sub!(/(\tdefault: die\("bad host entry %s", h->name\);\n\t\})/) { $1 + <<'C'.chomp }

	if (fl_start) {
		uint64_t now = mach_absolute_time(), d = now - fl_start;
		atomic_fetch_add(&fl_calls[idx], 1);
		atomic_fetch_add(&fl_ns[idx], d);
		if (--fl_depth == 0) { fl_thr_ns += d; fl_thr_calls++; }
		if (fl_cls[idx] != 5) {
			uint64_t m = atomic_load(&fl_slow_ns);
			while (d > m && !atomic_compare_exchange_weak(&fl_slow_ns, &m, d)) ;
			if (d > m) atomic_store(&fl_slow_idx, idx);
		}
		if (fl_cls[idx] == 4) fl_frame_end(now);
	}
C
abort "end of dispatch not patched" unless s.include?("if (fl_cls[idx] == 4) fl_frame_end(now);")
File.write(path, s)
puts "patched #{path}"
