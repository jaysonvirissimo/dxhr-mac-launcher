# Adds input-routing logging on top of log-window-geometry.rb (apply that first).
# Run from the scratch clone root. Logs each key and mouse-button event, the key
# window, the Carbon handlers installed, and window show/select/dispose calls.
s = File.read("src/carbon_windows.m")
put = ->(anchor, text, after = true) { i = s.index(anchor) or abort "anchor: #{anchor[0, 60]}"; s.insert(after ? i + anchor.length : i, text) }

a = "	if (!w || !objc_getAssociatedObject(w, &target_key)) return ev;	// not a window of the program's Carbon code\n"
put.(a, <<'C', false)
	if (geom_on()) {
		NSString *line = [NSString stringWithFormat:@"type %lu kind %u evwin %p #%ld keywin %p mainwin %p chosen %p target %d appActive %d",
			(unsigned long)ev.type, (unsigned)kind, ev.window, (long)ev.windowNumber, NSApp.keyWindow, NSApp.mainWindow, w,
			w && objc_getAssociatedObject(w, &target_key) != nil, NSApp.isActive];
		if (kind == kEventMouseMoved || kind == kEventMouseDragged) geom_log(@"input moved", line);
		else fprintf(stderr, "[geom] input %s\n", line.UTF8String);
	}
C
put.("	OSStatus s = send_carbon(w, e);\n	if (ev.type == NSEventTypeScrollWheel) {",
     "", false)
put.("	OSStatus s = send_carbon(w, e);\n",
     "	if (geom_on()) {\n" \
     "		NSString *r = [NSString stringWithFormat:@\"kind %u to %p -> status %d\", (unsigned)kind, w, (int)s];\n" \
     "		if (!key && (kind == kEventMouseMoved || kind == kEventMouseDragged)) geom_log(@\"sent moved\", r);\n" \
     "		else fprintf(stderr, \"[geom] sent %s %s\\n\", key ? \"key\" : \"mouse\", r.UTF8String);\n" \
     "	}\n")
put.("			send_carbon(w, e);\n			ReleaseEvent(e);\n",
     "			if (geom_on()) fprintf(stderr, \"[geom] window event kind %u to %p\\n\", (unsigned)kind, w);\n", false)
put.("		objc_setAssociatedObject(owner, &target_key, (id)object, OBJC_ASSOCIATION_RETAIN_NONATOMIC);\n",
     "		if (geom_on()) fprintf(stderr, \"[geom] carbon target made for %p <%s>\\n\", owner, [owner className].UTF8String);\n")
s.sub!("static void w_ShowWindow(void *handle) { NSWindow *w = cocoa_window(handle); on_main(^{ [w orderFront:nil]; }); }",
       "static void w_ShowWindow(void *handle) { NSWindow *w = cocoa_window(handle); if (geom_on()) fprintf(stderr, \"[geom] ShowWindow %p\\n\", w); on_main(^{ [w orderFront:nil]; }); }") or abort "show"
s.sub!("static void w_HideWindow(void *handle) { NSWindow *w = cocoa_window(handle); on_main(^{ [w orderOut:nil]; }); }",
       "static void w_HideWindow(void *handle) { NSWindow *w = cocoa_window(handle); if (geom_on()) fprintf(stderr, \"[geom] HideWindow %p\\n\", w); on_main(^{ [w orderOut:nil]; }); }") or abort "hide"
s.sub!("static void w_SelectWindow(void *handle) { NSWindow *w = cocoa_window(handle); on_main(^{ [w makeKeyAndOrderFront:nil]; }); }",
       "static void w_SelectWindow(void *handle) { NSWindow *w = cocoa_window(handle); if (geom_on()) fprintf(stderr, \"[geom] SelectWindow %p\\n\", w); on_main(^{ [w makeKeyAndOrderFront:nil]; }); }") or abort "select"
put.("	NSWindow *window = cocoa_window(handle);\n	if (!window) return;\n	on_main(^{ [window orderOut:nil]; [window close]; });\n",
     "	if (geom_on()) fprintf(stderr, \"[geom] DisposeWindow %p\\n\", window);\n")
File.write("src/carbon_windows.m", s)

l = File.read("src/legacy.m")
a = "	OSStatus rc = InstallEventHandler(hobj_unwrap(A(0)), call_guest_handler, A(2), G2H(A(3)), h, A(5) ? &ref : NULL);\n"
i = l.index(a) or abort "legacy"
l.insert(i + a.length, <<'C')
	if (getenv("MAC32_GEOMLOG")) {
		fprintf(stderr, "[geom] InstallEventHandler target %p handler %#x rc %d types", hobj_unwrap(A(0)), A(1), (int)rc);
		const EventTypeSpec *t = G2H(A(3));
		for (uint32_t k = 0; k < A(2); k++) { uint32_t c = CFSwapInt32(t[k].eventClass); fprintf(stderr, " %.4s/%u", (char *)&c, (unsigned)t[k].eventKind); }
		fprintf(stderr, "\n");
	}
C
File.write("src/legacy.m", l)
puts "input patch ok"
