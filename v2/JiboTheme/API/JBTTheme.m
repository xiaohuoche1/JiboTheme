#import "JBTTheme.h"
#import "JBTZip.h"
#import "JBTCommon.h"

NSString *const JBTManifestName = @"manifest.json";
NSString *const JBTFormatID = @"jbt";

NSString *JBTNormalizeResName(NSString *name) {
    if (![name isKindOfClass:NSString.class] || !name.length) return @"";
    NSString *s = name.lastPathComponent;
    s = [s stringByDeletingPathExtension];                 // 去扩展名
    // 去 @2x/@3x/@1x
    NSRange at = [s rangeOfString:@"@" options:NSBackwardsSearch];
    if (at.location != NSNotFound && at.location > 0) {
        NSString *tail = [s substringFromIndex:at.location + 1];
        if (tail.length <= 2 && [[tail lowercaseString] hasSuffix:@"x"]) {
            s = [s substringToIndex:at.location];
        }
    }
    // 去 ~iphone / ~ipad
    NSRange til = [s rangeOfString:@"~"];
    if (til.location != NSNotFound && til.location > 0) s = [s substringToIndex:til.location];
    return [s lowercaseString];
}

// 逻辑名 -> 微信里可能出现的资源名（不同版本命名有差异，全列上）
// 注：底栏真名 icons_outlined_chats 等来自真机验证，
//     ChatBubble_Self / TabBar_MainFrame_* 等是官方 Assets 命名，两套都认。
NSDictionary *JBTResourceAliases(void) {
    static NSDictionary *d = nil;
    if (d) return d;
    d = @{
      // ---- 底部 Tab（真名优先，Asset 名兼容）----
      @"tab.wechat":        @[@"icons_outlined_chats", @"icons_filled_chats",
                              @"TabBar_MainFrame_1", @"tabbar_main", @"tabbar_mainframe"],
      @"tab.wechat.sel":    @[@"icons_filled_chats", @"icons_outlined_chats_Selected",
                              @"TabBar_MainFrame_1_Selected", @"tabbar_mainHL"],
      @"tab.contacts":      @[@"icons_outlined_contacts", @"icons_filled_contacts",
                              @"TabBar_MainFrame_2", @"tabbar_contacts"],
      @"tab.contacts.sel":  @[@"icons_filled_contacts", @"TabBar_MainFrame_2_Selected",
                              @"tabbar_contactsHL"],
      @"tab.discover":      @[@"icons_outlined_discover", @"icons_filled_discover",
                              @"TabBar_MainFrame_3", @"tabbar_discover"],
      @"tab.discover.sel":  @[@"icons_filled_discover", @"TabBar_MainFrame_3_Selected",
                              @"tabbar_discoverHL"],
      @"tab.me":            @[@"icons_outlined_me", @"icons_filled_me",
                              @"TabBar_MainFrame_4", @"tabbar_me"],
      @"tab.me.sel":        @[@"icons_filled_me", @"TabBar_MainFrame_4_Selected",
                              @"tabbar_meHL"],
      @"tab.badge":         @[@"TabBar_Badge", @"tabbar_badge"],
      // 兜底用的短名（只在 UITabBar 层用）
      @"tab.index0":        @[@"tabbar_main"],
      @"tab.index0.sel":    @[@"tabbar_mainHL"],
      @"tab.index1":        @[@"tabbar_contacts"],
      @"tab.index1.sel":    @[@"tabbar_contactsHL"],
      @"tab.index2":        @[@"tabbar_discover"],
      @"tab.index2.sel":    @[@"tabbar_discoverHL"],
      @"tab.index3":        @[@"tabbar_me"],
      @"tab.index3.sel":    @[@"tabbar_meHL"],

      // ---- 导航栏 / 通用 ----
      @"nav.back":          @[@"NavigationBar_BackButton", @"nav_bar_back"],
      @"nav.back.hl":       @[@"NavigationBar_BackButton_HL", @"nav_bar_back_hl"],
      @"nav.more":          @[@"NavigationBar_MoreButton", @"nav_bar_more"],
      @"nav.close":         @[@"NavigationBar_CloseButton", @"nav_bar_close"],
      @"nav.background":    @[@"NavigationBar_Background", @"nav_bar_background"],
      @"nav.bar":           @[@"NavigationBar_Background", @"nav_bar_background"],
      @"nav.tint":          @[@"NavigationBar_Tint", @"nav_bar_tint", @"NavigationBar_BackButton"],
      @"tab.bar":           @[@"TabBar_Background", @"tabbar_background"],
      @"tab.tint":          @[@"TabBar_Tint", @"tabbar_tint"],
      @"tab.tint.unselected": @[@"TabBar_Tint_Normal", @"tabbar_tint_normal"],
      @"cell.background":   @[@"Cell_Background", @"cell_background"],
      @"cell.separator":    @[@"Cell_Separator", @"cell_separator"],
      @"me.header":         @[@"Me_Header_Background", @"me_header_bg"],
      @"search.bar":        @[@"SearchBar_Background", @"search_bar_bg"],
      @"search.icon":       @[@"SearchBar_SearchIcon", @"search_bar_icon"],

      // ---- 聊天页 ----
      @"chat.background":   @[@"ChatBackground", @"chat_background"],
      @"chat.bubble.self":  @[@"ChatBubble_Self", @"chat_bubble_self", @"SenderBg_Text"],
      @"chat.bubble.other": @[@"ChatBubble_Other", @"chat_bubble_other", @"ReceiverBg_Text"],
      @"chat.bubble.tail":  @[@"ChatBubble_Tail", @"chat_bubble_tail"],
      @"chat.input.bg":     @[@"ChatInput_Background", @"chat_input_bg"],
      @"chat.input.voice":  @[@"ChatInput_VoiceButton", @"chat_input_voice"],
      @"chat.input.emoji":  @[@"ChatInput_EmojiButton", @"chat_input_emoji"],
      @"chat.input.more":   @[@"ChatInput_MoreButton", @"chat_input_more"],
      @"chat.input.plus":   @[@"ChatInput_PlusButton", @"chat_input_plus"],
      @"chat.avatar.frame": @[@"ChatAvatar_Frame", @"avatar_frame"],

      // ---- 通讯录 / 我 ----
      @"contacts.cell.bg":  @[@"Contacts_Cell_Background", @"contacts_cell_bg"],
      @"me.header.bg":      @[@"Me_Header_Background", @"me_header_bg"],
      @"me.qrcode":         @[@"Me_MyQRCode", @"me_qrcode"],
      @"me.avatar":         @[@"Me_Avatar", @"me_avatar"],

      // ---- 朋友圈 ----
      @"sns.cover":         @[@"Sns_Cover", @"sns_cover"],
      @"sns.background":    @[@"Sns_Background", @"sns_background"],

      // ---- 登录 / 启动 ----
      @"launch.background": @[@"Launch_Background", @"launch_bg"],
      @"login.background":  @[@"Login_Background", @"login_bg"],
      @"login.button":      @[@"Login_Button", @"login_button"],

      // ---- 图标 ----
      @"icon.app":          @[@"AppIcon", @"Icon60"],
      @"icon.discover":     @[@"Discover_Icon_Moments", @"discover_moments"],
    };
    return d;
}

@implementation JBTTheme

#pragma mark - 加载
+ (instancetype)themeAtPath:(NSString *)dir {
    if (!dir.length) return nil;
    NSString *mf = [dir stringByAppendingPathComponent:JBTManifestName];
    NSData *md = [NSData dataWithContentsOfFile:mf];
    NSDictionary *man = nil;
    if (md) {
        man = [NSJSONSerialization JSONObjectWithData:md options:0 error:nil];
        if (![man isKindOfClass:NSDictionary.class]) man = nil;
    }
    if (!man) {
        NSString *pp = [dir stringByAppendingPathComponent:@"manifest.plist"];
        man = [NSDictionary dictionaryWithContentsOfFile:pp];
    }
    if (![man isKindOfClass:NSDictionary.class]) return nil;

    JBTTheme *t = [[JBTTheme alloc] init];
    t.rootPath = dir;
    t.manifest = man;
    t.themeID = man[@"id"] ?: dir.lastPathComponent;
    t.name    = man[@"name"] ?: t.themeID;
    t.author  = man[@"author"] ?: @"";
    t.version = man[@"version"] ?: @"1.0.0";
    t.desc    = man[@"desc"] ?: man[@"description"] ?: @"";

    NSString *cover = man[@"cover"];
    if ([cover isKindOfClass:NSString.class] && cover.length) {
        NSString *full = [dir stringByAppendingPathComponent:cover];
        if ([NSFileManager.defaultManager fileExistsAtPath:full]) t.coverPath = full;
    }
    if (!t.coverPath) {
        NSString *imgDir = [dir stringByAppendingPathComponent:@"images"];
        for (NSString *k in [NSFileManager.defaultManager contentsOfDirectoryAtPath:imgDir error:nil]) {
            if ([k hasSuffix:@".png"] || [k hasSuffix:@".jpg"]) {
                t.coverPath = [imgDir stringByAppendingPathComponent:k]; break;
            }
        }
    }

    // ---- imageMap ----
    NSMutableDictionary *im = [NSMutableDictionary dictionary];
    // 1) manifest.images: { 资源名或逻辑名 : 相对路径 }
    id mi = man[@"images"];
    if ([mi isKindOfClass:NSDictionary.class]) {
        for (NSString *k in mi) {
            NSString *v = mi[k];
            if (![v isKindOfClass:NSString.class]) continue;
            NSString *norm = JBTNormalizeResName(k);
            if (norm.length) im[norm] = v;
            NSArray *ali = JBTResourceAliases()[k];
            for (NSString *a in ali) im[JBTNormalizeResName(a)] = v;
        }
    }
    // 2) images/ 目录下的文件，按文件名本身作为资源名
    NSString *imgDir = [dir stringByAppendingPathComponent:@"images"];
    NSArray *files = [NSFileManager.defaultManager contentsOfDirectoryAtPath:imgDir error:nil];
    NSArray *okExt = @[@"png", @"jpg", @"jpeg", @"gif", @"webp", @"heic"];
    for (NSString *f in files) {
        if ([f hasPrefix:@"."]) continue;
        NSString *ext = f.pathExtension.lowercaseString;
        if (![okExt containsObject:ext]) continue;
        NSString *rel = [@"images" stringByAppendingPathComponent:f];
        NSString *norm = JBTNormalizeResName(f);
        if (norm.length && !im[norm]) im[norm] = rel;
        NSArray *ali = JBTResourceAliases()[norm];
        for (NSString *a in ali) {
            NSString *nk = JBTNormalizeResName(a);
            if (nk.length && !im[nk]) im[nk] = rel;
        }
    }
    t.imageMap = im;

    // ---- colorMap ----
    NSMutableDictionary *cm = [NSMutableDictionary dictionary];
    id mc = man[@"colors"];
    if ([mc isKindOfClass:NSDictionary.class]) {
        for (NSString *k in mc)
            if ([mc[k] isKindOfClass:NSString.class]) cm[k.lowercaseString] = mc[k];
    }
    NSString *cj = [dir stringByAppendingPathComponent:@"colors.json"];
    NSData *cjd = [NSData dataWithContentsOfFile:cj];
    if (cjd) {
        id obj = [NSJSONSerialization JSONObjectWithData:cjd options:0 error:nil];
        if ([obj isKindOfClass:NSDictionary.class])
            for (NSString *k in obj)
                if ([obj[k] isKindOfClass:NSString.class]) cm[k.lowercaseString] = obj[k];
    }
    t.colorMap = cm;

    // ---- iconMap ----
    NSMutableDictionary *icm = [NSMutableDictionary dictionary];
    id micon = man[@"icons"];
    if ([micon isKindOfClass:NSDictionary.class]) {
        for (NSString *k in micon)
            if ([micon[k] isKindOfClass:NSString.class]) icm[k.lowercaseString] = micon[k];
    }
    t.iconMap = icm;

    return t;
}

+ (instancetype)loadPack:(NSString *)jbtPath {
    if (!jbtPath.length) return nil;
    if (![NSFileManager.defaultManager fileExistsAtPath:jbtPath]) return nil;
    NSDictionary *ents = [JBTZip unzipFile:jbtPath];
    if (!ents) return nil;
    NSData *md = ents[JBTManifestName];
    NSString *tid = nil;
    if (md) {
        NSDictionary *m = [NSJSONSerialization JSONObjectWithData:md options:0 error:nil];
        if ([m isKindOfClass:NSDictionary.class]) tid = m[@"id"] ?: m[@"name"];
    }
    if (!tid.length) tid = jbtPath.lastPathComponent.stringByDeletingPathExtension;
    tid = [tid stringByReplacingOccurrencesOfString:@"/" withString:@"_"];

    NSString *dest = [JBTThemesDir() stringByAppendingPathComponent:tid];
    if (![JBTZip unzipFile:jbtPath toDir:dest]) return nil;
    return [self themeAtPath:dest];
}

+ (NSArray<JBTTheme *> *)scanThemes {
    NSMutableArray *arr = [NSMutableArray array];
    NSString *base = JBTThemesDir();
    NSArray *kids = [NSFileManager.defaultManager contentsOfDirectoryAtPath:base error:nil];
    for (NSString *k in kids) {
        if ([k hasPrefix:@"."]) continue;
        NSString *p = [base stringByAppendingPathComponent:k];
        BOOL isDir = NO;
        [NSFileManager.defaultManager fileExistsAtPath:p isDirectory:&isDir];
        if (isDir) {
            JBTTheme *t = [self themeAtPath:p];
            if (t) [arr addObject:t];
        }
    }
    [arr sortUsingComparator:^NSComparisonResult(JBTTheme *a, JBTTheme *b) {
        return [a.name compare:b.name];
    }];
    return arr;
}

- (BOOL)isValid {
    if (!self.rootPath.length) return NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:self.rootPath]) return NO;
    if (!self.imageMap.count && !self.colorMap.count && !self.iconMap.count) return NO;
    return YES;
}

#pragma mark - 取图（核心）
- (UIImage *)imageForRelativePath:(NSString *)rel {
    if (!rel.length) return nil;
    NSString *full = [self.rootPath stringByAppendingPathComponent:rel];
    UIImage *img = [UIImage imageWithContentsOfFile:full];
    if (!img) img = [UIImage imageNamed:full];
    return img;
}

- (UIImage *)imageForResourceName:(NSString *)resName {
    if (!resName.length) return nil;
    NSString *norm = JBTNormalizeResName(resName);
    if (!norm.length) return nil;

    NSString *rel = self.imageMap[norm];
    if (!rel) {
        NSArray *strip = @[@"assets_", @"img_", @"icon_", @"_normal", @"_hl", @"_selected", @"_sel"];
        for (NSString *s in strip) {
            if ([norm hasPrefix:s] && self.imageMap[[norm substringFromIndex:s.length]]) {
                rel = self.imageMap[[norm substringFromIndex:s.length]]; break;
            }
            if ([norm hasSuffix:s]) {
                NSString *k = [norm substringToIndex:norm.length - s.length];
                if (self.imageMap[k]) { rel = self.imageMap[k]; break; }
            }
        }
    }
    if (!rel) return nil;
    return [self imageForRelativePath:rel];
}

- (UIColor *)colorForKey:(NSString *)key {
    if (!key.length) return nil;
    NSString *k = [key lowercaseString];
    NSArray *variants = @[
        k,
        [k stringByReplacingOccurrencesOfString:@"." withString:@""],
        [k stringByReplacingOccurrencesOfString:@"." withString:@"_"],
        [k stringByReplacingOccurrencesOfString:@"_" withString:@""],
    ];
    for (NSString *v in variants) {
        NSString *hex = self.colorMap[v];
        if (hex) {
            UIColor *c = JBTColorFromHex(hex);
            if (c) return c;
        }
    }
    return nil;
}

- (UIImage *)iconForKey:(NSString *)key {
    if (!key.length) return nil;
    NSString *rel = self.iconMap[key.lowercaseString];
    if (!rel) return nil;
    return [self imageForRelativePath:rel];
}

- (NSInteger)imageCount { return (NSInteger)self.imageMap.count; }
- (NSInteger)colorCount { return (NSInteger)self.colorMap.count; }

#pragma mark - 导出
- (BOOL)exportTo:(NSString *)jbtPath {
    NSMutableDictionary *ents = [NSMutableDictionary dictionary];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *root = self.rootPath;
    NSArray *kids = [fm contentsOfDirectoryAtPath:root error:nil];
    for (NSString *k in kids) {
        if ([k hasPrefix:@"."]) continue;
        NSString *p = [root stringByAppendingPathComponent:k];
        BOOL dir = NO;
        [fm fileExistsAtPath:p isDirectory:&dir];
        if (!dir) {
            NSData *d = [NSData dataWithContentsOfFile:p];
            if (d) ents[k] = d;
            continue;
        }
        for (NSString *s in [fm contentsOfDirectoryAtPath:p error:nil]) {
            if ([s hasPrefix:@"."]) continue;
            NSData *d = [NSData dataWithContentsOfFile:[p stringByAppendingPathComponent:s]];
            if (d) ents[[NSString stringWithFormat:@"%@/%@", k, s]] = d;
        }
    }
    return [JBTZip zipEntries:ents toFile:jbtPath];
}

#pragma mark - 校验
+ (NSArray<NSString *> *)validateDir:(NSString *)dir {
    NSMutableArray *errs = [NSMutableArray array];
    NSString *mf = [dir stringByAppendingPathComponent:JBTManifestName];
    if (![NSFileManager.defaultManager fileExistsAtPath:mf])
        [errs addObject:@"缺少 manifest.json"];
    else {
        NSData *d = [NSData dataWithContentsOfFile:mf];
        id o = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if (![o isKindOfClass:NSDictionary.class]) {
            [errs addObject:@"manifest.json 不是合法 JSON 对象"];
        } else {
            NSDictionary *m = o;
            if (!m[@"id"])   [errs addObject:@"manifest 缺 id"];
            if (!m[@"name"]) [errs addObject:@"manifest 缺 name"];
            if (!m[@"author"]) [errs addObject:@"manifest 缺 author"];
            id im = m[@"images"];
            if (im && ![im isKindOfClass:NSDictionary.class])
                [errs addObject:@"manifest.images 必须是对象"];
        }
    }
    return errs;
}

@end