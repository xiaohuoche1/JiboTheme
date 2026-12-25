#import <UIKit/UIKit.h>
#import "JBTCommon.h"
#import "JBTThemeManager.h"
#import "JBTThemeCenter.h"
#import "JBTBottomBar.h"

// ============================================================
// 微信图片替换入口
//
// 微信所有贴图最终都走这几条路（8.0.x 全系列）：
//   1) +[UIImage imageNamed:]                       —— xcassets / 主包里的图
//   2) +[UIImage imageNamed:inBundle:...]           —— 子 bundle 的图
//   3) +[UIImage imageWithContentsOfFile:]          —— 路径加载（背景图最常见）
//   4) MMImageLoader 那一层缓存                      —— 微信封装，命中率最高
//   5) WCAssetBundle / WBWebImage 的取图             —— 老版本，动态挂载
//
// 全部只做一件事：交给 JBTThemeManager 问「这张图要不要换」，换不了就透传原图。
// ============================================================

static BOOL JBTShouldHook(void) {
    JBTThemeManager *m = JBTThemeManager.shared;
    return m.enabled || m.learning;
}

// ---------- 1/2/3: UIImage ----------
%hook UIImage

+ (UIImage *)imageNamed:(NSString *)name {
    UIImage *orig = %orig;
    if (!name.length) return orig;
    JBTThemeManager *m = JBTThemeManager.shared;
    if (m.learning) [m recordResName:name className:@"UIImage"];
    if (!m.enabled) return orig;
    UIImage *t = [m imageForName:name];
    return t ?: orig;
}

+ (UIImage *)imageNamed:(NSString *)name inBundle:(NSBundle *)bundle compatibleWithTraitCollection:(UITraitCollection *)tc {
    UIImage *orig = %orig;
    if (!name.length) return orig;
    JBTThemeManager *m = JBTThemeManager.shared;
    if (m.learning) [m recordResName:name className:@"UIImage.bundle"];
    if (!m.enabled) return orig;
    UIImage *t = [m imageForName:name];
    return t ?: orig;
}

+ (UIImage *)imageWithContentsOfFile:(NSString *)path {
    UIImage *orig = %orig;
    if (!path.length) return orig;
    JBTThemeManager *m = JBTThemeManager.shared;
    NSString *fname = path.lastPathComponent;
    if (m.learning) [m recordResName:fname className:@"UIImage.file"];
    if (!m.enabled) return orig;
    UIImage *t = [m imageForName:fname];
    return t ?: orig;
}

%end

// ---------- 4: 微信自己的图片加载器（存在才挂） ----------
%group MMGroup
%hook MMImageLoader
+ (UIImage *)imageNamed:(NSString *)name {
    UIImage *orig = %orig;
    if (!name.length) return orig;
    JBTThemeManager *m = JBTThemeManager.shared;
    if (m.learning) [m recordResName:name className:@"MMImageLoader"];
    if (!m.enabled) return orig;
    UIImage *t = [m imageForName:name];
    return t ?: orig;
}
%end
%end

// ---------- 5: 动态挂载（类/方法存在性用 runtime 判定，绝不盲挂） ----------
typedef UIImage *(*JBTImgMsg)(id, SEL, NSString *);

static void JBTHookOptionalClass(const char *clsName, SEL sel, IMP replacement, IMP *orig) {
    Class c = objc_getClass(clsName);
    if (!c) { JBTLog(@"skip class %s (not found)", clsName); return; }
    Method m = class_getClassMethod(c, sel);
    BOOL isClassMethod = (m != NULL);
    if (!m) m = class_getInstanceMethod(c, sel);
    if (!m) { JBTLog(@"skip %s -%s (not found)", clsName, sel_getName(sel)); return; }
    if (isClassMethod)
        *orig = class_replaceMethod(object_getClass((id)c), sel, replacement, method_getTypeEncoding(m));
    else
        *orig = class_replaceMethod(c, sel, replacement, method_getTypeEncoding(m));
    JBTLog(@"hooked %s %s", clsName, sel_getName(sel));
}

static IMP gOrigWCAsset = NULL;
static UIImage *JBTWCAssetHook(id self, SEL _cmd, NSString *name) {
    UIImage *orig = gOrigWCAsset ? ((JBTImgMsg)gOrigWCAsset)(self, _cmd, name) : nil;
    if (!name.length) return orig;
    JBTThemeManager *m = JBTThemeManager.shared;
    if (m.learning) [m recordResName:name className:@"WCAsset"];
    if (!m.enabled) return orig;
    return [m imageForName:name] ?: orig;
}

// 底栏兜底重试：微信首屏渲染完才建底栏，固定几个时间点补上
static void JBTScheduleBottomBarRetries(void) {
    if (!JBTConfigBool(@"bottomBar")) return;
    NSArray<NSNumber *> *delays = @[@0.6, @1.6, @3.0, @5.0];
    for (NSNumber *d in delays) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [JBTBottomBar skinNow];
        });
    }
}

%ctor {
    @autoreleasepool {
        NSString *bid = JBTBundleID();
        JBTLog(@"ctor in %@ v%@", bid, JBTWeChatVersion());
        [JBTThemeManager.shared reload];
        if (JBTShouldHook()) {
            %init(MMGroup);
            JBTHookOptionalClass("WCAssetBundle", @selector(imageNamed:), (IMP)JBTWCAssetHook, &gOrigWCAsset);
            JBTHookOptionalClass("WBWebImage", @selector(imageNamed:), (IMP)JBTWCAssetHook, &gOrigWCAsset);
        }
        // 悬浮球：仅微信，且用户开关打开
        if ([bid isEqualToString:@"com.tencent.xin"] && JBTConfigBool(@"floatBall")) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [JBTThemeCenter showFloatBall];
            });
        }
        // 启动完成后刷新一次配置（设置面板可能刚改过）
        // 用通知而不是 hook 代理类：代理类名各版本不一，盲挂必然不触发
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
                [[JBTThemeManager shared] reload];
                JBTLog(@"didFinishLaunching -> theme=%@ enabled=%d",
                       JBTThemeManager.shared.current.name, JBTThemeManager.shared.enabled);
                JBTScheduleBottomBarRetries();
            }];

        // 底栏兜底：回前台 / 切 Tab 都补一次
        for (NSString *name in @[UIApplicationDidBecomeActiveNotification,
                                 @"UITabBarSelectionDidChangeNotification"]) {
            [[NSNotificationCenter defaultCenter] addObserverForName:name
                object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
                    JBTScheduleBottomBarRetries();
                }];
        }
    }
}