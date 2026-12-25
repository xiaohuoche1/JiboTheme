#import <UIKit/UIKit.h>

/**
 底栏兜底（真名替换没命中时的第二道保险）

 背景：微信底栏四宫格不走 imageNamed:，走的是 UITabBarItem / 自绘 UIControl。
 所以只管 UIImage 是盖不住的。这里的做法：

   1) 找 UITabBar：直接改 items[i].image / selectedImage（最干净）
   2) 找不到 UITabBar（自绘版）：按几何找底部横条，4 个子槽逐个上色
   3) 槽里所有 UIImageView 全换（只换一个会出现"半套"）
 */
@interface JBTBottomBar : NSObject

// 在当前窗口上尝试一次（幂等，可反复调用）
+ (BOOL)skinNow;

// 主题切换/开关变化后调用：清掉内部"已上色"记录
+ (void)reset;

// 是否启用底栏兜底（读配置 bottomBar）
+ (BOOL)enabled;

@end