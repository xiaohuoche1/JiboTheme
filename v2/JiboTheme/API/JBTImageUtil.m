#import "JBTImageUtil.h"

static NSCache *gCache = nil;

@implementation JBTImageUtil

+ (void)initCache {
    if (gCache) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gCache = [[NSCache alloc] init];
        gCache.countLimit = 300;
        gCache.totalCostLimit = 64 * 1024 * 1024;
    });
}

+ (void)clearCache { [gCache removeAllObjects]; }

+ (UIImage *)tint:(UIImage *)img color:(UIColor *)color { return [self tint:img color:color blend:1]; }

+ (UIImage *)tint:(UIImage *)img color:(UIColor *)color blend:(NSInteger)mode {
    if (!img || !color) return img;
    UIGraphicsBeginImageContextWithOptions(img.size, NO, img.scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect r = CGRectMake(0, 0, img.size.width, img.size.height);
    [img drawInRect:r];
    if (mode == 2) {
        // 模板染色：用颜色叠加 alpha
        CGContextSetBlendMode(ctx, kCGBlendModeSourceIn);
        [color setFill];
        CGContextFillRect(ctx, r);
    } else {
        CGContextSetBlendMode(ctx, kCGBlendModeSourceAtop);
        [color setFill];
        CGContextFillRect(ctx, r);
        CGContextSetBlendMode(ctx, kCGBlendModeNormal);
    }
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out ?: img;
}

+ (UIImage *)rounded:(UIImage *)img radius:(CGFloat)r {
    if (!img) return nil;
    UIGraphicsBeginImageContextWithOptions(img.size, NO, img.scale);
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:
                       CGRectMake(0, 0, img.size.width, img.size.height) cornerRadius:r];
    [p addClip];
    [img drawInRect:CGRectMake(0, 0, img.size.width, img.size.height)];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out ?: img;
}

+ (UIImage *)resizable:(UIImage *)img insets:(UIEdgeInsets)insets {
    if (!img) return nil;
    return [img resizableImageWithCapInsets:insets resizingMode:UIImageResizingModeStretch];
}

+ (UIImage *)solidColor:(UIColor *)color size:(CGSize)size radius:(CGFloat)r {
    if (!color || size.width <= 0 || size.height <= 0) return nil;
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height)
                                                    cornerRadius:r];
    [color setFill];
    [p fill];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

+ (UIImage *)scaled:(UIImage *)img size:(CGSize)size {
    if (!img || size.width <= 0) return img;
    if (CGSizeEqualToSize(img.size, size)) return img;
    UIGraphicsBeginImageContextWithOptions(size, NO, img.scale);
    [img drawInRect:CGRectMake(0, 0, size.width, size.height)];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out ?: img;
}

+ (UIImage *)loadThemeImage:(NSString *)path tint:(UIColor *)tint cacheKey:(NSString *)key {
    [self initCache];
    NSString *ck = key ?: path;
    if (tint) ck = [NSString stringWithFormat:@"%@|%@", ck, tint.description];
    UIImage *hit = [gCache objectForKey:ck];
    if (hit) return hit;

    UIImage *img = path.length ? [UIImage imageWithContentsOfFile:path] : nil;
    if (!img) return nil;
    if (tint) img = [self tint:img color:tint blend:1];
    [gCache setObject:img forKey:ck cost:(NSUInteger)(img.size.width * img.size.height * 4)];
    return img;
}

@end