// Prints window geometry before and during native fullscreen.
#import <Cocoa/Cocoa.h>
static void dump(NSWindow *w, NSView *sub, const char *when)
{
	NSRect f = w.frame, c = [w contentRectForFrameRect:f];
	NSView *cv = w.contentView;
	NSRect cvs = [w convertRectToScreen:[cv convertRect:cv.bounds toView:nil]];
	NSRect subs = [w convertRectToScreen:[sub convertRect:sub.bounds toView:nil]];
	NSScreen *s = w.screen ?: NSScreen.mainScreen;
	printf("--- %s\n", when);
	printf("styleMask        0x%lx (fullscreen bit %d)\n", (unsigned long)w.styleMask, (w.styleMask & NSWindowStyleMaskFullScreen) != 0);
	printf("frame            %s\n", NSStringFromRect(f).UTF8String);
	printf("contentRectFor.. %s\n", NSStringFromRect(c).UTF8String);
	printf("contentView scr  %s\n", NSStringFromRect(cvs).UTF8String);
	printf("subview scr      %s\n", NSStringFromRect(subs).UTF8String);
	printf("contentLayout    %s\n", NSStringFromRect(w.contentLayoutRect).UTF8String);
	printf("screen frame     %s\n", NSStringFromRect(s.frame).UTF8String);
	printf("screen visible   %s\n", NSStringFromRect(s.visibleFrame).UTF8String);
	fflush(stdout);
}
int main(void)
{
	@autoreleasepool {
		[NSApplication sharedApplication];
		[NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
		NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(200, 200, 800, 600)
			styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable
			backing:NSBackingStoreBuffered defer:NO];
		NSView *sub = [[NSView alloc] initWithFrame:w.contentView.bounds];
		sub.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
		[w.contentView addSubview:sub];
		w.collectionBehavior |= NSWindowCollectionBehaviorFullScreenPrimary;
		[w makeKeyAndOrderFront:nil];
		[NSApp activateIgnoringOtherApps:YES];
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{
			dump(w, sub, "windowed");
			[w toggleFullScreen:nil];
		});
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
			dump(w, sub, "fullscreen");
			[w toggleFullScreen:nil];
		});
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
			dump(w, sub, "windowed again");
			exit(0);
		});
		[NSApp run];
	}
	return 0;
}
