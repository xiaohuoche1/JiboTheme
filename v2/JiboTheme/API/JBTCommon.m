#import "JBTCommon.h"

// ============================================================
// 日志
// ============================================================
void JBTLogLine(const char *file, int line, NSString *fmt, ...) {
    if (!JBTConfigBool(@"debug")) return;
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSString *last = [NSString stringWithUTF8String:file].lastPathComponent;
    NSString *out = [NSString stringWithFormat:@"[JBT][%@:%d] %@", last, line, msg];
    NSLog(@"%@", out);
}

// ============================================================
// 路径
// ============================================================
static NSString *gJBSTD = nil;

NSString *JBTJBPath(NSString *rel) {
    if (!gJBSTD) {
        // rootless: /var/jb ; roothide: $JBROOT 或 /var/containers/Bundle/Application/.jbroot-xxxx
        NSString *jbRoot = getenv("JBROOT") ? [NSString stringWithUTF8String:getenv("JBROOT")] : nil;
        if (jbRoot.length) {
            gJBSTD = jbRoot;
        } else {
            NSFileManager *fm = NSFileManager.defaultManager;
            NSArray *cands = @[ @"/var/jb", @"/" ];
            for (NSString *c in cands) {
                NSString *probe = [c stringByAppendingPathComponent:@"usr/lib/libsubstrate.dylib"];
                if ([fm fileExistsAtPath:probe]) { gJBSTD = c; break; }
            }
            if (!gJBSTD) {
                // roothide 老式路径：/var/containers/Bundle/Application/.jbroot-XXXX
                NSString *app = NSBundle.mainBundle.bundlePath;
                NSString *parent = [app stringByDeletingLastPathComponent];
                NSArray *kids = [fm contentsOfDirectoryAtPath:parent error:nil];
                for (NSString *k in kids) {
                    if ([k hasPrefix:@".jbroot"]) { gJBSTD = [parent stringByAppendingPathComponent:k]; break; }
                }
            }
            if (!gJBSTD) gJBSTD = @"/var/jb";
        }
    }
    if ([rel hasPrefix:@"/"]) rel = [rel substringFromIndex:1];
    return [gJBSTD stringByAppendingPathComponent:rel];
}

NSString *JBTDataDir(void) {
    static NSString *d = nil;
    if (d) return d;
    NSArray *cands = @[
        JBTJBPath(@"var/mobile/Library/JiboTheme"),
        @"/var/mobile/Library/JiboTheme",
        NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject,
    ];
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *c in cands) {
        if (!c.length) continue;
        [fm createDirectoryAtPath:c withIntermediateDirectories:YES attributes:nil error:nil];
        if ([fm isWritableFileAtPath:c]) { d = c; break; }
    }
    if (!d) d = cands.lastObject;
    [fm createDirectoryAtPath:[d stringByAppendingPathComponent:@"themes"]
        withIntermediateDirectories:YES attributes:nil error:nil];
    return d;
}

NSString *JBTThemesDir(void) {
    return [JBTDataDir() stringByAppendingPathComponent:@"themes"];
}

// ============================================================
// 版本 / bundle
// ============================================================
NSString *JBTWeChatVersion(void) {
    static NSString *v = nil;
    if (v) return v;
    NSString *app = @"/Applications/WeChat.app/Info.plist";
    NSArray *cands = @[ app, JBTJBPath(@"Applications/WeChat.app/Info.plist") ];
    for (NSString *p in cands) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:p];
        if (d[@"CFBundleShortVersionString"]) { v = d[@"CFBundleShortVersionString"]; break; }
    }
    if (!v) v = @"0";
    return v;
}

NSString *JBTBundleID(void) {
    return NSBundle.mainBundle.bundleIdentifier ?: @"";
}

// ============================================================
// 配置：沙盒内 plist，兼容 WeChat 沙盒与 Preferences
// ============================================================
static NSString *gCfgPath = nil;
static NSMutableDictionary *gCfg = nil;

static NSString *JBTCfgPath(void) {
    if (gCfgPath) return gCfgPath;
    // 优先写共享位置（/var/mobile/Library/JiboTheme），设置面板和微信都能读
    gCfgPath = [JBTDataDir() stringByAppendingPathComponent:@"config.plist"];
    [NSFileManager.defaultManager createDirectoryAtPath:[gCfgPath stringByDeletingLastPathComponent]
        withIntermediateDirectories:YES attributes:nil error:nil];
    return gCfgPath;
}

static void JBTLoadCfgIfNeeded(void) {
    if (gCfg) return;
    gCfg = [[NSMutableDictionary alloc] init];
    NSString *p = JBTCfgPath();
    NSDictionary *disk = [NSDictionary dictionaryWithContentsOfFile:p];
    if ([disk isKindOfClass:NSDictionary.class]) [gCfg addEntriesFromDictionary:disk];
    // 兼容旧位置（沙盒内）
    if (!disk) {
        NSString *sandbox = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/JiboTheme.plist"];
        NSDictionary *d2 = [NSDictionary dictionaryWithContentsOfFile:sandbox];
        if ([d2 isKindOfClass:NSDictionary.class]) [gCfg addEntriesFromDictionary:d2];
    }
}

id JBTConfigGet(NSString *key) {
    JBTLoadCfgIfNeeded();
    return gCfg[key];
}

BOOL JBTConfigBool(NSString *key) {
    id v = JBTConfigGet(key);
    if ([v isKindOfClass:NSNumber.class]) return [v boolValue];
    if ([v isKindOfClass:NSString.class]) return [v boolValue];
    return NO;
}

void JBTConfigSet(NSString *key, id val) {
    JBTLoadCfgIfNeeded();
    if (val) gCfg[key] = val; else [gCfg removeObjectForKey:key];
    [gCfg writeToFile:JBTCfgPath() atomically:YES];
}

void JBTConfigRemove(NSString *key) { JBTConfigSet(key, nil); }

NSDictionary *JBTConfigSnapshot(void) {
    JBTLoadCfgIfNeeded();
    return [gCfg copy];
}

// ============================================================
// 提示
// ============================================================
void JBTShowToast(NSString *msg) {
    if (!msg.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *w = nil;
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *x in ((UIWindowScene *)sc).windows) if (x.isKeyWindow) { w = x; break; }
            if (w) break;
        }
        if (!w) w = UIApplication.sharedApplication.windows.firstObject;
        if (!w) return;
        UILabel *lb = [[UILabel alloc] init];
        lb.text = msg;
        lb.numberOfLines = 0;
        lb.textAlignment = NSTextAlignmentCenter;
        lb.font = [UIFont boldSystemFontOfSize:15];
        lb.textColor = UIColor.whiteColor;
        lb.backgroundColor = [UIColor colorWithWhite:0 alpha:0.85];
        lb.layer.cornerRadius = 12;
        lb.layer.masksToBounds = YES;
        CGSize sz = [lb sizeThatFits:CGSizeMake(w.bounds.size.width * 0.8, CGFLOAT_MAX)];
        lb.frame = CGRectMake(0, 0, sz.width + 36, sz.height + 28);
        lb.center = CGPointMake(w.bounds.size.width / 2, w.bounds.size.height * 0.78);
        [w addSubview:lb];
        [UIView animateWithDuration:0.25 animations:^{ lb.alpha = 1; }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.3 animations:^{ lb.alpha = 0; }
                             completion:^(BOOL f){ [lb removeFromSuperview]; }];
        });
    });
}

void JBTSafePrompt(NSString *title, NSString *msg, NSArray *actions, void (^done)(int idx)) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *w = UIApplication.sharedApplication.windows.firstObject;
        for (UIWindow *x in UIApplication.sharedApplication.windows)
            if (x.isKeyWindow) { w = x; break; }
        UIViewController *top = w.rootViewController;
        while (top.presentedViewController) top = top.presentedViewController;
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:title
            message:msg preferredStyle:UIAlertControllerStyleAlert];
        [actions enumerateObjectsUsingBlock:^(id obj, NSUInteger i, BOOL *stop) {
            [ac addAction:[UIAlertAction actionWithTitle:[obj description]
                style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){ if (done) done((int)i); }]];
        }];
        if (!actions.count)
            [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
        [top presentViewController:ac animated:YES completion:nil];
    });
}

UIColor *JBTColorFromHex(NSString *hex) {
    if (![hex isKindOfClass:NSString.class]) return nil;
    NSString *s = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (s.length == 3) {
        s = [NSString stringWithFormat:@"%c%c%c%c%c%c",
             [s characterAtIndex:0],[s characterAtIndex:0],
             [s characterAtIndex:1],[s characterAtIndex:1],
             [s characterAtIndex:2],[s characterAtIndex:2]];
    }
    if (s.length != 6 && s.length != 8) return nil;
    unsigned long long v = 0;
    if (![[NSScanner scannerWithString:s] scanHexLongLong:&v]) return nil;
    if (s.length == 6)
        return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                               green:((v >> 8) & 0xFF) / 255.0
                                blue:(v & 0xFF) / 255.0 alpha:1.0];
    return [UIColor colorWithRed:((v >> 24) & 0xFF) / 255.0
                           green:((v >> 16) & 0xFF) / 255.0
                            blue:((v >> 8) & 0xFF) / 255.0
                           alpha:(v & 0xFF) / 255.0];
}
