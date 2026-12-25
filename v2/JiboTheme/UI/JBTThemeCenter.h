#import <UIKit/UIKit.h>

// 主题中心 / 悬浮球
@interface JBTThemeCenter : NSObject

+ (void)showFloatBall;
+ (void)hideFloatBall;
+ (BOOL)floatBallVisible;

// 面板（微信内直接弹出，不依赖设置 App）
+ (void)presentPanel;

@end