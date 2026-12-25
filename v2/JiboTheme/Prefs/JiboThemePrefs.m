// 季伯主题 · 设置面板
// 自包含：自己实现 zip 读取、manifest 解析，不链接 tweak。

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <zlib.h>
#import "Preferences.h"

#pragma mark - 极小 ZIP 读取（只读，STORE + DEFLATE）

static uint16_t z16(const uint8_t *p){ return (uint16_t)(p[0] | (p[1]<<8)); }
static uint32_t z32(const uint8_t *p){ return (uint32_t)p[0]|((uint32_t)p[1]<<8)|((uint32_t)p[2]<<16)|((uint32_t)p[3]<<24); }

static NSData *zInflate(const uint8_t *src, size_t slen, size_t outLen) {
    if (outLen == 0) return [NSData data];
    NSMutableData *out = [NSMutableData dataWithLength:outLen];
    z_stream s; memset(&s,0,sizeof(s));
    if (inflateInit2(&s, -MAX_WBITS) != Z_OK) return nil;
    s.next_in=(Bytef*)src; s.avail_in=(uInt)slen;
    s.next_out=(Bytef*)out.mutableBytes; s.avail_out=(uInt)outLen;
    int r = inflate(&s, Z_FINISH);
    size_t got = s.total_out; inflateEnd(&s);
    if (r != Z_STREAM_END && got == 0) return nil;
    if (got != outLen) [out setLength:got];
    return out;
}

// 返回 { 路径: NSData }
static NSDictionary *PZUnzip(NSData *d) {
    if (d.length < 22) return nil;
    const uint8_t *p = d.bytes; size_t n = d.length;
    long eocd = -1;
    size_t start = n > 66000 ? n - 66000 : 0;
    for (long i = (long)n - 22; i >= (long)start; i--)
        if (z32(p+i) == 0x06054b50) { eocd = i; break; }
    if (eocd < 0) return nil;
    uint32_t cnt = z16(p+eocd+10), cdoff = z32(p+eocd+16);
    if (cdoff >= n) return nil;
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    size_t cur = cdoff;
    for (uint32_t i = 0; i < cnt; i++) {
        if (cur + 46 > n || z32(p+cur) != 0x02014b50) break;
        uint16_t method = z16(p+cur+10);
        uint32_t crc = z32(p+cur+16), csize = z32(p+cur+20), usize = z32(p+cur+24);
        uint16_t nlen = z16(p+cur+28), elen = z16(p+cur+30), clen = z16(p+cur+32);
        uint32_t lho = z32(p+cur+42);
        if (cur + 46 + nlen > n) break;
        NSString *name = [[NSString alloc] initWithData:[NSData dataWithBytes:p+cur+46 length:nlen]
                                               encoding:NSUTF8StringEncoding];
        cur += 46 + nlen + elen + clen;
        if (!name.length || [name hasSuffix:@"/"] || lho + 30 > n) continue;
        if (z32(p+lho) != 0x04034b50) continue;
        size_t ds = lho + 30 + z16(p+lho+26) + z16(p+lho+28);
        if (ds + csize > n) continue;
        NSData *raw = [NSData dataWithBytes:p+ds length:csize], *pay = nil;
        if (method == 0) pay = raw;
        else if (method == 8) pay = zInflate(raw.bytes, raw.length, usize);
        if (!pay) continue;
        if (crc) {
            uLong c = crc32(0, Z_NULL, 0);
            c = crc32(c, pay.bytes, (uInt)pay.length);
            if ((uint32_t)c != crc) continue;
        }
        if ([name containsString:@"__MACOSX"]) continue;
        if ([name.lastPathComponent hasPrefix:@"._"]) continue;
        out[name] = pay;
    }
    return out.count ? out : nil;
}

#pragma mark - 路径 / 配置

static NSString *PSJBPath(NSString *rel) {
    NSString *jb = getenv("JBROOT") ? [NSString stringWithUTF8String:getenv("JBROOT")] : nil;
    if (!jb.length) {
        NSFileManager *fm = NSFileManager.defaultManager;
        jb = [fm fileExistsAtPath:@"/var/jb/usr/lib/libsubstrate.dylib"] ? @"/var/jb" : @"/";
    }
    if ([rel hasPrefix:@"/"]) rel = [rel substringFromIndex:1];
    return [jb stringByAppendingPathComponent:rel];
}

static NSString *PSDataDir(void) {
    static NSString *d = nil;
    if (d) return d;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray *cands = @[ @"/var/mobile/Library/JiboTheme", PSJBPath(@"var/mobile/Library/JiboTheme") ];
    for (NSString *c in cands) {
        [fm createDirectoryAtPath:c withIntermediateDirectories:YES attributes:nil error:nil];
        if ([fm isWritableFileAtPath:c]) { d = c; break; }
    }
    if (!d) d = cands.firstObject;
    [fm createDirectoryAtPath:[d stringByAppendingPathComponent:@"themes"]
        withIntermediateDirectories:YES attributes:nil error:nil];
    return d;
}
static NSString *PSThemesDir(void){ return [PSDataDir() stringByAppendingPathComponent:@"themes"]; }
static NSString *PSCfgPath(void){ return [PSDataDir() stringByAppendingPathComponent:@"config.plist"]; }

static NSMutableDictionary *PSCfg = nil;
static void PSLoadCfg(void) {
    if (PSCfg) return;
    PSCfg = [[NSMutableDictionary alloc] init];
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:PSCfgPath()];
    if ([d isKindOfClass:NSDictionary.class]) [PSCfg addEntriesFromDictionary:d];
}
static void PSSaveCfg(void) {
    PSLoadCfg();
    [PSCfg writeToFile:PSCfgPath() atomically:YES];
    NSString *mirror = PSJBPath(@"var/mobile/Library/Preferences/com.jiboteng.jibothemes.plist");
    [NSFileManager.defaultManager createDirectoryAtPath:mirror.stringByDeletingLastPathComponent
        withIntermediateDirectories:YES attributes:nil error:nil];
    [PSCfg writeToFile:mirror atomically:YES];
}
static id  PSGet(NSString *k){ PSLoadCfg(); return PSCfg[k]; }
static void PSSet(NSString *k, id v){
    PSLoadCfg();
    if (v) PSCfg[k]=v; else [PSCfg removeObjectForKey:k];
    PSSaveCfg();
}
static BOOL PSBool(NSString *k){
    id v = PSGet(k);
    if ([v isKindOfClass:NSNumber.class]) return [v boolValue];
    if ([v isKindOfClass:NSString.class]) return [v boolValue];
    return NO;
}

#pragma mark - 主题扫描

static NSString *PSNormalize(NSString *n) {
    if (!n.length) return @"";
    NSString *s = n.lastPathComponent.stringByDeletingPathExtension;
    NSRange at = [s rangeOfString:@"@" options:NSBackwardsSearch];
    if (at.location != NSNotFound && at.location > 0) {
        NSString *t = [s substringFromIndex:at.location+1];
        if (t.length <= 2 && [t.lowercaseString hasSuffix:@"x"]) s = [s substringToIndex:at.location];
    }
    NSRange ti = [s rangeOfString:@"~"];
    if (ti.location != NSNotFound && ti.location > 0) s = [s substringToIndex:ti.location];
    return s.lowercaseString;
}

static NSArray<NSDictionary *> *PSScanThemes(void) {
    NSMutableArray *out = [NSMutableArray array];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray *okExt = @[@"png", @"jpg", @"jpeg", @"gif", @"webp"];
    for (NSString *k in [fm contentsOfDirectoryAtPath:PSThemesDir() error:nil]) {
        if ([k hasPrefix:@"."]) continue;
        NSString *dir = [PSThemesDir() stringByAppendingPathComponent:k];
        NSData *md = [NSData dataWithContentsOfFile:
                      [dir stringByAppendingPathComponent:@"manifest.json"]];
        if (!md) continue;
        NSDictionary *man = [NSJSONSerialization JSONObjectWithData:md options:0 error:nil];
        if (![man isKindOfClass:NSDictionary.class]) continue;
        NSInteger imgN = 0, colN = 0;
        for (NSString *f in [fm contentsOfDirectoryAtPath:
                             [dir stringByAppendingPathComponent:@"images"] error:nil])
            if ([okExt containsObject:f.pathExtension.lowercaseString]) imgN++;
        if ([man[@"images"] isKindOfClass:NSDictionary.class])
            imgN = MAX(imgN, (NSInteger)[man[@"images"] count]);
        if ([man[@"colors"] isKindOfClass:NSDictionary.class]) colN = [man[@"colors"] count];
        [out addObject:@{
            @"id": man[@"id"] ?: k, @"name": man[@"name"] ?: k,
            @"author": man[@"author"] ?: @"未知作者",
            @"version": man[@"version"] ?: @"1.0.0",
            @"desc": man[@"desc"] ?: man[@"description"] ?: @"",
            @"images": @(imgN), @"colors": @(colN), @"path": dir,
        }];
    }
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b){
        return [a[@"name"] compare:b[@"name"]];
    }];
    return out;
}

#pragma mark - 面板

@interface JiboThemePrefsController : PSListController
@property (nonatomic, strong) NSArray *themes;
@property (nonatomic, strong) NSArray *mySpecifiers;
@property (nonatomic, assign) BOOL didBuild;
@end

@implementation JiboThemePrefsController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"季伯主题";
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refresh];
}

- (void)refresh {
    self.themes = PSScanThemes();
    self.didBuild = NO;
    [self reloadSpecifiers];
}

- (NSArray *)specifiers {
    if (!self.didBuild) {
        self.didBuild = YES;
        [self buildSpecifiers];
    }
    return self.mySpecifiers;
}

- (PSSpecifier *)switchRow:(NSString *)name key:(NSString *)key get:(SEL)g set:(SEL)s footer:(NSString *)f {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name target:self set:s getter:g
                                                     detail:nil cell:PSSwitchCell editText:nil];
    [sp setProperty:key forKey:@"key"];
    if (f) [sp setProperty:f forKey:@"footerText"];
    return sp;
}

- (void)buildSpecifiers {
    NSMutableArray *arr = [NSMutableArray array];

    [arr addObject:[PSSpecifier groupSpecifierWithName:@"主题状态"]];

    PSSpecifier *e = [self switchRow:@"启用主题" key:@"enabled"
                                 get:@selector(getEnabled:) set:@selector(setEnabled:specifier:) footer:nil];
    NSString *curName = @"";
    NSString *curID = PSGet(@"themeID") ?: @"";
    for (NSDictionary *t in self.themes) if ([t[@"id"] isEqualToString:curID]) curName = t[@"name"];
    if (curName.length)
        [e setProperty:[NSString stringWithFormat:@"当前：%@（改完请彻底关闭微信再打开）", curName] forKey:@"footerText"];
    [arr addObject:e];

    [arr addObject:[self switchRow:@"按颜色染色" key:@"colorize"
        get:@selector(getColorize:) set:@selector(setColorize:specifier:)
        footer:@"主题包没有对应图片时，用 colors 表把原图染成主题色"]];

    [arr addObject:[self switchRow:@"底栏图标兜底" key:@"bottomBar"
        get:@selector(getBottomBar:) set:@selector(setBottomBar:specifier:)
        footer:@"微信底栏四宫格不走资源名加载，靠这个按 UITabBar 结构贴图。开启后切一次 Tab 生效"]];

    [arr addObject:[self switchRow:@"微信内悬浮球" key:@"floatBall"
        get:@selector(getFloatBall:) set:@selector(setFloatBall:specifier:)
        footer:@"重启微信后右侧出现「主」球，点击直接打开主题中心"]];

    [arr addObject:[self switchRow:@"学习模式" key:@"learning"
        get:@selector(getLearning:) set:@selector(setLearning:specifier:)
        footer:@"开启后用一会微信，插件会记录微信真实资源名；在微信悬浮球里可导出清单"]];

    // ---- 主题列表 ----
    [arr addObject:[PSSpecifier groupSpecifierWithName:
                [NSString stringWithFormat:@"主题包（%lu 个）", (unsigned long)self.themes.count]]];

    if (!self.themes.count) {
        PSSpecifier *none = [PSSpecifier preferenceSpecifierNamed:@"还没装主题包"
            target:nil set:nil getter:nil detail:nil cell:PSStaticTextCell editText:nil];
        [none setProperty:@"把 .jbt 放进 /var/mobile/Documents 后点「导入」" forKey:@"footerText"];
        [arr addObject:none];
    }
    for (NSDictionary *t in self.themes) {
        BOOL sel = [t[@"id"] isEqualToString:curID];
        NSString *label = [NSString stringWithFormat:@"%@%@", sel ? @"✓ " : @"", t[@"name"]];
        PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:label
            target:self set:@selector(setTheme:specifier:) getter:@selector(getTheme:)
            detail:nil cell:PSButtonCell editText:nil];
        [s setProperty:t[@"id"] forKey:@"themeID"];
        [s setProperty:[NSString stringWithFormat:@"作者 %@ · 图 %@ · 色 %@ · v%@",
                        t[@"author"], t[@"images"], t[@"colors"], t[@"version"]] forKey:@"subtitle"];
        [arr addObject:s];
    }

    // ---- 操作 ----
    [arr addObject:[PSSpecifier groupSpecifierWithName:@"操作"]];

    PSSpecifier *imp = [PSSpecifier preferenceSpecifierNamed:@"导入 .jbt 主题包"
        target:self set:nil getter:nil detail:nil cell:PSButtonCell editText:nil];
    [imp setProperty:@"importPack" forKey:@"action"];
    [arr addObject:imp];

    PSSpecifier *rescan = [PSSpecifier preferenceSpecifierNamed:@"重新扫描主题目录"
        target:self set:nil getter:nil detail:nil cell:PSButtonCell editText:nil];
    [rescan setProperty:@"rescan" forKey:@"action"];
    [arr addObject:rescan];

    PSSpecifier *info = [PSSpecifier preferenceSpecifierNamed:@"查看路径与状态"
        target:self set:nil getter:nil detail:nil cell:PSButtonCell editText:nil];
    [info setProperty:@"info" forKey:@"action"];
    [arr addObject:info];

    PSSpecifier *g4 = [PSSpecifier groupSpecifierWithName:@"关于"];
    [g4 setProperty:@"季伯主题 1.0.0 · 作者 季伯腾\n支持 iOS 15.0 – 17.3.1 · 无根 / 隐根通用"
          forKey:@"footerText"];
    [arr addObject:g4];

    self.mySpecifiers = arr;
}

#pragma mark 读写

- (id)getEnabled:(PSSpecifier *)s { return @(PSBool(@"enabled")); }
- (void)setEnabled:(id)v specifier:(PSSpecifier *)s { PSSet(@"enabled", @([v boolValue])); }
- (id)getColorize:(PSSpecifier *)s { return @(PSBool(@"colorize")); }
- (void)setColorize:(id)v specifier:(PSSpecifier *)s { PSSet(@"colorize", @([v boolValue])); }
- (id)getBottomBar:(PSSpecifier *)s { return @(PSBool(@"bottomBar")); }
- (void)setBottomBar:(id)v specifier:(PSSpecifier *)s { PSSet(@"bottomBar", @([v boolValue])); }
- (id)getFloatBall:(PSSpecifier *)s { return @(PSBool(@"floatBall")); }
- (void)setFloatBall:(id)v specifier:(PSSpecifier *)s { PSSet(@"floatBall", @([v boolValue])); }
- (id)getLearning:(PSSpecifier *)s { return @(PSBool(@"learning")); }
- (void)setLearning:(id)v specifier:(PSSpecifier *)s { PSSet(@"learning", @([v boolValue])); }
- (id)getTheme:(PSSpecifier *)s { return PSGet(@"themeID"); }

- (void)setTheme:(id)v specifier:(PSSpecifier *)s {
    NSString *tid = [s propertyForKey:@"themeID"];
    if (!tid.length) tid = v;
    PSSet(@"themeID", tid);
    PSSet(@"enabled", @YES);
    [self refresh];
    [self alert:@"已应用" msg:@"请从后台彻底关闭微信再打开，主题即生效。"];
}

#pragma mark 按钮

- (void)actionForSpecifier:(PSSpecifier *)sp {
    NSString *a = [sp propertyForKey:@"action"];
    if ([a isEqualToString:@"rescan"]) { [self refresh]; return; }
    if ([a isEqualToString:@"info"]) {
        NSString *msg = [NSString stringWithFormat:
            @"主题目录\n%@\n\n配置文件\n%@\n\n可用主题 %lu 个",
            PSThemesDir(), PSCfgPath(), (unsigned long)self.themes.count];
        [self alert:@"路径与状态" msg:msg];
        return;
    }
    if ([a isEqualToString:@"importPack"]) { [self doImport]; return; }
}

- (void)alert:(NSString *)t msg:(NSString *)m {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:t message:m
        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)doImport {
    NSMutableArray *found = [NSMutableArray array];
    NSArray *dirs = @[ @"/var/mobile/Documents", @"/var/mobile/Downloads",
                       @"/var/mobile/Media/DCIM", PSDataDir(), PSThemesDir(),
                       [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"] ];
    for (NSString *d in dirs) {
        for (NSString *k in [NSFileManager.defaultManager contentsOfDirectoryAtPath:d error:nil]) {
            NSString *low = k.lowercaseString;
            if ([low hasSuffix:@".jbt"] || [low hasSuffix:@".zip"])
                [found addObject:[d stringByAppendingPathComponent:k]];
        }
    }
    if (!found.count) {
        [self alert:@"没找到主题包"
                msg:@"把 .jbt 文件放到下面任一目录再点导入：\n\n/var/mobile/Documents\n或在微信里用悬浮球导入。"];
        return;
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"选择主题包" message:nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *p in found) {
        [ac addAction:[UIAlertAction actionWithTitle:p.lastPathComponent
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){ [self importPath:p]; }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)importPath:(NSString *)p {
    NSData *d = [NSData dataWithContentsOfFile:p];
    NSDictionary *ents = d ? PZUnzip(d) : nil;
    if (!ents) { [self alert:@"解包失败" msg:@"文件损坏或不是标准 zip。"]; return; }
    NSData *md = ents[@"manifest.json"];
    if (!md) { [self alert:@"不是主题包" msg:@"包内缺少 manifest.json。"]; return; }
    NSDictionary *man = [NSJSONSerialization JSONObjectWithData:md options:0 error:nil];
    if (![man isKindOfClass:NSDictionary.class]) {
        [self alert:@"manifest 损坏" msg:@"manifest.json 不是合法 JSON。"]; return;
    }
    NSString *tid = man[@"id"] ?: man[@"name"] ?: p.lastPathComponent.stringByDeletingPathExtension;
    tid = [tid stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    NSString *dest = [PSThemesDir() stringByAppendingPathComponent:tid];
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm removeItemAtPath:dest error:nil];
    [fm createDirectoryAtPath:dest withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *base = dest.stringByStandardizingPath;
    NSInteger wrote = 0;
    for (NSString *rel in ents) {
        NSString *clean = [rel stringByReplacingOccurrencesOfString:@".." withString:@""];
        while ([clean hasPrefix:@"/"]) clean = [clean substringFromIndex:1];
        NSString *full = [[dest stringByAppendingPathComponent:clean] stringByStandardizingPath];
        if (![full hasPrefix:base]) continue;   // zip-slip
        [fm createDirectoryAtPath:full.stringByDeletingLastPathComponent
            withIntermediateDirectories:YES attributes:nil error:nil];
        if ([ents[rel] writeToFile:full atomically:YES]) wrote++;
    }
    PSSet(@"themeID", tid);
    PSSet(@"enabled", @YES);
    [self refresh];
    [self alert:@"导入成功"
            msg:[NSString stringWithFormat:@"%@\n作者 %@\n写入 %ld 个文件\n\n已自动应用，彻底关闭微信再打开即生效。",
                 man[@"name"] ?: tid, man[@"author"] ?: @"未知", (long)wrote]];
}

// PSTableCell 点击（PSButtonCell 会走这里）
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    PSSpecifier *sp = [self specifierAtIndexPath:ip];
    if ([sp propertyForKey:@"action"]) [self actionForSpecifier:sp];
    [tv deselectRowAtIndexPath:ip animated:YES];
}

@end