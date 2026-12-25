#import "JBTThemeCenter.h"
#import "JBTCommon.h"
#import "JBTTheme.h"
#import "JBTThemeManager.h"
#import "JBTImageUtil.h"
#import "JBTZip.h"

static UIWindow *gBallWindow = nil;
static UIButton *gBall = nil;

#pragma mark - 面板控制器

@interface JBTPanelVC : UITableViewController
@property (nonatomic, strong) NSArray *sections;
@property (nonatomic, strong) NSArray *themes;
@end

@implementation JBTPanelVC

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"季伯主题";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"关闭" style:UIBarButtonItemStyleDone target:self action:@selector(close)];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"刷新" style:UIBarButtonItemStylePlain target:self action:@selector(doReload)];
    [self rebuild];
}

- (void)close {
    [self.presentingViewController dismissViewControllerAnimated:YES completion:nil];
}

- (void)doReload {
    [JBTThemeManager.shared reload];
    [self rebuild];
    [self.tableView reloadData];
    JBTShowToast(@"已刷新");
}

- (void)rebuild {
    JBTThemeManager *m = JBTThemeManager.shared;
    self.themes = [m availableThemes];

    NSMutableArray *themeRows = [NSMutableArray array];
    NSString *curID = m.current.themeID ?: @"";
    for (JBTTheme *t in self.themes) {
        BOOL cur = [t.themeID isEqualToString:curID];
        NSString *title = [NSString stringWithFormat:@"%@  ·  %@", t.name,
                           t.author.length ? t.author : @"未知作者"];
        NSString *sub = [NSString stringWithFormat:@"图 %ld 张 / 色 %ld 项 / v%@",
                         (long)t.imageCount, (long)t.colorCount, t.version];
        [themeRows addObject:@{@"kind": @"theme", @"text": title, @"sub": sub,
                               @"check": @(cur), @"theme": t}];
    }
    if (!themeRows.count)
        [themeRows addObject:@{@"kind": @"info", @"text": @"还没装主题包",
                               @"sub": @"点下方「导入 .jbt 主题包」", @"check": @NO}];

    self.sections = @[
      @{@"title": @"状态", @"rows": @[
          @{@"kind": @"switch", @"text": @"启用主题", @"sub":
                m.current ? [NSString stringWithFormat:@"生效中：%@", m.current.name] : @"当前没有生效的主题",
            @"key": @"enabled", @"on": @(m.enabled)},
          @{@"kind": @"switch", @"text": @"按颜色染色", @"sub": @"主题包缺图时用 colors 表给原图染色",
            @"key": @"colorize", @"on": @(m.colorizeOn)},
          @{@"kind": @"switch", @"text": @"底栏图标兜底", @"sub":
                @"底栏不走资源名加载，靠这个按 UITabBar 结构贴图（建议开）",
            @"key": @"bottomBar", @"on": @(JBTConfigBool(@"bottomBar"))},
          @{@"kind": @"switch", @"text": @"微信内悬浮球", @"sub": @"重启微信后出现，点了开这个面板",
            @"key": @"floatBall", @"on": @(JBTConfigBool(@"floatBall"))},
      ]},
      @{@"title": [NSString stringWithFormat:@"主题包（%ld）", (unsigned long)self.themes.count],
        @"rows": themeRows},
      @{@"title": @"制作工具", @"rows": @[
          @{@"kind": @"switch", @"text": @"学习模式", @"sub":
                [NSString stringWithFormat:@"记录微信真实资源名，已记录 %lu 条",
                 (unsigned long)[m learnedEntries].count],
            @"key": @"learning", @"on": @(m.learning)},
          @{@"kind": @"action", @"text": @"导入 .jbt 主题包", @"sub": @"自动扫描 Documents / 主题目录", @"action": @"import"},
          @{@"kind": @"action", @"text": @"导出资源名清单", @"sub": @"照清单做 images/ 即可命中", @"action": @"export"},
          @{@"kind": @"action", @"text": @"导出当前主题为 .jbt", @"sub": @"改完重新打包", @"action": @"repack"},
          @{@"kind": @"action", @"text": @"清空已记录资源名", @"action": @"clearlearn"},
      ]},
      @{@"title": @"关于", @"rows": @[
          @{@"kind": @"info", @"text": @"季伯主题 1.0.0", @"sub": @"作者：季伯腾"},
          @{@"kind": @"info", @"text": @"微信版本", @"sub": JBTWeChatVersion()},
          @{@"kind": @"info", @"text": @"主题目录", @"sub": JBTThemesDir()},
      ]},
    ];
}

#pragma mark 数据源

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.sections.count; }

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return self.sections[s][@"title"];
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return [self.sections[s][@"rows"] count];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = self.sections[ip.section][@"rows"][ip.row];
    static NSString *cid = @"JBTCell";
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                          reuseIdentifier:cid];
    cell.textLabel.text = row[@"text"];
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    cell.detailTextLabel.text = row[@"sub"];
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.detailTextLabel.numberOfLines = 2;
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;

    NSString *kind = row[@"kind"];
    if ([kind isEqualToString:@"switch"]) {
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = [row[@"on"] boolValue];
        sw.tag = ip.section * 100 + ip.row;
        [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if ([row[@"check"] boolValue]) {
        cell.accessoryType = UITableViewCellAccessoryCheckmark;
        cell.textLabel.textColor = [UIColor colorWithRed:0.10 green:0.66 blue:0.40 alpha:1];
    } else {
        cell.textLabel.textColor = UIColor.labelColor;
    }
    return cell;
}

- (void)switchChanged:(UISwitch *)sw {
    JBTThemeManager *m = JBTThemeManager.shared;
    NSInteger sec = sw.tag / 100, rowIdx = sw.tag % 100;
    NSDictionary *row = self.sections[sec][@"rows"][rowIdx];
    NSString *key = row[@"key"];
    JBTConfigSet(key, @(sw.on));
    [m reload];
    if ([key isEqualToString:@"enabled"])
        JBTShowToast(sw.on ? (m.current ? @"主题已开启" : @"没有可用主题") : @"主题已关闭");
    [self rebuild];
    [self.tableView reloadData];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row = self.sections[ip.section][@"rows"][ip.row];
    NSString *kind = row[@"kind"];
    JBTThemeManager *m = JBTThemeManager.shared;

    if ([kind isEqualToString:@"theme"]) {
        JBTTheme *t = row[@"theme"];
        if ([m applyTheme:t]) {
            JBTShowToast([NSString stringWithFormat:@"已应用：%@", t.name]);
            [self rebuild];
            [self.tableView reloadData];
        } else {
            JBTShowToast(@"应用失败");
        }
        return;
    }
    NSString *action = row[@"action"];
    if (!action) return;

    if ([action isEqualToString:@"import"]) { [self actionImport]; }
    else if ([action isEqualToString:@"export"]) { [self actionExport]; }
    else if ([action isEqualToString:@"repack"]) { [self actionRepack]; }
    else if ([action isEqualToString:@"clearlearn"]) {
        [m clearLearned];
        JBTShowToast(@"已清空");
        [self rebuild]; [self.tableView reloadData];
    }
}

#pragma mark 动作

- (void)actionImport {
    NSMutableArray *found = [NSMutableArray array];
    NSArray *dirs = @[
        [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"],
        [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Inbox"],
        JBTDataDir(),
        JBTThemesDir(),
        @"/var/mobile/Documents",
        @"/var/mobile/Downloads",
    ];
    for (NSString *d in dirs) {
        for (NSString *k in [NSFileManager.defaultManager contentsOfDirectoryAtPath:d error:nil]) {
            NSString *low = k.lowercaseString;
            if ([low hasSuffix:@".jbt"] || [low hasSuffix:@".zip"])
                [found addObject:[d stringByAppendingPathComponent:k]];
        }
    }
    if (!found.count) {
        JBTShowToast(@"没找到 .jbt，先放进 /var/mobile/Documents");
        return;
    }
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *p in found) [names addObject:p.lastPathComponent];
    [names addObject:@"取消"];
    JBTSafePrompt(@"选择主题包", [NSString stringWithFormat:@"共 %lu 个", (unsigned long)found.count],
                  names, ^(int idx) {
        if (idx < 0 || idx >= (int)found.count) return;
        JBTTheme *t = [JBTTheme loadPack:found[idx]];
        if (!t) { JBTShowToast(@"包解析失败"); return; }
        if (!t.isValid) { JBTShowToast(@"包里没有可用资源"); return; }
        [JBTThemeManager.shared applyTheme:t];
        JBTShowToast([NSString stringWithFormat:@"导入成功：%@", t.name]);
        [self rebuild]; [self.tableView reloadData];
    });
}

- (void)actionExport {
    NSArray *arr = [JBTThemeManager.shared learnedEntries];
    if (!arr.count) {
        JBTShowToast(@"还没有记录，先打开「学习模式」用一会微信");
        return;
    }
    NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *p = [dir stringByAppendingPathComponent:@"微信资源名清单.txt"];
    if (![JBTThemeManager.shared exportLearnedTo:p]) { JBTShowToast(@"导出失败"); return; }
    JBTShowToast([NSString stringWithFormat:@"已导出 %lu 条到 Documents", (unsigned long)arr.count]);
    JBTLog(@"exported to %@", p);
}

- (void)actionRepack {
    JBTTheme *t = JBTThemeManager.shared.current;
    if (!t) { JBTShowToast(@"当前没有主题"); return; }
    NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *p = [dir stringByAppendingPathComponent:
                   [NSString stringWithFormat:@"%@-repack.jbt", t.themeID]];
    if ([t exportTo:p]) JBTShowToast([NSString stringWithFormat:@"已导出 %@", p.lastPathComponent]);
    else JBTShowToast(@"导出失败");
}

@end

#pragma mark - 对外

@implementation JBTThemeCenter

+ (BOOL)floatBallVisible { return gBallWindow != nil && !gBallWindow.hidden; }

+ (void)showFloatBall {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gBallWindow) { gBallWindow.hidden = NO; return; }
        UIWindowScene *sc = nil;
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
            if ([s isKindOfClass:UIWindowScene.class]) { sc = (UIWindowScene *)s; break; }
        UIWindow *w = sc ? [[UIWindow alloc] initWithWindowScene:sc]
                         : [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
        w.frame = CGRectMake(0, 0, 64, 64);
        w.windowLevel = UIWindowLevelAlert + 100;
        w.backgroundColor = UIColor.clearColor;
        w.rootViewController = [[UIViewController alloc] init];
        w.rootViewController.view.backgroundColor = UIColor.clearColor;
        w.hidden = NO;

        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(0, 0, 56, 56);
        b.layer.cornerRadius = 28;
        b.layer.masksToBounds = YES;
        b.layer.borderWidth = 2;
        b.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.9].CGColor;
        b.backgroundColor = [UIColor colorWithRed:0.12 green:0.68 blue:0.42 alpha:0.93];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:22];
        [b setTitle:@"主" forState:UIControlStateNormal];
        [b addTarget:self action:@selector(ballTapped) forControlEvents:UIControlEventTouchUpInside];
        [b addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                     action:@selector(ballPanned:)]];
        [w.rootViewController.view addSubview:b];

        CGSize scr = UIScreen.mainScreen.bounds.size;
        w.center = CGPointMake(scr.width - 40, scr.height * 0.42);
        gBallWindow = w; gBall = b;
    });
}

+ (void)hideFloatBall {
    dispatch_async(dispatch_get_main_queue(), ^{
        gBallWindow.hidden = YES;
        gBallWindow = nil; gBall = nil;
    });
}

+ (void)ballPanned:(UIPanGestureRecognizer *)g {
    UIView *v = g.view.superview;
    CGPoint t = [g translationInView:v];
    v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    [g setTranslation:CGPointZero inView:v];
    if (g.state == UIGestureRecognizerStateEnded) {
        CGSize scr = UIScreen.mainScreen.bounds.size;
        CGFloat x = v.center.x < scr.width / 2 ? 40 : scr.width - 40;
        CGFloat y = MAX(90, MIN(scr.height - 100, v.center.y));
        [UIView animateWithDuration:0.22 animations:^{ v.center = CGPointMake(x, y); }];
    }
}

+ (void)ballTapped { [self presentPanel]; }

+ (void)presentPanel {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *key = nil;
        for (UIWindow *w in UIApplication.sharedApplication.windows)
            if (w.isKeyWindow) { key = w; break; }
        if (!key) key = UIApplication.sharedApplication.windows.firstObject;
        UIViewController *top = key.rootViewController;
        while (top.presentedViewController) top = top.presentedViewController;
        if (!top) return;
        JBTPanelVC *vc = [[JBTPanelVC alloc] init];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [top presentViewController:nav animated:YES completion:nil];
    });
}

@end