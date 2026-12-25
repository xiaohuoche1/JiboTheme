#import <UIKit/UIKit.h>
#import "JBTTheme.h"

/**
 全局单例：谁负责决定「某张图用什么」。
 Hook 只调这里，所有判定/缓存/降级逻辑都集中在此。

 三层匹配：
   1. 主题包精确资源名（images/ 里的文件名 = 微信资源名）
   2. 主题包逻辑别名（tab.wechat -> icons_outlined_chats ...）
   3. 颜色染色表（colorize: 资源名 -> #hex）
 都不命中 -> 返回 nil，走原图
 */
@interface JBTThemeManager : NSObject

+ (instancetype)shared;

@property (nonatomic, strong, readonly) JBTTheme *current;
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) BOOL learning;      // 学习模式：把所有请求过的资源名记到清单
@property (nonatomic, assign) BOOL colorizeOn;    // 是否启用染色表

- (void)reload;                                  // 重读配置+主题包
- (BOOL)applyTheme:(JBTTheme *)t;                // 应用（会写配置）
- (void)clearTheme;                              // 关闭主题

// ---- 核心入口 ----
/** 微信请求某资源图（UIImage imageNamed: / 资源包路径）时调用 */
- (UIImage *)imageForName:(NSString *)name;
/** 带兜底尺寸：拿不到时用 size 生成一个同色块 */
- (UIImage *)imageForName:(NSString *)name fallbackSize:(CGSize)size;

// ---- 颜色 ----
- (UIColor *)colorForKey:(NSString *)key;
- (UIColor *)colorForKey:(NSString *)key fallback:(UIColor *)fb;

// ---- 学习模式：记录微信真实资源名 ----
- (void)recordResName:(NSString *)name className:(NSString *)cls;
- (NSArray<NSDictionary *> *)learnedEntries;     // [ {name, cls, count} ]
- (BOOL)exportLearnedTo:(NSString *)path;        // 导出 JSON / txt 清单
- (void)clearLearned;

// ---- 主题包列表 ----
- (NSArray<JBTTheme *> *)availableThemes;
- (BOOL)importPackFrom:(NSString *)pathToJbt;     // 从 .jbt 导入

// ---- 分类计数（设置面板显示） ----
- (NSDictionary *)stats;

@end