#import "JBTThemeManager.h"
#import "JBTCommon.h"
#import "JBTImageUtil.h"
#import "JBTZip.h"

@interface JBTThemeManager ()
@property (nonatomic, strong) NSMutableDictionary *nameCache;   // norm -> rel 路径 or NSNull
@property (nonatomic, strong) NSMutableDictionary *learned;     // name -> @{cls,count}
@end

@implementation JBTThemeManager

+ (instancetype)shared {
    static JBTThemeManager *m = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        m = [[JBTThemeManager alloc] init];
        m.nameCache = [NSMutableDictionary dictionary];
        m.learned = [NSMutableDictionary dictionary];
        [m reload];
    });
    return m;
}

#pragma mark - 装载
- (void)reload {
    [self.nameCache removeAllObjects];
    [JBTImageUtil clearCache];

    self.enabled    = JBTConfigBool(@"enabled");
    self.learning   = JBTConfigBool(@"learning");
    self.colorizeOn = JBTConfigBool(@"colorize");

    NSString *tid = JBTConfigGet(@"themeID");
    if (![tid isKindOfClass:NSString.class] || !tid.length) { _current = nil; return; }

    NSString *dir = [JBTThemesDir() stringByAppendingPathComponent:tid];
    JBTTheme *t = [JBTTheme themeAtPath:dir];
    if (!t) { _current = nil; return; }
    if (!t.isValid) { _current = nil; return; }
    _current = t;
}

- (BOOL)applyTheme:(JBTTheme *)t {
    if (!t || !t.themeID.length) return NO;
    JBTConfigSet(@"themeID", t.themeID);
    JBTConfigSet(@"enabled", @YES);
    [self reload];
    return self.current != nil;
}

- (void)clearTheme {
    JBTConfigSet(@"enabled", @NO);
    JBTConfigSet(@"themeID", nil);
    _current = nil;
    [self.nameCache removeAllObjects];
    [JBTImageUtil clearCache];
}

#pragma mark - 核心：按资源名取图
- (UIImage *)imageForName:(NSString *)name {
    if (!self.enabled) return nil;
    if (![name isKindOfClass:NSString.class] || !name.length) return nil;

    // 学习模式：无论是否命中都记录
    if (self.learning) [self recordResName:name className:@"class-hook"];

    if (!self.current) return nil;

    NSString *norm = JBTNormalizeResName(name);
    if (!norm.length) return nil;

    // 缓存
    id cached = self.nameCache[norm];
    if (cached) {
        if (cached == NSNull.null) return nil;
        UIImage *img = [self.current imageForRelativePath:cached];
        if (img && self.colorizeOn) {
            UIColor *c = [self.current colorForKey:norm];
            if (c) img = [JBTImageUtil tint:img color:c blend:1];
        }
        return img;
    }

    // 1) 直查
    NSString *rel = self.current.imageMap[norm];

    // 2) 退化：去 _normal/_hl 后缀、去 assets_ 前缀
    if (!rel) {
        NSArray *suffixes = @[@"_normal", @"-normal", @"_selected", @"_sel", @"_hl", @"_highlighted"];
        NSString *base = norm;
        for (NSString *s in suffixes)
            if ([base hasSuffix:s]) { base = [base substringToIndex:base.length - s.length]; break; }
        rel = self.current.imageMap[base];
        if (!rel) {
            NSArray *prefixes = @[@"assets_", @"img_", @"pic_", @"new_", @"wx_"];
            for (NSString *p in prefixes)
                if ([base hasPrefix:p]) { rel = self.current.imageMap[[base substringFromIndex:p.length]]; break; }
        }
        if (!rel) {
            // 3) 模糊：主题包里有以该名开头/结尾的唯一项
            NSString *found = nil; int hits = 0;
            for (NSString *k in self.current.imageMap) {
                if ([k containsString:base]) { found = k; hits++; if (hits > 1) break; }
            }
            if (hits == 1) rel = self.current.imageMap[found];
        }
    }

    if (!rel) {
        self.nameCache[norm] = NSNull.null;   // 缓存未命中，避免反复查找
        return nil;
    }
    self.nameCache[norm] = rel;

    UIImage *img = [self.current imageForRelativePath:rel];
    if (!img) { self.nameCache[norm] = NSNull.null; return nil; }
    if (self.colorizeOn) {
        UIColor *c = [self.current colorForKey:norm];
        if (c) img = [JBTImageUtil tint:img color:c blend:1];
    }
    return img;
}

- (UIImage *)imageForName:(NSString *)name fallbackSize:(CGSize)size {
    UIImage *img = [self imageForName:name];
    if (img) return img;
    if (!self.enabled || !self.current || size.width <= 0) return nil;
    UIColor *c = [self.current colorForKey:name];
    if (!c) return nil;
    return [JBTImageUtil solidColor:c size:size radius:0];
}

#pragma mark - 颜色
- (UIColor *)colorForKey:(NSString *)key {
    if (!self.enabled || !self.current || !key.length) return nil;
    return [self.current colorForKey:key];
}

- (UIColor *)colorForKey:(NSString *)key fallback:(UIColor *)fb {
    UIColor *c = [self colorForKey:key];
    return c ?: fb;
}

#pragma mark - 学习模式
- (void)recordResName:(NSString *)name className:(NSString *)cls {
    if (!name.length) return;
    NSMutableDictionary *e = self.learned[name];
    if (!e) {
        e = [@{@"name": name, @"cls": cls ?: @"", @"count": @1} mutableCopy];
        self.learned[name] = e;
    } else {
        e[@"count"] = @([e[@"count"] integerValue] + 1);
        if (cls.length && ![e[@"cls"] containsString:cls]) {
            e[@"cls"] = [NSString stringWithFormat:@"%@,%@", e[@"cls"], cls];
        }
    }
}

- (NSArray<NSDictionary *> *)learnedEntries {
    return [self.learned.allValues sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"count"] compare:a[@"count"]];
    }];
}

- (BOOL)exportLearnedTo:(NSString *)path {
    NSArray *arr = [self learnedEntries];
    if (!arr.count) return NO;
    NSMutableString *txt = [NSMutableString string];
    [txt appendString:@"# 季伯主题 · 微信资源名清单\n"];
    [txt appendString:@"# 把下面 name 一列做成图片放进 images/ 目录，扩展名任意 png/jpg\n"];
    [txt appendString:@"# 格式：资源名<TAB>出现次数<TAB>来源类\n"];
    for (NSDictionary *e in arr)
        [txt appendFormat:@"%@\t%@\t%@\n", e[@"name"], e[@"count"], e[@"cls"]];
    NSData *d = [txt dataUsingEncoding:NSUTF8StringEncoding];
    return [d writeToFile:path atomically:YES];
}

- (void)clearLearned { [self.learned removeAllObjects]; }

#pragma mark - 主题列表
- (NSArray<JBTTheme *> *)availableThemes { return [JBTTheme scanThemes]; }

- (BOOL)importPackFrom:(NSString *)pathToJbt {
    JBTTheme *t = [JBTTheme loadPack:pathToJbt];
    return t != nil;
}

- (NSDictionary *)stats {
    JBTTheme *t = self.current;
    return @{
        @"enabled": @(self.enabled),
        @"theme": t.name ?: @"",
        @"author": t.author ?: @"",
        @"images": @(t.imageCount),
        @"colors": @(t.colorCount),
        @"learning": @(self.learning),
        @"learned": @(self.learned.count),
    };
}

@end