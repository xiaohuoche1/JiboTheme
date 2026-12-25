#import <UIKit/UIKit.h>

// 图片处理：染色、圆角、缩放、生成纯色图、九宫格拉伸
@interface JBTImageUtil : NSObject

// 按 tint 颜色重染（保留 alpha 形状），blend: 1=multiply, 2=模板染色
+ (UIImage *)tint:(UIImage *)img color:(UIColor *)color;
+ (UIImage *)tint:(UIImage *)img color:(UIColor *)color blend:(NSInteger)mode;

// 生成圆角图
+ (UIImage *)rounded:(UIImage *)img radius:(CGFloat)r;

// 九宫格拉伸
+ (UIImage *)resizable:(UIImage *)img insets:(UIEdgeInsets)insets;

// 纯色图
+ (UIImage *)solidColor:(UIColor *)color size:(CGSize)size radius:(CGFloat)r;

// 把图片缓存成按尺寸的版本（避免每帧重算）
+ (UIImage *)scaled:(UIImage *)img size:(CGSize)size;

// 主题包里的图统一出口：加载 + 可选染色 + 缓存
+ (UIImage *)loadThemeImage:(NSString *)path tint:(UIColor *)tint cacheKey:(NSString *)key;

+ (void)clearCache;

@end