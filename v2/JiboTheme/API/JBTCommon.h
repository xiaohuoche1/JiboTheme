#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

#define JBTLog(fmt, ...) JBTLogLine(__FILE__, __LINE__, fmt, ##__VA_ARGS__)
void JBTLogLine(const char *file, int line, NSString *fmt, ...);

// ---- 路径（自动适配 rootless / roothide / 普通越狱）----
NSString *JBTJBPath(NSString *rel);       // 越狱根下的绝对路径
NSString *JBTDataDir(void);               // 主题包与配置目录
NSString *JBTThemesDir(void);             // 主题包目录

// ---- 版本号 ----
NSString *JBTWeChatVersion(void);         // WeChat.app 的 CFBundleShortVersionString
NSString *JBTBundleID(void);              // 当前进程 bundle id

// ---- 配置 ----
id   JBTConfigGet(NSString *key);
void JBTConfigSet(NSString *key, id val);
BOOL JBTConfigBool(NSString *key);
void JBTConfigRemove(NSString *key);
NSDictionary *JBTConfigSnapshot(void);

void JBTShowToast(NSString *msg);         // 主线程以外的安全提示
void JBTSafePrompt(NSString *title, NSString *msg, NSArray *actions, void (^done)(int idx));

// 十六进制颜色
UIColor *JBTColorFromHex(NSString *hex);
