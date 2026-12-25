// 季伯主题 · 微信主题加载器 v1.0
// 只干一件事：把主题目录里的同名 PNG 顶掉微信的图标/界面图。
// 不含面板、不含增强功能。

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>
#import <stdlib.h>

#define WXT_DOMAIN  @"local.jiboteng.jibozhuti"
#define WXT_NOTIFY  "local.jiboteng.jibozhuti/changed"
// 候选主题根：无根/隐根的包会把 layout 装到 /var/jb 下，两个都要认
static NSString *const kWXTRoots[] = {
    @"/var/mobile/Library/WeChatTheme",
    @"/var/jb/var/mobile/Library/WeChatTheme",
};

// 底栏四宫格：按 UITabBar 顺序兜底时用
static NSString *const kTabAlias[4] = {@"tabbar_main", @"tabbar_contacts",
                                       @"tabbar_discover", @"tabbar_me"};

#pragma mark - 偏好

static NSString *WXTReadTheme(void) {
    CFPropertyListRef v = CFPreferencesCopyAppValue(CFSTR("theme"),
                                                    (__bridge CFStringRef)WXT_DOMAIN);
    return (__bridge_transfer NSString *)v;
}

static void WXTWriteTheme(NSString *name) {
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

#pragma mark - 主题状态

static NSString *gThemeDir;        // 当前主题目录，nil = 未选
static NSSet *gIndex;              // "png:名" / "Assets:名" 集合，避免每次摸磁盘
static NSMutableDictionary *gCache; // "名|暗色|scale" -> UIImage / NSNull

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

static void WXTRefresh(void) {
    @synchronized ([UIImage class]) {
        NSString *n = WXTReadTheme();
        gThemeDir = n.length ? [WXTBaseDir() stringByAppendingPathComponent:n] : nil;
        if (!gCache) gCache = [NSMutableDictionary dictionary];
        [gCache removeAllObjects];

        NSMutableSet *set = [NSMutableSet set];
        NSFileManager *fm = [NSFileManager defaultManager];
        for (NSString *dirName in @[@"png", @"Assets"]) {
            NSString *dir = [gThemeDir stringByAppendingPathComponent:dirName];
            for (NSString *f in [fm contentsOfDirectoryAtPath:dir error:nil]) {
                if (![f.pathExtension.lowercaseString isEqualToString:@"png"]) continue;
                [set addObject:[NSString stringWithFormat:@"%@:%@", dirName, WXTStrip(f)]];
            }
        }
        gIndex = set;
    }
}

// 按主题里的名字取图；名字不含扩展名。返回 nil 表示主题里没有
static UIImage *WXTResolve(NSString *name) {
    if (![name isKindOfClass:[NSString class]] || !name.length) return nil;
    if (!gThemeDir || !gIndex) return nil;
    if (!gCache) gCache = [NSMutableDictionary dictionary];

    BOOL dark = WXTDark();
    CGFloat scale = [UIScreen mainScreen].scale;
    NSString *key = [NSString stringWithFormat:@"%@|%d|%.0f", name, dark, scale];

    @synchronized ([UIImage class]) {
        id hit = gCache[key];
        if (hit) return (hit == [NSNull null]) ? nil : hit;

        NSArray<NSString *> *bases = dark ? @[[name stringByAppendingString:@"_Dark"], name] : @[name];
        NSArray<NSString *> *sufs  = (scale >= 3) ? @[@"@3x", @"@2x", @""] : @[@"@2x", @"@3x", @""];

        UIImage *img = nil;
        for (NSString *base in bases) {
            for (NSString *dirName in @[@"png", @"Assets"]) {
                NSString *indexKey = [NSString stringWithFormat:@"%@:%@", dirName, base];
                if (![gIndex containsObject:indexKey]) continue;
                for (NSString *suf in sufs) {
                    NSString *file = [base stringByAppendingFormat:@"%@.png", suf];
                    NSString *path = [[gThemeDir stringByAppendingPathComponent:dirName]
                                      stringByAppendingPathComponent:file];
                    NSData *data = [NSData dataWithContentsOfFile:path];
                    if (!data) continue;
                    CGFloat s = [suf isEqualToString:@"@3x"] ? 3.0
                              : ([suf isEqualToString:@"@2x"] ? 2.0 : 1.0);
                    img = [UIImage imageWithData:data scale:s];
                    break;
                }
                if (img) break;
            }
            if (img) break;
        }
        gCache[key] = img ?: (id)[NSNull null];
        return img;
    }
}

#pragma mark - 主题列表页

@interface WXTThemeListController : UIViewController <UITableViewDataSource, UITableViewDelegate>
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
    _folders = WXTThemeFolders();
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
    return [NSString stringWithFormat:
            @"主题目录：%@\n把主题文件夹（config.json 与 png/ 同级）放进去，选中后重启微信生效。",
            WXTBaseDir()];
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

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSString *folder = _folders[(NSUInteger)ip.row];
    WXTWriteTheme(folder);
    WXTRefresh();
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
    UIImage *hit = WXTResolve(name);
    if (hit) return hit;
    return %orig;
}

+ (UIImage *)imageNamed:(NSString *)name
               inBundle:(NSBundle *)bundle
compatibleWithTraitCollection:(UITraitCollection *)tc {
    UIImage *hit = WXTResolve(name);
    if (hit) return hit;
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

// 底栏兜底：微信底栏图标不走资源名加载，按 UITabBar 顺序贴图
static void WXTSkinTabBar(UIView *root) {
    if (!gThemeDir) return;
    NSMutableArray<UITabBar *> *bars = [NSMutableArray array];
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    while (stack.count && bars.count < 2) {
        UIView *v = stack.lastObject;
        [stack removeLastObject];
        if ([v isKindOfClass:[UITabBar class]]) [bars addObject:(UITabBar *)v];
        [stack addObjectsFromArray:v.subviews];
    }
    for (UITabBar *bar in bars) {
        NSArray<UITabBarItem *> *items = bar.items;
        if (items.count < 4) continue;
        for (NSUInteger i = 0; i < 4; i++) {
            UIImage *nor = WXTResolve(kTabAlias[i]);
            UIImage *sel = WXTResolve([kTabAlias[i] stringByAppendingString:@"HL"]);
            if (nor) items[i].image = [nor imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
            if (sel) items[i].selectedImage = [sel imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
        }
    }
}

%hook NewMainFrameViewController

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { WXTSkinTabBar(self.view); } @catch (__unused id e) {}
}

%end

%ctor {
    // 首次安装未选主题时，默认挂上随包内置的液态玻璃
    if (!WXTReadTheme().length) {
        NSString *builtin = @"LiquidGlass";
        NSString *dir = [WXTBaseDir() stringByAppendingPathComponent:builtin];
        if ([[NSFileManager defaultManager] fileExistsAtPath:
             [dir stringByAppendingPathComponent:@"config.json"]]) {
            WXTWriteTheme(builtin);
        }
    }
    WXTRefresh();
    int token = 0;
    notify_register_dispatch(WXT_NOTIFY, &token, dispatch_get_main_queue(), ^(int t) {
        WXTRefresh();
    });
}
