#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

extern NSString *const JBTManifestName;   // manifest.json
extern NSString *const JBTFormatID;       // jbt

/**
 一个已加载的主题包。
 目录结构（.jbt = 上述目录的 zip）：
   manifest.json
   images/*.png            -> 按微信资源名替换
   icons/*.png             -> App 图标 / 启动图 / 角标
   colors.json (可选)      -> 也可直接写在 manifest 的 colors 里
 */
@interface JBTTheme : NSObject

@property (nonatomic, copy) NSString *rootPath;      // 解包后的目录
@property (nonatomic, copy) NSString *themeID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *author;
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *desc;
@property (nonatomic, copy) NSString *coverPath;
@property (nonatomic, strong) NSDictionary *manifest;
@property (nonatomic, strong) NSDictionary *imageMap;   // 归一化名 -> 相对路径
@property (nonatomic, strong) NSDictionary *colorMap;   // 逻辑key -> #hex
@property (nonatomic, strong) NSDictionary *iconMap;    // 逻辑key -> 相对路径

+ (instancetype)themeAtPath:(NSString *)dir;            // 从目录加载
+ (instancetype)loadPack:(NSString *)jbtPath;           // 从 .jbt 加载（自动解包到 themes/<id>）
+ (NSArray<JBTTheme *> *)scanThemes;                    // 扫描全部主题包
- (BOOL)isValid;

- (UIImage *)imageForResourceName:(NSString *)resName;  // 核心：按微信资源名取图
- (UIImage *)imageForRelativePath:(NSString *)rel;
- (UIColor *)colorForKey:(NSString *)key;
- (UIImage *)iconForKey:(NSString *)key;

- (NSInteger)imageCount;
- (NSInteger)colorCount;

// 打包导出：把目录重新压成 .jbt
- (BOOL)exportTo:(NSString *)jbtPath;

// 校验（供制作工具用）
+ (NSArray<NSString *> *)validateDir:(NSString *)dir;

@end

// 资源名归一化：去掉 @2x/@3x、扩展名、路径，转小写
NSString *JBTNormalizeResName(NSString *name);
// 已知微信资源别名（逻辑名 → 可能的资源名数组），供主题包按逻辑名写
NSDictionary *JBTResourceAliases(void);