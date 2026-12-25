// 季伯主题 · 微信主题加载器 v1.0
// 只干一件事：把主题目录里的同名 PNG 顶掉微信的图标/界面图。
// 不含面板、不含增强功能。

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>
#import <stdlib.h>
#import <string.h>
#import <zlib.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <time.h>

#define WXT_DOMAIN  @"local.jiboteng.jibozhuti"
#define WXT_NOTIFY  "local.jiboteng.jibozhuti/changed"
// 候选主题根：无根/隐根的包会把 layout 装到 /var/jb 下，两个都要认
static NSString *const kWXTRoots[] = {
    @"/var/mobile/Library/WeChatTheme",
    @"/var/jb/var/mobile/Library/WeChatTheme",
};

static void WXTNoteName(NSString *name);
static void WXTFlushNames(void);

// 底栏四宫格：按 UITabBar 顺序兜底时用
static NSString *const kTabAlias[4] = {@"tabbar_main", @"tabbar_contacts",
                                       @"tabbar_discover", @"tabbar_me"};

#pragma mark - 偏好

static NSString *WXTStateFile(void);

static NSInteger gAsk = 0, gHit = 0, gIndexCount = 0;

static NSString *WXTReadTheme(void) {
    NSString *s = [NSString stringWithContentsOfFile:WXTStateFile()
                                            encoding:NSUTF8StringEncoding error:nil];
    s = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (s.length) return s;
    CFPropertyListRef v = CFPreferencesCopyAppValue(CFSTR("theme"),
                                                    (__bridge CFStringRef)WXT_DOMAIN);
    NSString *legacy = (__bridge_transfer NSString *)v;
    return legacy.length ? legacy : nil;
}

static void WXTWriteTheme(NSString *name) {
    if (name.length) {
        [[name stringByAppendingString:@"\n"] writeToFile:WXTStateFile()
                                                atomically:YES
                                                  encoding:NSUTF8StringEncoding
                                                     error:nil];
    }
    CFPreferencesSetAppValue(CFSTR("theme"),
                             (__bridge CFPropertyListRef)name,
                             (__bridge CFStringRef)WXT_DOMAIN);
    CFPreferencesAppSynchronize((__bridge CFStringRef)WXT_DOMAIN);
    notify_post(WXT_NOTIFY);
}

#pragma mark - 目录

// 优先真实数据分区，其次 /var/jb 前缀；都没有就退回微信沙盒 Documents/WeChatTheme
static NSString *WXTBaseDir(void) {
    static NSString *base;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        BOOL isDir = NO;
        for (size_t i = 0; i < sizeof(kWXTRoots) / sizeof(kWXTRoots[0]); i++) {
            if ([fm fileExistsAtPath:kWXTRoots[i] isDirectory:&isDir] && isDir) {
                base = kWXTRoots[i];
                break;
            }
        }
        if (!base) {
            NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,
                                                                  NSUserDomainMask, YES) firstObject];
            base = [docs stringByAppendingPathComponent:@"WeChatTheme"];
            [fm createDirectoryAtPath:base withIntermediateDirectories:YES attributes:nil error:nil];
        }
    });
    return base;
}

// ---------- 颜色层：weui_color*.xml 是微信 app 内资源，只能替换文件 ----------

static void WXTSwapColors(NSString *themeDir, BOOL restore) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *bundle = [[NSBundle mainBundle] bundlePath];
    for (NSString *f in @[@"weui_color.xml", @"weui_color_new.xml"]) {
        NSString *dst = [bundle stringByAppendingPathComponent:f];
        NSString *bak = [dst stringByAppendingString:@".jibo.bak"];
        if (![fm fileExistsAtPath:dst] && ![fm fileExistsAtPath:bak]) continue;

        if (restore) {
            if ([fm fileExistsAtPath:bak]) {
                [fm removeItemAtPath:dst error:nil];
                [fm copyItemAtPath:bak toPath:dst error:nil];
                [fm removeItemAtPath:bak error:nil];
            }
            continue;
        }
        if (!themeDir.length) continue;

        NSString *src = [themeDir stringByAppendingPathComponent:f];
        if (![fm fileExistsAtPath:src]) {                 // 配色放在子包里
            for (NSString *sub in [fm contentsOfDirectoryAtPath:themeDir error:nil]) {
                BOOL isDir = NO;
                NSString *d = [themeDir stringByAppendingPathComponent:sub];
                if (![fm fileExistsAtPath:d isDirectory:&isDir] || !isDir) continue;
                NSString *cand = [d stringByAppendingPathComponent:f];
                if ([fm fileExistsAtPath:cand]) { src = cand; break; }
            }
        }
        if (![fm fileExistsAtPath:src]) continue;
        if (![fm fileExistsAtPath:bak]) [fm copyItemAtPath:dst toPath:bak error:nil];
        NSData *data = [NSData dataWithContentsOfFile:src];
        if (data.length) [data writeToFile:dst atomically:YES];
    }
}

static void WXTRefresh(void);

static void WXTApplyTheme(NSString *name) {
    WXTWriteTheme(name);
    if (name.length) WXTSwapColors([WXTBaseDir() stringByAppendingPathComponent:name], NO);
    WXTRefresh();
}

static NSString *WXTStateFile(void) {
    return [WXTBaseDir() stringByAppendingPathComponent:@".selected"];
}

static NSArray<NSString *> *WXTThemeFolders(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *n in [fm contentsOfDirectoryAtPath:WXTBaseDir() error:nil]) {
        BOOL isDir = NO;
        NSString *dir = [WXTBaseDir() stringByAppendingPathComponent:n];
        if ([fm fileExistsAtPath:dir isDirectory:&isDir] && isDir) [out addObject:n];
    }
    return [out sortedArrayUsingSelector:@selector(localizedCompare:)];
}

static NSString *WXTThemeTitle(NSString *folder) {
    NSString *dir = [WXTBaseDir() stringByAppendingPathComponent:folder];
    NSData *d = [NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:@"config.json"]];
    if (d) {
        id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if ([j isKindOfClass:[NSDictionary class]]) {
            NSString *n = j[@"name"];
            if ([n isKindOfClass:[NSString class]] && n.length) return n;
        }
    }
    return folder;
}

#pragma mark - 主题包解包

static uint32_t WXTU32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}
static uint16_t WXTU16(const uint8_t *p) {
    return (uint16_t)((uint16_t)p[0] | ((uint16_t)p[1] << 8));
}

static NSData *WXTInflateRaw(const uint8_t *src, NSUInteger srcLen, NSUInteger hint) {
    if (!srcLen) return [NSData data];
    z_stream s;
    memset(&s, 0, sizeof(s));
    if (inflateInit2(&s, -MAX_WBITS) != Z_OK) return nil;

    NSUInteger cap = MAX(hint + 64, (NSUInteger)4096);
    NSMutableData *out = [NSMutableData dataWithLength:cap];
    s.next_in  = (Bytef *)src;
    s.avail_in = (uInt)srcLen;

    int rc = Z_OK;
    while (1) {
        s.next_out  = (Bytef *)out.mutableBytes + (out.length - cap);
        s.avail_out = (uInt)cap;
        rc = inflate(&s, Z_NO_FLUSH);
        if (rc == Z_STREAM_END) break;
        if (rc != Z_OK && rc != Z_BUF_ERROR) { inflateEnd(&s); return nil; }
        if (s.avail_out == 0) {                 // 缓冲写满，扩容继续
            [out increaseLengthBy:cap];
            continue;
        }
        if (s.avail_in == 0) break;
    }
    NSUInteger got = out.length - s.avail_out;
    inflateEnd(&s);
    [out setLength:got];
    return out;
}

// 只认 zip（store/deflate），也就是 .zip 与主题引擎的 .dat 同一种东西
static BOOL WXTUnzipTo(NSString *zipPath, NSString *destDir, NSString **errOut) {
    NSData *blob = [NSData dataWithContentsOfFile:zipPath];
    if (blob.length < 22) { if (errOut) *errOut = @"包是空的或读不出来"; return NO; }

    const uint8_t *b = (const uint8_t *)blob.bytes;
    NSUInteger n = blob.length;

    // 从尾部找中央目录结束记录
    NSInteger eocd = -1;
    NSUInteger scan = MIN(n, (NSUInteger)66560);
    for (NSUInteger i = 0; i + 4 <= scan; i++) {
        NSUInteger off = n - 4 - i;
        if (WXTU32(b + off) == 0x06054b50) { eocd = (NSInteger)off; break; }
    }
    if (eocd < 0) { if (errOut) *errOut = @"不是 zip/dat 包"; return NO; }

    uint16_t count = WXTU16(b + eocd + 10);
    uint32_t cdOff = WXTU32(b + eocd + 16);
    if (cdOff >= n) { if (errOut) *errOut = @"包结构损坏"; return NO; }

    NSFileManager *fm = [NSFileManager defaultManager];
    NSUInteger p = cdOff, done = 0;

    for (uint16_t k = 0; k < count; k++) {
        if (p + 46 > n || WXTU32(b + p) != 0x02014b50) break;
        uint16_t method  = WXTU16(b + p + 10);
        uint32_t csize   = WXTU32(b + p + 20);
        uint32_t usize   = WXTU32(b + p + 24);
        uint16_t nameLen = WXTU16(b + p + 28);
        uint16_t extraLen= WXTU16(b + p + 30);
        uint16_t cmtLen  = WXTU16(b + p + 32);
        uint32_t lho     = WXTU32(b + p + 42);
        if (p + 46 + nameLen > n) break;

        NSString *name = [[NSString alloc] initWithBytes:b + p + 46
                                                  length:nameLen
                                                encoding:NSUTF8StringEncoding];
        p += 46 + nameLen + extraLen + cmtLen;
        if (!name.length) continue;
        if ([name hasSuffix:@"/"]) continue;
        if ([name hasPrefix:@"__MACOSX"] || [name containsString:@".."]) continue;

        // 本地头定位真实数据
        if (lho + 30 > n || WXTU32(b + lho) != 0x04034b50) continue;
        uint32_t dataOff = lho + 30 + WXTU16(b + lho + 26) + WXTU16(b + lho + 28);
        if (dataOff + csize > n) continue;

        NSData *payload = nil;
        if (method == 0) {
            payload = [blob subdataWithRange:NSMakeRange(dataOff, csize)];
        } else if (method == 8) {
            payload = WXTInflateRaw(b + dataOff, csize, usize);
        }
        if (!payload) continue;

        NSString *dst = [destDir stringByAppendingPathComponent:name];
        [fm createDirectoryAtPath:[dst stringByDeletingLastPathComponent]
      withIntermediateDirectories:YES attributes:nil error:nil];
        if ([payload writeToFile:dst atomically:YES]) done++;
    }

    if (!done) { if (errOut) *errOut = @"包里没有可用文件"; return NO; }
    return YES;
}

// 包内可能套了一层目录：找出真正放 config.json 的那层
static NSInteger WXTPngCount(NSString *dir) {
    NSInteger n = 0;
    for (NSString *f in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil]) {
        if ([f.pathExtension.lowercaseString isEqualToString:@"png"]) n++;
    }
    return n;
}

// 真名包没有 config.json，只要有 PNG 平铺就算主题根
static NSString *WXTThemeRootIn(NSString *dir) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:[dir stringByAppendingPathComponent:@"config.json"]]) return dir;
    if (WXTPngCount(dir) > 0) return dir;

    NSString *best = nil; NSInteger bestN = 0;
    for (NSString *sub in [fm contentsOfDirectoryAtPath:dir error:nil]) {
        if ([sub hasPrefix:@"."] || [sub isEqualToString:@"__MACOSX"]) continue;
        NSString *d = [dir stringByAppendingPathComponent:sub];
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:d isDirectory:&isDir] || !isDir) continue;
        if ([fm fileExistsAtPath:[d stringByAppendingPathComponent:@"config.json"]]) return d;
        NSInteger n = WXTPngCount(d);
        if (n > bestN) { bestN = n; best = d; }
    }
    return best;
}

#pragma mark - 主题状态

static NSString *gThemeDir;          // 当前主题目录，nil = 未选
static NSMutableDictionary *gIndex;  // 名 -> {@"":path, @"@2x":path, @"@3x":path}
static NSMutableDictionary *gCache;  // "名|暗色|scale" -> UIImage / NSNull

// 老别名 -> 微信真实资源名（我们早期素材用别名，真名包用真名，两边都认）
static NSString *WXTAlias(NSString *name) {
    if (![name isKindOfClass:[NSString class]] || !name.length) return name;
    static NSDictionary *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{@"tabbar_main":            @"icons_outlined_chats",
                @"tabbar_mainHL":          @"icons_filled_chats",
                @"tabbar_contacts":        @"icons_outlined_contacts",
                @"tabbar_contactsHL":      @"icons_filled_contacts",
                @"tabbar_discover":        @"icons_outlined_discover",
                @"tabbar_discoverHL":      @"icons_filled_discover",
                @"tabbar_me":              @"icons_outlined_me",
                @"tabbar_meHL":            @"icons_filled_me"};
    });
    NSString *hit = map[name];
    return hit.length ? hit : name;
}

static BOOL WXTDark(void) {
    if (@available(iOS 13.0, *)) {
        if ([NSThread isMainThread]) {
            UIWindow *win = nil;
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                    if (w.isKeyWindow) { win = w; break; }
                }
                if (win) break;
            }
            if (win) return win.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
        }
        return UITraitCollection.currentTraitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    return NO;
}

static NSString *WXTStrip(NSString *file) {
    NSString *n = [file stringByDeletingPathExtension];
    if ([n hasSuffix:@"@3x"]) n = [n substringToIndex:n.length - 3];
    else if ([n hasSuffix:@"@2x"]) n = [n substringToIndex:n.length - 3];
    return n;
}

static NSString *WXTSuffix(NSString *file) {
    NSString *n = [file stringByDeletingPathExtension];
    if ([n hasSuffix:@"@3x"]) return @"@3x";
    if ([n hasSuffix:@"@2x"]) return @"@2x";
    return @"";
}

// 扫一个目录里的 png（不递归），同名的后来者覆盖，便于子目录当补丁用
static void WXTScanDir(NSString *dir, NSMutableDictionary *into) {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *f in [fm contentsOfDirectoryAtPath:dir error:nil]) {
        if (![f.pathExtension.lowercaseString isEqualToString:@"png"]) continue;
        if ([f containsString:@" ("]) continue;      // "xxx (1).png" 这种副本跳过
        NSString *name = WXTStrip(f);
        NSMutableDictionary *m = into[name];
        if (!m) { m = [NSMutableDictionary dictionary]; into[name] = m; }
        m[WXTSuffix(f)] = [dir stringByAppendingPathComponent:f];
    }
}

static void WXTRefresh(void) {
    @synchronized ([UIImage class]) {
        NSString *n = WXTReadTheme();
        gThemeDir = n.length ? [WXTBaseDir() stringByAppendingPathComponent:n] : nil;
        if (!gCache) gCache = [NSMutableDictionary dictionary];
        [gCache removeAllObjects];

        NSMutableDictionary *idx = [NSMutableDictionary dictionary];
        if (gThemeDir) {
            NSFileManager *fm = [NSFileManager defaultManager];
            // 1) 根目录：真实主题包就是平铺一堆真名 PNG
            WXTScanDir(gThemeDir, idx);
            // 2) 子目录：png / Assets 是老模板，其它名字当补丁层，后扫的覆盖先扫的
            NSMutableArray *subs = [[fm contentsOfDirectoryAtPath:gThemeDir error:nil] mutableCopy];
            [subs sortUsingSelector:@selector(localizedCompare:)];
            for (NSString *sub in subs) {
                BOOL isDir = NO;
                NSString *d = [gThemeDir stringByAppendingPathComponent:sub];
                if ([fm fileExistsAtPath:d isDirectory:&isDir] && isDir) WXTScanDir(d, idx);
            }
        }
        gIndex = idx;
        gIndexCount = (NSInteger)idx.count;
    }
}

// 按主题里的名字取图；返回 nil 表示主题里没有
static UIImage *WXTResolve(NSString *name) {
    if (![name isKindOfClass:[NSString class]] || !name.length) return nil;
    if (!gThemeDir || !gIndex) return nil;
    if (!gCache) gCache = [NSMutableDictionary dictionary];

    BOOL dark = WXTDark();
    CGFloat scale = [UIScreen mainScreen].scale;
    NSString *key = [NSString stringWithFormat:@"%@|%d|%.0f", name, dark, scale];
    gAsk++;

    @synchronized ([UIImage class]) {
        id hit = gCache[key];
        if (hit) return (hit == [NSNull null]) ? nil : hit;

        NSString *mapped = WXTAlias(name);
        NSArray<NSString *> *bases = dark ? @[[mapped stringByAppendingString:@"_Dark"],
                                             [name stringByAppendingString:@"_Dark"],
                                             mapped, name]
                                          : @[mapped, name];
        NSArray<NSString *> *sufs = (scale >= 3) ? @[@"@3x", @"@2x", @""] : @[@"@2x", @"@3x", @""];

        UIImage *img = nil;
        for (NSString *base in bases) {
            NSDictionary *m = gIndex[base];
            if (!m.count) continue;
            for (NSString *suf in sufs) {
                NSString *path = m[suf];
                if (!path) continue;
                NSData *data = [NSData dataWithContentsOfFile:path];
                if (!data) continue;
                CGFloat s = [suf isEqualToString:@"@3x"] ? 3.0
                          : ([suf isEqualToString:@"@2x"] ? 2.0 : 1.0);
                img = [UIImage imageWithData:data scale:s];
                break;
            }
            if (img) break;
        }
        if (img) gHit++;
        gCache[key] = img ?: (id)[NSNull null];
        return img;
    }
}

#pragma mark - 主题列表页

@interface WXTThemeListController : UIViewController <UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate>
@end

@implementation WXTThemeListController {
    UITableView *_table;
    NSArray<NSString *> *_folders;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"季伯主题";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _table.dataSource = self;
    _table.delegate = self;
    [self.view addSubview:_table];

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"重启微信"
                                       style:UIBarButtonItemStyleDone
                                      target:self
                                      action:@selector(wxt_restart)];
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"导入主题包"
                                       style:UIBarButtonItemStylePlain
                                      target:self
                                      action:@selector(wxt_import)];
    _folders = WXTThemeFolders();
}

#pragma mark 导入主题包

- (void)wxt_import {
    UIDocumentPickerViewController *picker = nil;
    if (@available(iOS 14.0, *)) {
        picker = [[UIDocumentPickerViewController alloc]
                  initForOpeningContentTypes:@[UTTypeZIP, UTTypeData]
                                      asCopy:YES];
    }
    if (!picker) return;
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {}

- (void)documentPicker:(UIDocumentPickerViewController *)controller
didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *src = urls.firstObject;
    if (!src) return;

    BOOL scoped = [src startAccessingSecurityScopedResource];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *err = nil;
    NSString *destName = nil;
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                     [NSString stringWithFormat:@"wxt-%d", (int)time(NULL)]];

    @try {
        [fm createDirectoryAtPath:tmp withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *zip  = [tmp stringByAppendingPathComponent:@"pack.zip"];
        NSString *raw  = [tmp stringByAppendingPathComponent:@"unpacked"];
        [fm createDirectoryAtPath:raw withIntermediateDirectories:YES attributes:nil error:nil];

        NSString *root = nil;
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:src.path isDirectory:&isDir] && isDir) {
            root = WXTThemeRootIn(src.path);
            if (!root) err = @"选的文件夹里没有主题图";
        } else if (![fm copyItemAtPath:src.path toPath:zip error:nil]) {
            err = @"包读不出来，先存到「我的 iPhone」再选";
        } else if (!WXTUnzipTo(zip, raw, &err)) {
            if (!err) err = @"不是 zip / dat 主题包";
        } else {
            root = WXTThemeRootIn(raw);
            if (!root) err = @"包里没有 PNG 素材，确认选的是主题包";
        }

        if (root) destName = [self wxt_installFrom:root];
        if (root && !destName) err = @"写入主题目录失败";
    } @catch (__unused NSException *e) {
        err = @"解包时出错";
    }
    [fm removeItemAtPath:tmp error:nil];
    if (scoped) [src stopAccessingSecurityScopedResource];

    if (destName) {
        WXTApplyTheme(destName);
        [self wxt_reload];
    }

    NSString *msg = destName ? [NSString stringWithFormat:@"已导入「%@」并选中，重启微信生效。",
                                WXTThemeTitle(destName)]
                             : (err ?: @"导入失败");
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:destName ? @"导入成功" : @"导入失败"
                                                              message:msg
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
    if (destName) {
        [ac addAction:[UIAlertAction actionWithTitle:@"重启微信" style:UIAlertActionStyleDestructive
                                             handler:^(UIAlertAction *a) { exit(0); }]];
    }
    [self presentViewController:ac animated:YES completion:nil];
}

// 把解出来的主题目录搬进主题根，返回新目录名
- (NSString *)wxt_installFrom:(NSString *)srcDir {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *name = [srcDir.lastPathComponent stringByDeletingPathExtension];
    if (!name.length || [name isEqualToString:@"unpacked"]) name = @"Imported";
    name = [name stringByReplacingOccurrencesOfString:@"/" withString:@"_"];

    NSString *dst = [WXTBaseDir() stringByAppendingPathComponent:name];
    if ([fm fileExistsAtPath:dst]) {
        dst = [WXTBaseDir() stringByAppendingPathComponent:
               [NSString stringWithFormat:@"%@-%d", name, (int)time(NULL)]];
    }
    if (![fm copyItemAtPath:srcDir toPath:dst error:nil]) return nil;

    // 真名包没有 config.json：补一份，主题名就用目录名
    NSString *cfg = [dst stringByAppendingPathComponent:@"config.json"];
    if (![fm fileExistsAtPath:cfg]) {
        NSDictionary *j = @{@"name": name,
                            @"auth": @"imported",
                            @"version": @"1.0"};
        NSData *d = [NSJSONSerialization dataWithJSONObject:j
                                                    options:NSJSONWritingPrettyPrinted
                                                      error:nil];
        [d writeToFile:cfg atomically:YES];
    }
    return dst.lastPathComponent;
}

- (void)wxt_reload {
    _folders = WXTThemeFolders();
    [_table reloadData];
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)_folders.count;
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return _folders.count ? @"可用主题" : nil;
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    NSString *cur = WXTReadTheme() ?: @"未选";
    return [NSString stringWithFormat:
            @"当前：%@\n目录：%@\n素材 %ld 个名字 · 微信请求 %ld 次 · 命中 %ld 次\n"
            @"左滑可删除主题。命中为 0 说明微信没走 imageNamed，请把这个数字发回。",
            cur, WXTBaseDir(),
            (long)gIndexCount, (long)gAsk, (long)gHit];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"t"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"t"];
    NSString *folder = _folders[(NSUInteger)ip.row];
    NSString *current = WXTReadTheme() ?: @"";
    BOOL active = [folder isEqualToString:current];
    cell.textLabel.text = WXTThemeTitle(folder);
    cell.detailTextLabel.text = folder;
    cell.accessoryType = active ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.textLabel.textColor = active ? [UIColor systemGreenColor] : [UIColor labelColor];
    return cell;
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv
trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    NSString *folder = _folders[(NSUInteger)ip.row];
    UIContextualAction *del = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleDestructive
                            title:@"删除"
                          handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        NSString *dir = [WXTBaseDir() stringByAppendingPathComponent:folder];
        BOOL ok = [[NSFileManager defaultManager] removeItemAtPath:dir error:nil];
        if (ok && [folder isEqualToString:(WXTReadTheme() ?: @"")]) {
            WXTSwapColors(nil, YES);
            [[NSFileManager defaultManager] removeItemAtPath:WXTStateFile() error:nil];
            CFPreferencesSetAppValue(CFSTR("theme"), NULL, (__bridge CFStringRef)WXT_DOMAIN);
            CFPreferencesAppSynchronize((__bridge CFStringRef)WXT_DOMAIN);
            notify_post(WXT_NOTIFY);
        }
        WXTRefresh();
        [self wxt_reload];
        done(ok);
    }];
    del.backgroundColor = [UIColor systemRedColor];
    return [UISwipeActionsConfiguration configurationWithActions:@[del]];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSString *folder = _folders[(NSUInteger)ip.row];
    WXTApplyTheme(folder);
    [self wxt_reload];

    UIAlertController *ac = [UIAlertController
        alertControllerWithTitle:@"已切换主题"
                         message:[NSString stringWithFormat:@"%@\n重启微信后生效。",
                                  WXTThemeTitle(folder)]
                  preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"稍后" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"重启微信" style:UIAlertActionStyleDestructive
                                         handler:^(UIAlertAction *a) { exit(0); }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)wxt_restart {
    exit(0);
}

@end

#pragma mark - 钩子

@interface NewSettingViewController : UIViewController
- (void)reloadTableData;
@end

@interface NewMainFrameViewController : UIViewController
@end

%hook UIImage

+ (UIImage *)imageNamed:(NSString *)name {
    WXTNoteName(name);
    UIImage *hit = WXTResolve(name);
    if (hit) return hit;
    return %orig;
}

+ (UIImage *)imageNamed:(NSString *)name
               inBundle:(NSBundle *)bundle
compatibleWithTraitCollection:(UITraitCollection *)tc {
    WXTNoteName(name);
    UIImage *hit = WXTResolve(name);
    if (hit) return hit;
    return %orig;
}

+ (UIImage *)imageWithContentsOfFile:(NSString *)path {
    NSString *f = path.lastPathComponent;
    if (f.length) {
        UIImage *hit = WXTResolve(WXTStrip(f));
        if (hit) return hit;
    }
    return %orig;
}

%end

// 设置入口：只有一行
%hook NewSettingViewController

- (void)reloadTableData {
    %orig;
    @try {
        Ivar iv = class_getInstanceVariable([self class], "m_tableViewMgr");
        id mgr = iv ? object_getIvar(self, iv) : nil;
        Class secCls  = objc_getClass("WCTableViewSectionManager");
        Class cellCls = objc_getClass("WCTableViewNormalCellManager");
        if (!mgr || !secCls || !cellCls) return;

        id sec = ((id (*)(id, SEL))objc_msgSend)(secCls, NSSelectorFromString(@"sectionInfoDefaut"));
        if (!sec) return;

        SEL withValue = NSSelectorFromString(@"normalCellForSel:target:title:rightValue:accessoryType:");
        id cell = nil;
        if ([cellCls respondsToSelector:withValue]) {
            NSString *cur = WXTReadTheme();
            cell = ((id (*)(id, SEL, SEL, id, id, id, long))objc_msgSend)(
                cellCls, withValue, NSSelectorFromString(@"wxt_openThemes"), self,
                @"季伯主题", cur.length ? WXTThemeTitle(cur) : @"未选择", 1L);
        }
        if (!cell) {
            cell = ((id (*)(id, SEL, SEL, id, id, long))objc_msgSend)(
                cellCls,
                NSSelectorFromString(@"normalCellForSel:target:title:accessoryType:"),
                NSSelectorFromString(@"wxt_openThemes"), self, @"季伯主题", 1L);
        }
        if (!cell) return;

        ((void (*)(id, SEL, id))objc_msgSend)(sec, NSSelectorFromString(@"addCell:"), cell);
        ((void (*)(id, SEL, id, long))objc_msgSend)(mgr, NSSelectorFromString(@"insertSection:At:"), sec, 0L);

        id tv = ((id (*)(id, SEL))objc_msgSend)(mgr, NSSelectorFromString(@"getTableView"));
        if (tv) ((void (*)(id, SEL))objc_msgSend)(tv, NSSelectorFromString(@"reloadData"));
    } @catch (__unused id e) {}
}

%new
- (void)wxt_openThemes {
    WXTThemeListController *vc = [[WXTThemeListController alloc] init];
    [self.navigationController pushViewController:vc animated:YES];
}

%end

// ---------- 底栏：真名替换没命中时，按视图结构兜底 ----------

static NSArray<UIView *> *WXTAllSubviews(UIView *root) {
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

static BOOL WXTIsOn(UIView *v, UIView *bar) {
    for (UIView *cur = v; cur && cur != bar; cur = cur.superview) {
        if ([cur isKindOfClass:[UIControl class]] && ((UIControl *)cur).selected) return YES;
        id sel = nil;
        @try { sel = [cur valueForKey:@"selected"]; } @catch (__unused id e) {}
        if ([sel respondsToSelector:@selector(boolValue)] && [sel boolValue]) return YES;
    }
    return NO;
}

// 把槽里所有 UIImageView 都换成我们的图：只换一个会出现"半套"
static BOOL WXTPaintSlot(UIView *slot, UIImage *img) {
    if (!img) return NO;
    BOOL hit = NO;
    UIImage *ready = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    for (UIView *v in WXTAllSubviews(slot)) {
        if (![v isKindOfClass:[UIImageView class]]) continue;
        UIImageView *iv = (UIImageView *)v;
        if (iv.image != ready) {
            iv.image = ready;
            iv.contentMode = UIViewContentModeScaleAspectFit;
        }
        hit = YES;
    }
    if ([slot isKindOfClass:[UIButton class]]) {
        UIButton *b = (UIButton *)slot;
        [b setImage:ready forState:UIControlStateNormal];
        [b setImage:ready forState:UIControlStateSelected];
        hit = YES;
    }
    return hit;
}

static BOOL WXTSkinBar(UIView *bar) {
    if ([bar isKindOfClass:[UITabBar class]]) {
        NSArray<UITabBarItem *> *items = ((UITabBar *)bar).items;
        if (items.count < 4) return NO;
        for (NSUInteger i = 0; i < 4; i++) {
            UIImage *nor = WXTResolve(kTabAlias[i]);
            UIImage *sel = WXTResolve([kTabAlias[i] stringByAppendingString:@"HL"]);
            if (nor) items[i].image = [nor imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
            if (sel) items[i].selectedImage = [sel imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
        }
        return YES;
    }
    if (bar.subviews.count != 4) return NO;

    BOOL any = NO;
    for (NSUInteger i = 0; i < 4; i++) {
        UIView *slot = bar.subviews[i];
        BOOL on = WXTIsOn(slot, bar);
        UIImage *img = WXTResolve(on ? [kTabAlias[i] stringByAppendingString:@"HL"] : kTabAlias[i]);
        if (!img) img = WXTResolve(kTabAlias[i]);
        if (WXTPaintSlot(slot, img)) any = YES;
    }
    return any;
}

static BOOL WXTSkinBottomBar(void) {
    if (!gThemeDir) return NO;
    UIWindow *win = nil;
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (w.isKeyWindow) { win = w; break; }
            if (!win) win = w;
        }
    }
    if (!win) return NO;

    CGFloat sw = win.bounds.size.width, sh = win.bounds.size.height;
    for (UIView *v in WXTAllSubviews(win)) {
        if (v.hidden || v.alpha < 0.05) continue;
        CGRect f = [v convertRect:v.bounds toView:win];
        if (f.size.width < sw * 0.9) continue;
        if (f.size.height < 36 || f.size.height > 110) continue;
        if (CGRectGetMaxY(f) < sh - 60) continue;
        if (WXTSkinBar(v)) return YES;
    }
    return NO;
}

// 图片名采集：把微信请求过的名字落盘，方便后续补素材
static NSMutableOrderedSet *gSeen;
static NSInteger gSeenDirty = 0;

static void WXTNoteName(NSString *name) {
    if (![name isKindOfClass:[NSString class]] || !name.length || name.length > 60) return;
    if (!gSeen) gSeen = [NSMutableOrderedSet orderedSet];
    if (gSeen.count >= 6000) return;
    if (![gSeen containsObject:name]) { [gSeen addObject:name]; gSeenDirty++; }
}

static void WXTFlushNames(void) {
    if (!gSeen.count || !gSeenDirty) return;
    NSMutableString *s2 = [NSMutableString string];
    for (NSString *n in gSeen) [s2 appendFormat:@"%@\n", n];
    [s2 writeToFile:[WXTBaseDir() stringByAppendingPathComponent:@"微信请求的图片名.txt"]
         atomically:YES encoding:NSUTF8StringEncoding error:nil];
    gSeenDirty = 0;
}

%ctor {
    // 没选过主题时，自动认领主题目录里第一个可用的（主题包由设置页导入）
    if (!WXTReadTheme().length) {
        for (NSString *f in WXTThemeFolders()) {
            NSString *cfg = [[WXTBaseDir() stringByAppendingPathComponent:f]
                             stringByAppendingPathComponent:@"config.json"];
            if ([[NSFileManager defaultManager] fileExistsAtPath:cfg]) {
                WXTWriteTheme(f);
                break;
            }
        }
    }
    if (WXTReadTheme().length) {
        WXTSwapColors([WXTBaseDir() stringByAppendingPathComponent:WXTReadTheme()], NO);
    }
    WXTRefresh();
    int token = 0;
    notify_register_dispatch(WXT_NOTIFY, &token, dispatch_get_main_queue(), ^(int t) {
        WXTRefresh();
    });
    // 每 6 秒把微信请求过的图片名刷到文件，方便后续补素材
    dispatch_source_t t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                                 dispatch_get_main_queue());
    dispatch_source_set_timer(t, dispatch_time(DISPATCH_TIME_NOW, 6ull * NSEC_PER_SEC),
                              6ull * NSEC_PER_SEC, NSEC_PER_SEC);
    dispatch_source_set_event_handler(t, ^{
        if ([UIApplication sharedApplication].applicationState == UIApplicationStateActive) {
            if (gHit == 0) @try { WXTSkinBottomBar(); } @catch (__unused id e) {}
        }
        WXTFlushNames();
    });
    dispatch_resume(t);
}
