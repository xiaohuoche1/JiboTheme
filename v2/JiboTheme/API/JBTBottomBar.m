#import "JBTBottomBar.h"
#import "JBTCommon.h"
#import "JBTThemeManager.h"
#import "JBTTheme.h"

// 兜底时按槽位索引取图（真名查不到就用短名 tabbar_*）
static NSString *const JBTTokenNor[4] = {@"tab.index0", @"tab.index1", @"tab.index2", @"tab.index3"};
static NSString *const JBTTokenSel[4] = {@"tab.index0.sel", @"tab.index1.sel",
                                         @"tab.index2.sel", @"tab.index3.sel"};

@implementation JBTBottomBar

+ (BOOL)enabled {
    return JBTConfigBool(@"bottomBar");
}

+ (void)reset {
    // 无内部状态需要清；保留接口，将来加缓存时用
}

#pragma mark - 取图：逻辑名 -> 图

// 依次试 逻辑名 -> 别名数组里的每个真名
+ (UIImage *)resolveToken:(NSString *)token {
    JBTThemeManager *m = JBTThemeManager.shared;
    if (!m.enabled || !m.current) return nil;

    // 1) 主题包里直接按逻辑名注册的
    NSArray *aliases = JBTResourceAliases()[token];
    if (aliases.count) {
        for (NSString *real in aliases) {
            UIImage *img = [m imageForName:real];
            if (img) return img;
        }
    }
    // 2) 逻辑名本身当资源名
    UIImage *img = [m imageForName:token];
    if (img) return img;
    // 3) 最末兜底：把点换成下划线（tab.index0 -> tab_index0）
    return [m imageForName:[token stringByReplacingOccurrencesOfString:@"." withString:@"_"]];
}

#pragma mark - 视图遍历

static NSArray<UIView *> *JBTAllSubviews(UIView *root) {
    NSMutableArray *out = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root];
    while (stack.count) {
        UIView *v = stack.lastObject;
        [stack removeLastObject];
        [out addObject:v];
        if (v.subviews.count) [stack addObjectsFromArray:v.subviews];
    }
    return out;
}

static UIWindow *JBTKeyWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (!fallback) fallback = w;
            if (w.isKeyWindow) return w;
        }
    }
    return fallback;
}

// 该视图是否处于选中态：往上找 UIControl.selected 或 KVC selected
static BOOL JBTIsSelected(UIView *v, UIView *bar) {
    for (UIView *cur = v; cur && cur != bar; cur = cur.superview) {
        if ([cur isKindOfClass:UIControl.class] && ((UIControl *)cur).selected) return YES;
        id sel = nil;
        @try { sel = [cur valueForKey:@"selected"]; } @catch (__unused id e) {}
        if ([sel respondsToSelector:@selector(boolValue)] && [sel boolValue]) return YES;
    }
    return NO;
}

// 槽里所有 UIImageView 都换成同一张（只换一个会"半套"）
static BOOL JBTPaintSlot(UIView *slot, UIImage *img) {
    if (!img) return NO;
    UIImage *ready = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    BOOL hit = NO;
    for (UIView *v in JBTAllSubviews(slot)) {
        if (![v isKindOfClass:UIImageView.class]) continue;
        UIImageView *iv = (UIImageView *)v;
        if (iv.image != ready) {
            iv.image = ready;
            iv.contentMode = UIViewContentModeScaleAspectFit;
        }
        hit = YES;
    }
    if ([slot isKindOfClass:UIButton.class]) {
        UIButton *b = (UIButton *)slot;
        [b setImage:ready forState:UIControlStateNormal];
        [b setImage:ready forState:UIControlStateSelected];
        hit = YES;
    }
    return hit;
}

#pragma mark - 主流程

+ (BOOL)skinNow {
    JBTThemeManager *m = JBTThemeManager.shared;
    if (!m.enabled || !m.current) return NO;
    if (![self enabled]) return NO;

    UIWindow *win = JBTKeyWindow();
    if (!win) return NO;

    CGFloat sw = win.bounds.size.width;
    CGFloat sh = win.bounds.size.height;

    // ---- 路线 A：真 UITabBar ----
    for (UIView *v in JBTAllSubviews(win)) {
        if (![v isKindOfClass:UITabBar.class]) continue;
        UITabBar *bar = (UITabBar *)v;
        if (bar.hidden || bar.alpha < 0.05) continue;
        NSArray<UITabBarItem *> *items = bar.items;
        if (items.count < 4) continue;

        BOOL any = NO;
        for (NSUInteger i = 0; i < 4; i++) {
            UIImage *nor = [self resolveToken:JBTTokenNor[i]];
            UIImage *sel = [self resolveToken:JBTTokenSel[i]];
            if (nor) {
                items[i].image = [nor imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
                any = YES;
            }
            if (sel) {
                items[i].selectedImage = [sel imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
            } else if (nor) {
                items[i].selectedImage = [nor imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
            }
        }
        if (any) {
            JBTLog(@"bottomBar: UITabBar 路线命中 %lu 项", (unsigned long)items.count);
            return YES;
        }
    }

    // ---- 路线 B：自绘底栏，按几何找 ----
    for (UIView *v in JBTAllSubviews(win)) {
        if (v.hidden || v.alpha < 0.05) continue;
        CGRect f = [v convertRect:v.bounds toView:win];
        if (f.size.width < sw * 0.9) continue;
        if (f.size.height < 36 || f.size.height > 110) continue;
        if (CGRectGetMaxY(f) < sh - 60) continue;
        if (v.subviews.count != 4) continue;

        BOOL any = NO;
        for (NSUInteger i = 0; i < 4; i++) {
            UIView *slot = v.subviews[i];
            BOOL on = JBTIsSelected(slot, v);
            UIImage *img = [self resolveToken:(on ? JBTTokenSel[i] : JBTTokenNor[i])];
            if (!img) img = [self resolveToken:JBTTokenNor[i]];
            if (JBTPaintSlot(slot, img)) any = YES;
        }
        if (any) {
            JBTLog(@"bottomBar: 自绘路线命中 y=%.0f h=%.0f", f.origin.y, f.size.height);
            return YES;
        }
    }
    return NO;
}

@end