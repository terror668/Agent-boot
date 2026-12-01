// Claude Code boot animation (开屏动画) — AI演算师. Objective-C, one file.
// `ccboot play --pid <claude pid>`: plays ~/.claude-boot/assets/intro.mp4 over the frontmost terminal window, then keeps
// assets/loop.mp4 as a translucent moving background until that claude process exits (with the background switched off it
// stays hidden but alive, so the ✻ menu remains while any claude session runs). Click-through, follows the
// window, hides while another app is frontmost. The first live instance owns a ✻ menu-bar item; settings live in
// ~/.claude-boot/config.json and every instance applies changes live.
// `ccboot preview`: same without a pid (Ctrl-C to quit).
// build: clang -fobjc-arc -O2 -framework AppKit -framework AVFoundation -framework QuartzCore -framework CoreMedia -framework CoreText -o ccboot main.m
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreText/CoreText.h>
#include <signal.h>
#include <sys/file.h>
#include <sys/sysctl.h>

static NSString *ROOT, *CONFIG;
static double WELCOME_AT = 8.0;  // seconds into intro.mp4 (Claude: the petal swirl after the slash); themes override it
// Themes: Claude Code uses ROOT/assets; `--theme codex|agy` uses ROOT/themes/<name>/ (intro.mp4, loop.mp4,
// welcome_en.m4a, welcome_zh.m4a, theme.json = {"welcomeAt": s, "en": [title, subtitle], "zh": [title, subtitle]}).
static NSString *THEME_DIR;
static NSString *THEME_NAME = @"claude";  // claude | codex | agy
static BOOL ONCE = NO;                      // --once: play the intro, then quit (menu previews)
static NSDictionary *THEME;

@interface Cfg : NSObject
@property BOOL intro, loop, full, welcome, voice, codexOn, agyOn;
@property double opacity, volume, speed, introAlpha;
@property(copy) NSString *lang, *titleEn, *subEn, *titleZh, *subZh;
@end
@implementation Cfg
+ (Cfg *)read {
    Cfg *c = [Cfg new];
    c.intro = YES; c.codexOn = YES; c.agyOn = YES; c.loop = YES; c.full = YES; c.welcome = YES; c.voice = YES; c.speed = 1.0; c.introAlpha = 0.85;
    c.lang = @"en"; c.titleEn = @"Welcome back"; c.subEn = @"What shall we build today?";
    c.titleZh = @"欢迎回来"; c.subZh = @"今天，想做点什么？"; c.opacity = 0.22; c.volume = 0.6;
    NSData *d = [NSData dataWithContentsOfFile:CONFIG];
    NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    if ([j isKindOfClass:NSDictionary.class]) {
        if (j[@"intro"]) c.intro = [j[@"intro"] boolValue];
        if (j[@"loop"]) c.loop = [j[@"loop"] boolValue];
        if (j[@"codex"]) c.codexOn = [j[@"codex"] boolValue];
        if (j[@"agy"]) c.agyOn = [j[@"agy"] boolValue];
        if (j[@"fullscreen"]) c.full = [j[@"fullscreen"] boolValue];
        if (j[@"introOpacity"]) c.introAlpha = MAX(0.3, MIN(1, [j[@"introOpacity"] doubleValue]));
        if (j[@"opacity"]) c.opacity = MAX(0, MIN(0.6, [j[@"opacity"] doubleValue]));
        if (j[@"volume"]) c.volume = MAX(0, MIN(1, [j[@"volume"] doubleValue]));
        if (j[@"speed"]) c.speed = MAX(0.5, MIN(2, [j[@"speed"] doubleValue]));
        if (j[@"welcome"]) c.welcome = [j[@"welcome"] boolValue];
        if (j[@"voice"]) c.voice = [j[@"voice"] boolValue];
        if ([j[@"lang"] isEqual:@"zh"] || [j[@"lang"] isEqual:@"en"]) c.lang = j[@"lang"];
        if ([j[@"welcomeTitle_en"] isKindOfClass:NSString.class]) c.titleEn = j[@"welcomeTitle_en"];
        if ([j[@"welcomeSubtitle_en"] isKindOfClass:NSString.class]) c.subEn = j[@"welcomeSubtitle_en"];
        if ([j[@"welcomeTitle_zh"] isKindOfClass:NSString.class]) c.titleZh = j[@"welcomeTitle_zh"];
        if ([j[@"welcomeSubtitle_zh"] isKindOfClass:NSString.class]) c.subZh = j[@"welcomeSubtitle_zh"];
    }
    return c;
}
- (void)save {
    NSDictionary *j = @{@"intro": @(self.intro), @"codex": @(self.codexOn), @"agy": @(self.agyOn), @"loop": @(self.loop), @"fullscreen": @(self.full), @"opacity": @(self.opacity), @"introOpacity": @(self.introAlpha), @"volume": @(self.volume),
                        @"speed": @(self.speed), @"welcome": @(self.welcome), @"voice": @(self.voice), @"lang": self.lang,
                        @"welcomeTitle_en": self.titleEn, @"welcomeSubtitle_en": self.subEn, @"welcomeTitle_zh": self.titleZh, @"welcomeSubtitle_zh": self.subZh};
    NSData *d = [NSJSONSerialization dataWithJSONObject:j options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
    [d writeToFile:CONFIG atomically:YES];
}
@end

/// the terminal window claude was started in, in Cocoa screen coordinates. *wid == 0: take the app's frontmost normal
/// window and remember its id in *wid; afterwards only that window counts (other windows / tabs of the same app don't),
/// and NO is returned while it is off screen (another tab, another Space, minimised).
static BOOL windowFrame(pid_t pid, CGWindowID *wid, NSRect *out) {
    CFArrayRef list = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID);
    if (!list) return NO;
    BOOL found = NO;
    CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;
    for (NSDictionary *w in (__bridge NSArray *)list) {
        if ([w[(id)kCGWindowOwnerPID] intValue] != pid || [w[(id)kCGWindowLayer] intValue] != 0) continue;
        CGWindowID n = [w[(id)kCGWindowNumber] unsignedIntValue];
        if (*wid && n != *wid) continue;
        CGRect b;
        if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)w[(id)kCGWindowBounds], &b)) continue;
        if (b.size.width < 200 || b.size.height < 150) continue;
        *wid = n;
        *out = NSMakeRect(b.origin.x, primaryH - b.origin.y - b.size.height, b.size.width, b.size.height);
        found = YES;
        break;
    }
    CFRelease(list);
    return found;
}

/// the GUI app (Ghostty, Terminal, iTerm, VS Code …) that claude runs inside: walk up the parent processes
static pid_t hostApp(pid_t pid) {
    for (int hops = 0; pid > 1 && hops < 32; hops++) {
        NSRunningApplication *a = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
        if (a && a.activationPolicy == NSApplicationActivationPolicyRegular) return pid;
        struct kinfo_proc kp; size_t len = sizeof kp;
        int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, pid};
        if (sysctl(mib, 4, &kp, &len, NULL, 0) != 0 || len == 0) break;
        pid = kp.kp_eproc.e_ppid;
    }
    return 0;
}

/// an interactive claude: has a terminal and was not started with -p/--print (scripts and SDK calls stay silent)
static BOOL interactiveClaude(pid_t pid) {
    struct kinfo_proc kp; size_t len = sizeof kp;
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, pid};
    if (sysctl(mib, 4, &kp, &len, NULL, 0) != 0 || len == 0) return NO;
    if (kp.kp_eproc.e_tdev == NODEV) return NO;
    int argmax = 0; size_t sz = sizeof argmax; int mib2[2] = {CTL_KERN, KERN_ARGMAX};
    if (sysctl(mib2, 2, &argmax, &sz, NULL, 0) != 0 || argmax <= 0) return YES;
    char *buf = malloc(argmax); size_t n = argmax;
    int mib3[3] = {CTL_KERN, KERN_PROCARGS2, pid};
    BOOL ok = YES;
    if (buf && sysctl(mib3, 3, buf, &n, NULL, 0) == 0 && n > sizeof(int)) {
        int argc; memcpy(&argc, buf, sizeof argc);
        char *q = buf + sizeof argc, *end = buf + n;
        while (q < end && *q) q++;           // exec path
        while (q < end && !*q) q++;          // padding
        for (int i = 0; i < argc && q < end; i++) {
            if (!strcmp(q, "-p") || !strcmp(q, "--print") || !strncmp(q, "--print=", 8)) { ok = NO; break; }
            q += strlen(q) + 1;
        }
    }
    free(buf);
    return ok;
}

/// the screen that holds most of a rect (the terminal window), else the main screen
static NSScreen *screenFor(NSRect r) {
    NSScreen *best = NSScreen.mainScreen; CGFloat area = 0;
    for (NSScreen *s in NSScreen.screens) {
        NSRect i = NSIntersectionRect(s.frame, r);
        if (i.size.width * i.size.height > area) { area = i.size.width * i.size.height; best = s; }
    }
    return best;
}

/// content view: a click anywhere skips the full-screen intro (only receives clicks while the window accepts them)
@interface SkipView : NSView
@property(copy) void (^onClick)(void);
@end
@implementation SkipView
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (void)mouseDown:(NSEvent *)e { if (self.onClick) self.onClick(); }
@end

@interface Overlay : NSObject <NSApplicationDelegate>
@property pid_t claudePid, termPid;
@property CGWindowID termWin;  // the one terminal window this instance belongs to
@property(strong) Cfg *cfg;
@property(strong) NSDate *cfgStamp;
@property(strong) NSWindow *window;
@property(strong) AVPlayerLayer *introLayer, *loopLayer;
@property(strong) AVPlayer *introPlayer;
@property(strong) AVQueuePlayer *loopPlayer;
@property(strong) AVPlayerLooper *looper;
@property(strong) NSStatusItem *status;
@property(strong) NSString *phase;
@property BOOL inFull;
@property NSUInteger menuTry;
@property(strong) CALayer *welcomeLayer;
@property(strong) AVPlayer *voicePlayer;
@property(strong) id welcomeObs;
@end

@implementation Overlay
- (NSURL *)asset:(NSString *)n { return [NSURL fileURLWithPath:[THEME_DIR stringByAppendingPathComponent:n]]; }

- (void)applicationDidFinishLaunching:(NSNotification *)n {
    self.cfg = [Cfg read];
    self.cfgStamp = NSDate.distantPast;
    pid_t host = self.claudePid > 0 ? hostApp(self.claudePid) : 0;
    if (self.claudePid > 0 && !host) exit(0);  // no terminal app above it (tmux, background agents): never cover another app
    self.termPid = host ?: NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    NSRect f;
    if (!windowFrame(self.termPid, &_termWin, &f)) f = NSScreen.mainScreen.frame;
    self.window = [[NSWindow alloc] initWithContentRect:f styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    self.window.opaque = NO;
    self.window.backgroundColor = NSColor.clearColor;
    self.window.hasShadow = NO;
    self.window.ignoresMouseEvents = YES;
    self.window.level = NSFloatingWindowLevel;
    self.window.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorStationary;
    SkipView *v = [[SkipView alloc] initWithFrame:NSMakeRect(0, 0, f.size.width, f.size.height)];
    __weak Overlay *me0 = self;
    v.onClick = ^{ if (me0.inFull && [me0.phase isEqual:@"intro"]) [me0 introEnded]; };
    v.wantsLayer = YES;
    v.layer.cornerRadius = 10;
    v.layer.masksToBounds = YES;
    self.loopLayer = [AVPlayerLayer new];
    self.introLayer = [AVPlayerLayer new];
    for (AVPlayerLayer *l in @[self.loopLayer, self.introLayer]) {
        l.videoGravity = AVLayerVideoGravityResizeAspectFill;
        l.frame = v.bounds;
        l.autoresizingMask = kCALayerWidthSizable | kCALayerHeightSizable;
        [v.layer addSublayer:l];
    }
    self.window.contentView = v;
    [self.window orderFrontRegardless];
    [self setupMenuIfFirst];
    // the 'Claude Code' switch only governs Claude's own intro; Codex / agy are switched off before launch (main)
    BOOL wantIntro = ONCE || ![THEME_NAME isEqual:@"claude"] || self.cfg.intro;
    if (wantIntro) [self playIntro]; else if (self.cfg.loop) [self startLoop:0.6]; else [self goIdle];
    [NSTimer scheduledTimerWithTimeInterval:0.15 repeats:YES block:^(NSTimer *t) { [self tick]; }];
}

/// intro covers the whole screen the terminal is on (above the menu bar); click to skip
- (void)enterFull {
    NSRect t;
    if (!windowFrame(self.termPid, &_termWin, &t)) t = self.window.frame;
    self.inFull = YES;
    self.window.level = NSStatusWindowLevel + 1;
    self.window.ignoresMouseEvents = NO;
    self.window.contentView.layer.cornerRadius = 0;
    [self.window setFrame:screenFor(t).frame display:YES];
    [self.window orderFrontRegardless];
}

/// shrink from the full screen into the terminal window, then behave as the click-through background
- (void)settleInto:(double)dur {
    if (!self.inFull) return;
    self.inFull = NO;
    NSRect t;
    if (!windowFrame(self.termPid, &_termWin, &t)) { [self.window orderOut:nil]; t = self.window.frame; }
    self.window.ignoresMouseEvents = YES;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = dur;
        ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [self.window.animator setFrame:t display:YES];
    } completionHandler:^{
        self.window.level = NSFloatingWindowLevel;
        self.window.contentView.layer.cornerRadius = 10;
    }];
}

- (void)playIntro {
    self.phase = @"intro";
    if (self.cfg.full) [self enterFull];
    AVPlayer *p = [AVPlayer playerWithURL:[self asset:@"intro.mp4"]];
    p.volume = self.cfg.volume;
    self.introPlayer = p;
    self.introLayer.player = p;
    self.introLayer.opacity = self.cfg.introAlpha;
    p.currentItem.audioTimePitchAlgorithm = AVAudioTimePitchAlgorithmTimeDomain;  // keep pitch when sped up
    __weak Overlay *me = self;
    [NSNotificationCenter.defaultCenter addObserverForName:AVPlayerItemDidPlayToEndTimeNotification object:p.currentItem queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) { [me introEnded]; }];
    [NSNotificationCenter.defaultCenter addObserverForName:AVPlayerItemFailedToPlayToEndTimeNotification object:p.currentItem queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) { [me introEnded]; }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (p.currentItem.status == AVPlayerItemStatusFailed && [me.phase isEqual:@"intro"]) [me introEnded];  // unreadable file
    });
    [self.welcomeLayer removeFromSuperlayer];
    self.welcomeLayer = nil;
    if (self.cfg.welcome || self.cfg.voice)
        self.welcomeObs = [p addBoundaryTimeObserverForTimes:@[[NSValue valueWithCMTime:CMTimeMakeWithSeconds(WELCOME_AT, 600)]]
                                                       queue:dispatch_get_main_queue() usingBlock:^{ [me showWelcome]; }];
    [p playImmediatelyAtRate:self.cfg.speed];
    if (getenv("CCBOOT_DEBUG")) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            NSLog(@"[ccboot] url=%@ status=%ld itemStatus=%ld err=%@ ready=%d rate=%.2f layer=%@ super=%@ win=%@",
                  [self asset:@"intro.mp4"].path, (long)p.status, (long)p.currentItem.status, p.currentItem.error,
                  self.introLayer.readyForDisplay, p.rate, NSStringFromRect(self.introLayer.frame), self.introLayer.superlayer, NSStringFromRect(self.window.frame));
        });
    }
}

/// welcome card: big serif title + small subtitle, centred, fades/settles in; plus the voice line (assets/welcome_<lang>.m4a)
- (void)showWelcome {
    if (![self.phase isEqual:@"intro"]) return;
    NSView *v = self.window.contentView;
    CGFloat W = v.bounds.size.width, H = v.bounds.size.height, sc = self.window.backingScaleFactor ?: 2;
    BOOL zh = [self.cfg.lang isEqual:@"zh"];
    NSString *title = zh ? self.cfg.titleZh : self.cfg.titleEn, *sub = zh ? self.cfg.subZh : self.cfg.subEn;
    NSArray *tt = THEME[zh ? @"zh" : @"en"];  // a theme brings its own welcome words
    if ([tt isKindOfClass:NSArray.class] && tt.count == 2 && [tt[0] isKindOfClass:NSString.class] && [tt[1] isKindOfClass:NSString.class]) { title = tt[0]; sub = tt[1]; }
    if (self.cfg.welcome && (title.length || sub.length)) {
        CALayer *box = [CALayer layer];
        box.frame = v.bounds;
        box.autoresizingMask = kCALayerWidthSizable | kCALayerHeightSizable;
        // soft dark halo so white type reads on the bright gold petals
        CAGradientLayer *halo = [CAGradientLayer layer];
        halo.type = kCAGradientLayerRadial;
        halo.colors = @[(id)[NSColor colorWithCalibratedRed:0.06 green:0.02 blue:0.01 alpha:0.78].CGColor, (id)NSColor.clearColor.CGColor];
        halo.startPoint = CGPointMake(0.5, 0.5); halo.endPoint = CGPointMake(1, 1);
        halo.frame = CGRectMake(W * 0.14, -H * 0.06, W * 0.72, H * 0.48);  // lower third, below her face
        [box addSublayer:halo];
        // English (default): Didot Italic headline + small spaced Didot line. 中文: 文楷 (assets/zh.ttf, "CCBoot Kai")
        // title with wide tracking + subtitle between em dashes.
        NSColor *cream = [NSColor colorWithCalibratedRed:1 green:0.97 blue:0.91 alpha:1];
        NSColor *soft = [NSColor colorWithCalibratedRed:1 green:0.92 blue:0.80 alpha:0.94];
        NSColor *ink = [NSColor colorWithCalibratedRed:0.30 green:0.11 blue:0.02 alpha:1];
        NSString *subLine = sub.length && zh ? [NSString stringWithFormat:@"—  %@  —", sub] : sub;
        CGFloat tS = zh ? H * 0.111 : H * 0.118, sS = zh ? H * 0.033 : H * 0.030;
        NSArray *rows = zh
            ? @[@[title ?: @"", @"CCBootKai-Medium", @(tS), @(0.232), @(0.17 * tS), cream],
                @[subLine ?: @"", @"CCBootKai-Medium", @(sS), @(0.125), @(0.06 * sS), soft]]
            : @[@[title ?: @"", @"Didot-Italic", @(tS), @(0.240), @(0.005 * tS), cream],
                @[subLine ?: @"", @"Didot", @(sS), @(0.135), @(0.16 * sS), soft]];
        for (NSArray *r in rows) {
            if (![r[0] length]) continue;
            CGFloat size = [r[2] doubleValue];
            NSFont *f = [NSFont fontWithName:r[1] size:size] ?: [NSFont fontWithName:(zh ? @"STKaiti" : @"Georgia-Italic") size:size] ?: [NSFont systemFontOfSize:size];
            NSAttributedString *a = [[NSAttributedString alloc] initWithString:r[0] attributes:@{
                NSFontAttributeName: f, NSForegroundColorAttributeName: r[5], NSKernAttributeName: r[4]}];
            CATextLayer *t = [CATextLayer layer];
            t.string = a;
            t.alignmentMode = kCAAlignmentCenter;
            t.contentsScale = sc;
            CGFloat th = size * 1.5, y = H * [r[3] doubleValue];
            // tracking also trails the last glyph: shift right by half a kern so the line looks centred
            t.frame = CGRectMake([r[4] doubleValue] / 2, y - th / 2, W, th);
            t.shadowColor = ink.CGColor;
            t.shadowOpacity = 1; t.shadowRadius = MAX(4, size * 0.09); t.shadowOffset = CGSizeZero;
            [box addSublayer:t];
        }
        [v.layer addSublayer:box];
        self.welcomeLayer = box;
        box.opacity = 0;
        double d = 0.9 / self.cfg.speed;
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @0; fade.toValue = @1; fade.duration = d;
        CABasicAnimation *zoom = [CABasicAnimation animationWithKeyPath:@"transform"];
        zoom.fromValue = [NSValue valueWithCATransform3D:CATransform3DMakeScale(1.04, 1.04, 1)];
        zoom.toValue = [NSValue valueWithCATransform3D:CATransform3DIdentity];
        zoom.duration = d * 1.6;
        zoom.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        box.anchorPoint = CGPointMake(0.5, 0.5); box.frame = v.bounds;
        [box addAnimation:fade forKey:@"fade"];
        [box addAnimation:zoom forKey:@"zoom"];
        box.opacity = 1;
    }
    NSURL *vu = [self asset:[NSString stringWithFormat:@"welcome_%@.m4a", zh ? @"zh" : @"en"]];
    if (self.cfg.voice && self.cfg.volume > 0 && [NSFileManager.defaultManager fileExistsAtPath:vu.path]) {
        self.voicePlayer = [AVPlayer playerWithURL:vu];
        self.voicePlayer.volume = self.cfg.volume;
        [self.voicePlayer play];
        self.introPlayer.volume = self.cfg.volume * 0.45;  // duck the effects under her line
    }
}

- (void)fade:(CALayer *)l to:(float)to dur:(double)d done:(void (^)(void))done {
    [CATransaction begin];
    [CATransaction setAnimationDuration:d];
    [CATransaction setCompletionBlock:done];
    l.opacity = to;
    [CATransaction commit];
}

- (void)introEnded {
    if (![self.phase isEqual:@"intro"]) return;
    [self.introPlayer pause];
    if (self.welcomeObs) { [self.introPlayer removeTimeObserver:self.welcomeObs]; self.welcomeObs = nil; }
    if (self.welcomeLayer) [self fade:self.welcomeLayer to:0 dur:0.6 done:^{}];
    if (ONCE) {
        self.phase = @"fading";
        [self fade:self.introLayer to:0 dur:0.6 done:^{ [NSApp terminate:nil]; }];
        return;
    }
    if (!self.cfg.loop) {
        self.phase = @"fading";
        __weak Overlay *me = self;
        [self fade:self.introLayer to:0 dur:0.8 done:^{ me.introLayer.player = nil; me.introPlayer = nil; [me goIdle]; }];
        return;
    }
    [self settleInto:0.7];
    if (!self.loopPlayer) [self startLoop:0];
    else self.loopLayer.opacity = self.cfg.opacity;
    __weak Overlay *me = self;
    [self fade:self.introLayer to:0 dur:1.0 done:^{ me.introLayer.player = nil; me.introPlayer = nil; }];
    self.phase = @"loop";
}

/// nothing on screen, but the process (and its ✻ menu) stays until claude exits, so settings can be switched back on
- (void)goIdle {
    self.phase = @"idle";
    [self.loopPlayer pause];
    self.loopLayer.player = nil; self.loopPlayer = nil; self.looper = nil;
    self.inFull = NO;
    self.window.ignoresMouseEvents = YES;
    self.window.level = NSFloatingWindowLevel;
    self.window.contentView.layer.cornerRadius = 10;
    [self.window orderOut:nil];
}

- (void)startLoop:(double)fadeIn {
    if (!self.cfg.loop) { [self goIdle]; return; }
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:[self asset:@"loop.mp4"]];
    AVQueuePlayer *q = [AVQueuePlayer new];
    q.muted = YES;
    self.looper = [AVPlayerLooper playerLooperWithPlayer:q templateItem:item];
    self.loopPlayer = q;
    self.loopLayer.player = q;
    self.loopLayer.opacity = fadeIn > 0 ? 0 : self.cfg.opacity;
    [q playImmediatelyAtRate:self.cfg.speed];
    if (fadeIn > 0) [self fade:self.loopLayer to:self.cfg.opacity dur:fadeIn done:^{}];
    self.phase = @"loop";
}

- (void)tick {
    if (self.claudePid > 0 && kill(self.claudePid, 0) != 0) { [NSApp terminate:nil]; return; }
    NSDate *m = [[NSFileManager.defaultManager attributesOfItemAtPath:CONFIG error:nil] fileModificationDate];
    if (m && [m compare:self.cfgStamp] == NSOrderedDescending) {
        self.cfgStamp = m;
        Cfg *old = self.cfg;
        self.cfg = [Cfg read];
        if ([self.phase isEqual:@"loop"]) {
            if (!self.cfg.loop) { __weak Overlay *me = self; [self fade:self.loopLayer to:0 dur:0.5 done:^{ [me goIdle]; }]; self.phase = @"fading"; }
            else if (self.cfg.opacity != old.opacity) self.loopLayer.opacity = self.cfg.opacity;
        } else if ([self.phase isEqual:@"intro"] && self.cfg.introAlpha != old.introAlpha) {
            self.introLayer.opacity = self.cfg.introAlpha;
        } else if ([self.phase isEqual:@"idle"] && self.cfg.loop) {
            [self startLoop:0.6];  // switched back on: the background returns in this terminal
        }
        if (!self.voicePlayer || self.voicePlayer.rate == 0) self.introPlayer.volume = self.cfg.volume;
        self.voicePlayer.volume = self.cfg.volume;
        if (self.cfg.speed != old.speed) {
            if (self.introPlayer.rate > 0) self.introPlayer.rate = self.cfg.speed;
            if (self.loopPlayer.rate > 0) self.loopPlayer.rate = self.cfg.speed;
        }
        if (self.status) [self rebuildMenu];
    }
    if (!self.status && ++self.menuTry % 13 == 0) [self setupMenuIfFirst];  // take over ✻ if its owner has quit
    if (self.inFull) return;  // full-screen intro stays put until it ends or is clicked away
    if ([self.phase isEqual:@"idle"] || [self.phase isEqual:@"fading"]) return;
    pid_t front = NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    NSRect f;
    if ((front == self.termPid || front == getpid()) && windowFrame(self.termPid, &_termWin, &f)) {
        if (!NSEqualRects(self.window.frame, f)) [self.window setFrame:f display:YES];
        if (!self.window.visible) {
            [self.window orderFrontRegardless];
            if (self.loopPlayer.rate == 0) [self.loopPlayer playImmediatelyAtRate:self.cfg.speed];
        }
    } else if (self.window.visible) {
        [self.window orderOut:nil];
        [self.loopPlayer pause];  // nobody sees it: stop decoding the background video
    }
}

// ✻ menu bar — exactly one live instance shows it (flock on menu.lock); the others retry and take over when it quits
- (void)setupMenuIfFirst {
    static int fd = -1;  // stays open for the life of the process; the lock dies with it
    if (fd < 0) fd = open([[ROOT stringByAppendingPathComponent:@"menu.lock"] fileSystemRepresentation], O_CREAT | O_RDWR, 0644);
    if (fd < 0 || flock(fd, LOCK_EX | LOCK_NB) != 0) return;
    if (getenv("CCBOOT_DEBUG")) NSLog(@"[ccboot] menu owner pid=%d", getpid());
    self.status = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.status.button.title = @"✻";
    [self rebuildMenu];
}

- (NSMenuItem *)add:(NSMenu *)m title:(NSString *)t sel:(SEL)s obj:(id)o on:(BOOL)on {
    NSMenuItem *it = [m addItemWithTitle:t action:s keyEquivalent:@""];
    it.target = s ? self : nil;
    it.representedObject = o;
    it.state = on ? NSControlStateValueOn : NSControlStateValueOff;
    return it;
}

- (void)rebuildMenu {
    NSMenu *m = [NSMenu new];
    [self add:m title:@"AI 开屏动画（Claude Code · Codex · agy）" sel:nil obj:nil on:NO];
    [m addItem:NSMenuItem.separatorItem];
    [self add:m title:@"启动时播开屏" sel:nil obj:nil on:NO];
    [self add:m title:@"    Claude Code（大小姐）" sel:@selector(toggleIntro) obj:nil on:self.cfg.intro];
    [self add:m title:@"    Codex（ChatGPT 老师）" sel:@selector(toggleCodex) obj:nil on:self.cfg.codexOn];
    [self add:m title:@"    agy（哈基米）" sel:@selector(toggleAgy) obj:nil on:self.cfg.agyOn];
    [self add:m title:@"开屏铺满整个屏幕（点一下跳过）" sel:@selector(toggleFull) obj:nil on:self.cfg.full];
    [self add:m title:@"欢迎语言" sel:nil obj:nil on:NO];
    [self add:m title:@"    English" sel:@selector(setLang:) obj:@"en" on:![self.cfg.lang isEqual:@"zh"]];
    [self add:m title:@"    中文" sel:@selector(setLang:) obj:@"zh" on:[self.cfg.lang isEqual:@"zh"]];
    [self add:m title:@"欢迎文字" sel:@selector(toggleWelcome) obj:nil on:self.cfg.welcome];
    [self add:m title:@"欢迎语音" sel:@selector(toggleVoice) obj:nil on:self.cfg.voice];
    [self add:m title:@"播完在终端里留动态背景" sel:@selector(toggleLoop) obj:nil on:self.cfg.loop];
    [m addItem:NSMenuItem.separatorItem];
    [self add:m title:@"开屏浓度（越低越能看到后面的终端）" sel:nil obj:nil on:NO];
    for (NSNumber *v in @[@1.0, @0.9, @0.85, @0.75, @0.6])
        [self add:m title:[NSString stringWithFormat:@"    %d%%", (int)lround(v.doubleValue * 100)] sel:@selector(setIntroAlpha:) obj:v on:fabs(self.cfg.introAlpha - v.doubleValue) < 0.02];
    [self add:m title:@"背景浓度" sel:nil obj:nil on:NO];
    for (NSNumber *v in @[@0.1, @0.2, @0.3, @0.4, @0.6])
        [self add:m title:[NSString stringWithFormat:@"    %d%%", (int)lround(v.doubleValue * 100)] sel:@selector(setOpacity:) obj:v on:fabs(self.cfg.opacity - v.doubleValue) < 0.05];
    [self add:m title:@"播放速度" sel:nil obj:nil on:NO];
    for (NSNumber *v in @[@0.75, @1.0, @1.25, @1.5, @2.0])
        [self add:m title:[NSString stringWithFormat:@"    %@×", v] sel:@selector(setSpeed:) obj:v on:fabs(self.cfg.speed - v.doubleValue) < 0.01];
    [self add:m title:@"开屏音量" sel:nil obj:nil on:NO];
    for (NSNumber *v in @[@0.0, @0.3, @0.6, @1.0])
        [self add:m title:(v.doubleValue == 0 ? @"    静音" : [NSString stringWithFormat:@"    %d%%", (int)lround(v.doubleValue * 100)]) sel:@selector(setVolume:) obj:v on:fabs(self.cfg.volume - v.doubleValue) < 0.05];
    [m addItem:NSMenuItem.separatorItem];
    [self add:m title:@"预览开屏" sel:nil obj:nil on:NO];
    for (NSArray *t in @[@[@"claude", @"    Claude Code（大小姐）"], @[@"codex", @"    Codex（ChatGPT 老师）"], @[@"agy", @"    agy（哈基米）"]])
        if ([t[0] isEqual:@"claude"] || [NSFileManager.defaultManager fileExistsAtPath:[NSString stringWithFormat:@"%@/themes/%@/intro.mp4", ROOT, t[0]]])
            [self add:m title:t[1] sel:@selector(previewTheme:) obj:t[0] on:NO];
    [self add:m title:@"打开设置文件" sel:@selector(openConfig) obj:nil on:NO];
    self.status.menu = m;
}

- (void)commit { [self.cfg save]; [self rebuildMenu]; self.cfgStamp = NSDate.distantPast; [self tick]; }
- (void)toggleIntro { self.cfg.intro = !self.cfg.intro; [self commit]; }
- (void)toggleCodex { self.cfg.codexOn = !self.cfg.codexOn; [self commit]; }
- (void)toggleAgy { self.cfg.agyOn = !self.cfg.agyOn; [self commit]; }
/// a separate one-shot overlay plays that theme's intro on the screen in front, then quits
- (void)previewTheme:(NSMenuItem *)s {
    NSTask *t = [NSTask new];
    t.executableURL = [NSURL fileURLWithPath:[ROOT stringByAppendingPathComponent:@"ccboot"]];
    t.arguments = @[@"preview", @"--theme", s.representedObject, @"--once"];
    [t launchAndReturnError:nil];
}
- (void)setLang:(NSMenuItem *)s { self.cfg.lang = s.representedObject; [self commit]; }
- (void)setIntroAlpha:(NSMenuItem *)s { self.cfg.introAlpha = [s.representedObject doubleValue]; [self commit]; }
- (void)toggleWelcome { self.cfg.welcome = !self.cfg.welcome; [self commit]; }
- (void)toggleVoice { self.cfg.voice = !self.cfg.voice; [self commit]; }
- (void)setSpeed:(NSMenuItem *)s { self.cfg.speed = [s.representedObject doubleValue]; [self commit]; }
- (void)toggleFull { self.cfg.full = !self.cfg.full; [self commit]; }
- (void)toggleLoop { self.cfg.loop = !self.cfg.loop; [self commit]; }
- (void)setOpacity:(NSMenuItem *)s { self.cfg.opacity = [s.representedObject doubleValue]; [self commit]; }
- (void)setVolume:(NSMenuItem *)s { self.cfg.volume = [s.representedObject doubleValue]; [self commit]; }
- (void)openConfig {
    if (![NSFileManager.defaultManager fileExistsAtPath:CONFIG]) [self.cfg save];
    [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:CONFIG]];
}
- (void)replay {
    [self.window orderFrontRegardless];
    self.loopLayer.opacity = 0;
    [self playIntro];
}
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *home = NSProcessInfo.processInfo.environment[@"CCBOOT_HOME"];
        ROOT = home ?: [NSHomeDirectory() stringByAppendingPathComponent:@".claude-boot"];
        CONFIG = [ROOT stringByAppendingPathComponent:@"config.json"];
        [NSFileManager.defaultManager createDirectoryAtPath:ROOT withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *cmd = argc > 1 ? @(argv[1]) : @"play";
        pid_t pid = 0;
        BOOL trusted = NO;  // --trusted: the caller (a shell wrapper) already decided this is an interactive session
        THEME_DIR = [ROOT stringByAppendingPathComponent:@"assets"];
        for (int i = 1; i < argc; i++) {
            if (!strcmp(argv[i], "--pid") && i + 1 < argc) pid = atoi(argv[i + 1]);
            if (!strcmp(argv[i], "--trusted")) trusted = YES;
            if (!strcmp(argv[i], "--once")) ONCE = YES;
            if (!strcmp(argv[i], "--theme") && i + 1 < argc && strcmp(argv[i + 1], "claude")) {
                NSString *t = @(argv[i + 1]);
                if ([t rangeOfString:@"^[a-z0-9_-]+$" options:NSRegularExpressionSearch].location == NSNotFound) return 1;
                THEME_DIR = [[ROOT stringByAppendingPathComponent:@"themes"] stringByAppendingPathComponent:t];
                THEME_NAME = t;
            }
        }
        if (![NSFileManager.defaultManager fileExistsAtPath:[THEME_DIR stringByAppendingPathComponent:@"intro.mp4"]]) return 0;
        setpgid(0, 0);  // own process group: Ctrl-Z / job control in the terminal must not freeze the overlay on screen
        NSData *td = [NSData dataWithContentsOfFile:[THEME_DIR stringByAppendingPathComponent:@"theme.json"]];
        THEME = td ? [NSJSONSerialization JSONObjectWithData:td options:0 error:nil] : nil;
        if (![THEME isKindOfClass:NSDictionary.class]) THEME = nil;
        if ([THEME[@"welcomeAt"] isKindOfClass:NSNumber.class]) WELCOME_AT = [THEME[@"welcomeAt"] doubleValue];
        if (![cmd isEqual:@"play"] && ![cmd isEqual:@"preview"]) { printf("usage: ccboot play --pid <pid> [--theme claude|codex|agy] [--trusted] | ccboot preview [--theme ...]\n"); return 1; }
        NSURL *fu = [NSURL fileURLWithPath:[ROOT stringByAppendingPathComponent:@"assets/zh.ttf"]];
        if ([NSFileManager.defaultManager fileExistsAtPath:fu.path]) CTFontManagerRegisterFontsForURL((__bridge CFURLRef)fu, kCTFontManagerScopeProcess, NULL);
        if ([cmd isEqual:@"play"] && pid > 0 && !trusted && !interactiveClaude(pid)) return 0;
        if ([cmd isEqual:@"play"]) {  // per-tool switch in the ✻ menu (Claude's own switch only skips the intro, see below)
            Cfg *c = [Cfg read];
            if (([THEME_NAME isEqual:@"codex"] && !c.codexOn) || ([THEME_NAME isEqual:@"agy"] && !c.agyOn)) return 0;
        }
        NSApplication *app = NSApplication.sharedApplication;
        app.activationPolicy = NSApplicationActivationPolicyAccessory;
        Overlay *d = [Overlay new];
        d.claudePid = pid;
        app.delegate = d;
        [app run];
    }
    return 0;
}
