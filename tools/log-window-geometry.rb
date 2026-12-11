# Adds window-geometry logging to a scratch clone of the mac32 fork (never the fork
# itself). Run from the clone root, then build; the log lines start with "[geom]" and
# appear when MAC32_GEOMLOG is set. See "How to pick this up" in findings.md.
path = "src/carbon_windows.m"
s = File.read(path)
def put(s, anchor, text, after: true)
  i = s.index(anchor) or abort "anchor not found: #{anchor[0, 60]}"
  i += anchor.length if after
  s.insert(i, text)
end

helpers = <<'C'

// ---- geometry log (scratch build): MAC32_GEOMLOG ----
static int geom_on(void);
static NSString *geom_state(NSWindow *w)
{
	if (!w) return @"(no window)";
	NSRect f = w.frame, c = [w contentRectForFrameRect:f];
	NSView *cv = w.contentView;
	NSMutableString *s = [NSMutableString string];
	[s appendFormat:@"win %p #%ld style 0x%lx level %ld visible %d key %d frame %@ contentFor %@", w, (long)w.windowNumber,
		(unsigned long)w.styleMask, (long)w.level, w.isVisible, w.isKeyWindow, NSStringFromRect(f), NSStringFromRect(c)];
	if (cv) [s appendFormat:@" contentView %@", NSStringFromRect([w convertRectToScreen:[cv convertRect:cv.bounds toView:nil]])];
	for (NSView *v in cv.subviews)
		[s appendFormat:@" sub<%@ hidden %d> %@", v.className, v.isHidden, NSStringFromRect([w convertRectToScreen:[v convertRect:v.bounds toView:nil]])];
	NSScreen *sc = w.screen ?: NSScreen.mainScreen;
	[s appendFormat:@" screen %@ visible %@ main_h %.0f", NSStringFromRect(sc.frame), NSStringFromRect(sc.visibleFrame), main_height()];
	return s;
}
// one line per tag, printed only when its text changes
static void geom_log(NSString *tag, NSString *text)
{
	static NSMutableDictionary *last;
	@synchronized ([NSWindow class]) {
		if (!last) last = [NSMutableDictionary new];
		if ([last[tag] isEqual:text]) return;
		last[tag] = text;
	}
	fprintf(stderr, "[geom] %s: %s\n", tag.UTF8String, text.UTF8String);
}
static int geom_on(void)
{
	static int on = -1;
	if (on < 0) {
		on = getenv("MAC32_GEOMLOG") != NULL;
		if (on) for (NSString *name in @[NSWindowDidEnterFullScreenNotification, NSWindowDidExitFullScreenNotification,
						 NSWindowWillEnterFullScreenNotification, NSWindowWillExitFullScreenNotification,
						 NSWindowDidResizeNotification, NSWindowDidMoveNotification, NSWindowDidBecomeKeyNotification,
						 NSWindowDidResignKeyNotification])
			[[NSNotificationCenter defaultCenter] addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *n) {
				fprintf(stderr, "[geom] note %s: %s\n", name.UTF8String, geom_state(n.object).UTF8String);
			}];
	}
	return on;
}
C
put(s, "static CGRect to_carbon(NSRect r) { return CGRectMake(r.origin.x, main_height() - r.origin.y - r.size.height, r.size.width, r.size.height); }\n", helpers)

# make_window: what the program asked for
put(s, "	CFSetAddValue(made, window);\n	pthread_mutex_unlock(&made_lock);\n",
  "	if (geom_on()) fprintf(stderr, \"[geom] make_window class %u attributes 0x%x content {%g,%g,%g,%g}: %s\\n\", (unsigned)cls, attributes,\n" \
  "		content.origin.x, content.origin.y, content.size.width, content.size.height, geom_state(window).UTF8String);\n")

# HIWindowGetBounds
put(s, "	*out = to_carbon(region == kWindowContentRgn ? [w contentRectForFrameRect:frame] : frame);\n	if (space == kHICoordSpaceWindow) out->origin = CGPointZero;\n",
  "	if (geom_on()) geom_log([NSString stringWithFormat:@\"getbounds %p region %u space %u\", w, region, space],\n" \
  "		[NSString stringWithFormat:@\"-> {%g,%g,%g,%g} | %@\", out->origin.x, out->origin.y, out->size.width, out->size.height, geom_state(w)]);\n")

# HIWindowSetBounds
put(s, "	CGRect b = guest_rect(bounds);\n	on_main(^{\n		NSRect r = from_carbon(b);\n		[w setFrame:region == kWindowContentRgn ? [w frameRectForContentRect:r] : r display:YES];\n",
  "		if (geom_on()) fprintf(stderr, \"[geom] setbounds region %u space %u {%g,%g,%g,%g}: %s\\n\", region, space,\n" \
  "			b.origin.x, b.origin.y, b.size.width, b.size.height, geom_state(w).UTF8String);\n")

# change_attributes
put(s, "		if ((off & kWindowNoTitleBarAttribute) && style == NSWindowStyleMaskBorderless) style = NSWindowStyleMaskTitled;\n		w.styleMask = style;\n",
  "		if (geom_on()) fprintf(stderr, \"[geom] attributes on 0x%x off 0x%x: %s\\n\", on, off, geom_state(w).UTF8String);\n")

# HIWindowFindAtLocation
put(s, "	NSWindow *w = [NSApp windowWithWindowNumber:number];\n	if (out) *out = w;\n",
  "	if (geom_on()) geom_log(@\"find\", [NSString stringWithFormat:@\"number %ld -> %p <%@> made %d\", (long)number, w, w.className, is_made(w)]);\n")

# HIGetMousePosition: at most one line a second
put(s, "	if (status) return status;\n	out[0] = (float)p.x;\n	out[1] = (float)p.y;\n",
  "	if (geom_on()) {\n" \
  "		static double last;\n" \
  "		double now = CFAbsoluteTimeGetCurrent();\n" \
  "		if (now - last >= 1) { last = now; NSPoint raw = [NSEvent mouseLocation]; fprintf(stderr, \"[geom] mouse space %u raw {%g,%g} -> {%g,%g}\\n\", space, raw.x, raw.y, p.x, p.y); }\n" \
  "	}\n")

# mouse down events
put(s, "		SetEventParameter(e, kEventParamWindowRef, typeWindowRef, sizeof ref, &ref);\n	}\n",
  "	if (geom_on() && kind == kEventMouseDown)\n" \
  "		fprintf(stderr, \"[geom] CLICK global {%g,%g} raw {%g,%g} inWindow {%g,%g} evwin %p: %s\\n\", global.x, global.y, p.x, p.y,\n" \
  "			ev.locationInWindow.x, ev.locationInWindow.y, ev.window, geom_state(w).UTF8String);\n")

# SetWindowProperty
put(s, "	properties(window)[property_id(creator, tag)] = [NSData dataWithBytes:data length:size];\n",
  "	if (geom_on()) {\n" \
  "		uint32_t c = CFSwapInt32(creator), t = CFSwapInt32(tag), raw = 0;\n" \
  "		float f = 0;\n" \
  "		if (size >= 4) { memcpy(&raw, data, 4); memcpy(&f, data, 4); } else if (size) raw = *(const uint8_t *)data;\n" \
  "		fprintf(stderr, \"[geom] setproperty %.4s/%.4s size %u raw 0x%x float %g on %p\\n\", (char *)&c, (char *)&t, size, raw, f, window);\n" \
  "	}\n")

File.write(path, s)
puts "patched"
