#import <Foundation/Foundation.h>

// 零依赖 ZIP 读写（DEFLATE 读 + STORE 写），主题包 .jbt 就是 zip
@interface JBTZip : NSObject

// 读：返回 { 相对路径 : 解压后的 NSData }，失败返回 nil
+ (NSDictionary<NSString *, NSData *> *)unzipData:(NSData *)data;
+ (NSDictionary<NSString *, NSData *> *)unzipFile:(NSString *)path;

// 解包到目录（自动防 zip-slip）
+ (BOOL)unzipFile:(NSString *)zipPath toDir:(NSString *)dir;

// 写：entries = { 相对路径 : NSData }
+ (NSData *)zipEntries:(NSDictionary<NSString *, NSData *> *)entries;
+ (BOOL)zipEntries:(NSDictionary<NSString *, NSData *> *)entries toFile:(NSString *)path;

// 只读中央目录（不读数据），返回条目信息数组
+ (NSArray<NSDictionary *> *)listEntriesOfFile:(NSString *)path;

@end