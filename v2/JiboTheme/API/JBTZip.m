#import "JBTZip.h"
#import <zlib.h>

#define ZEOCD 0x06054b50
#define ZCEN  0x02014b50
#define ZLOC  0x04034b50

@implementation JBTZip

#pragma mark - 小工具
static uint16_t rd16(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }
static uint32_t rd32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}
static void wr16(NSMutableData *d, uint16_t v) { uint8_t b[2] = {v & 0xFF, v >> 8}; [d appendBytes:b length:2]; }
static void wr32(NSMutableData *d, uint32_t v) {
    uint8_t b[4] = {v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF};
    [d appendBytes:b length:4];
}

// 解压（method 0 直接拷，method 8 用 zlib raw inflate）
static NSData *JBInflate(const uint8_t *src, size_t slen, size_t outLen) {
    if (outLen == 0) return [NSData data];
    NSMutableData *out = [NSMutableData dataWithLength:outLen];
    z_stream s; memset(&s, 0, sizeof(s));
    if (inflateInit2(&s, -MAX_WBITS) != Z_OK) return nil;
    s.next_in = (Bytef *)src; s.avail_in = (uInt)slen;
    s.next_out = (Bytef *)out.mutableBytes; s.avail_out = (uInt)outLen;
    int r = inflate(&s, Z_FINISH);
    size_t got = s.total_out;
    inflateEnd(&s);
    if (r != Z_STREAM_END && got == 0) return nil;
    if (got != outLen) [out setLength:got];
    return out;
}

// 找到中央目录结尾
static BOOL JBTFindEOCD(const uint8_t *p, size_t n, size_t *eocd, uint32_t *cdCount,
                        uint32_t *cdSize, uint32_t *cdOff) {
    if (n < 22) return NO;
    size_t start = (n > 66000) ? n - 66000 : 0;
    for (long i = (long)n - 22; i >= (long)start; i--) {
        if (rd32(p + i) == ZEOCD) {
            *eocd = (size_t)i;
            *cdCount = rd16(p + i + 10);
            *cdSize  = rd32(p + i + 12);
            *cdOff   = rd32(p + i + 16);
            return YES;
        }
    }
    return NO;
}

#pragma mark - 读
+ (NSDictionary<NSString *, NSData *> *)unzipData:(NSData *)data {
    if (data.length < 22) return nil;
    const uint8_t *p = (const uint8_t *)data.bytes;
    size_t n = data.length, eocd = 0;
    uint32_t cnt = 0, cdsz = 0, cdoff = 0;
    if (!JBTFindEOCD(p, n, &eocd, &cnt, &cdsz, &cdoff)) return nil;
    if (cdoff >= n) return nil;

    NSMutableDictionary *out = [NSMutableDictionary dictionaryWithCapacity:cnt];
    size_t cur = cdoff;
    for (uint32_t i = 0; i < cnt; i++) {
        if (cur + 46 > n) break;
        if (rd32(p + cur) != ZCEN) break;
        uint16_t method  = rd16(p + cur + 10);
        uint32_t crc     = rd32(p + cur + 16);
        uint32_t csize   = rd32(p + cur + 20);
        uint32_t usize   = rd32(p + cur + 24);
        uint16_t nlen    = rd16(p + cur + 28);
        uint16_t elen    = rd16(p + cur + 30);
        uint16_t clen    = rd16(p + cur + 32);
        uint32_t lho     = rd32(p + cur + 42);
        if (cur + 46 + nlen + elen + clen > n) break;
        NSData *nameData = [NSData dataWithBytes:p + cur + 46 length:nlen];
        NSString *name = [[NSString alloc] initWithData:nameData encoding:NSUTF8StringEncoding];
        cur += 46 + nlen + elen + clen;
        if (!name.length) continue;

        // 局部头
        if (lho + 30 > n) continue;
        if (rd32(p + lho) != ZLOC) continue;
        uint16_t lnlen = rd16(p + lho + 26);
        uint16_t lelen = rd16(p + lho + 28);
        size_t dstart = lho + 30 + lnlen + lelen;
        if (dstart + csize > n) continue;

        NSData *raw = [NSData dataWithBytes:p + dstart length:csize];
        NSData *payload = nil;
        if (method == 0) {
            payload = raw;
        } else if (method == 8) {
            payload = JBInflate((const uint8_t *)raw.bytes, raw.length, usize);
        }
        if (!payload) continue;
        if (crc) {
            uLong c = crc32(0L, Z_NULL, 0);
            c = crc32(c, (const Bytef *)payload.bytes, (uInt)payload.length);
            if ((uint32_t)c != crc) continue;  // 损坏条目丢弃
        }
        if ([name hasSuffix:@"/"]) continue;  // 目录
        if ([name containsString:@"__MACOSX"]) continue;
        if ([[name lastPathComponent] hasPrefix:@"._"]) continue;
        out[name] = payload;
    }
    return out.count ? out : nil;
}

+ (NSDictionary<NSString *, NSData *> *)unzipFile:(NSString *)path {
    NSData *d = [NSData dataWithContentsOfFile:path];
    if (!d) return nil;
    return [self unzipData:d];
}

+ (BOOL)unzipFile:(NSString *)zipPath toDir:(NSString *)dir {
    NSDictionary *ents = [self unzipFile:zipPath];
    if (!ents) return NO;
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *base = [dir stringByStandardizingPath];
    for (NSString *rel in ents) {
        NSString *clean = [rel stringByReplacingOccurrencesOfString:@".." withString:@""];
        while ([clean hasPrefix:@"/"]) clean = [clean substringFromIndex:1];
        NSString *full = [[dir stringByAppendingPathComponent:clean] stringByStandardizingPath];
        if (![full hasPrefix:base]) continue;       // zip-slip 防护
        [fm createDirectoryAtPath:[full stringByDeletingLastPathComponent]
            withIntermediateDirectories:YES attributes:nil error:nil];
        [ents[rel] writeToFile:full atomically:YES];
    }
    return YES;
}

+ (NSArray<NSDictionary *> *)listEntriesOfFile:(NSString *)path {
    NSData *d = [NSData dataWithContentsOfFile:path];
    if (!d || d.length < 22) return nil;
    const uint8_t *p = (const uint8_t *)d.bytes;
    size_t n = d.length, eocd = 0;
    uint32_t cnt = 0, cdsz = 0, cdoff = 0;
    if (!JBTFindEOCD(p, n, &eocd, &cnt, &cdsz, &cdoff)) return nil;
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:cnt];
    size_t cur = cdoff;
    for (uint32_t i = 0; i < cnt; i++) {
        if (cur + 46 > n || rd32(p + cur) != ZCEN) break;
        uint32_t usize = rd32(p + cur + 24);
        uint16_t nlen = rd16(p + cur + 28), elen = rd16(p + cur + 30), clen = rd16(p + cur + 32);
        if (cur + 46 + nlen > n) break;
        NSString *name = [[NSString alloc] initWithData:
                          [NSData dataWithBytes:p + cur + 46 length:nlen] encoding:NSUTF8StringEncoding];
        cur += 46 + nlen + elen + clen;
        if (!name.length || [name hasSuffix:@"/"]) continue;
        [arr addObject:@{@"name": name, @"size": @(usize)}];
    }
    return arr;
}

#pragma mark - 写（STORE，兼容性最好）
+ (NSData *)zipEntries:(NSDictionary<NSString *, NSData *> *)entries {
    if (!entries.count) return nil;
    NSMutableData *out = [NSMutableData data];
    NSMutableArray *cds = [NSMutableArray array];
    NSDateComponents *comp = [[NSCalendar currentCalendar]
        components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitHour|NSCalendarUnitMinute|NSCalendarUnitSecond
        fromDate:[NSDate date]];
    uint16_t dosTime = (uint16_t)((comp.hour << 11) | (comp.minute << 5) | (comp.second / 2));
    uint16_t dosDate = (uint16_t)(((comp.year - 1980) << 9) | (comp.month << 5) | comp.day);

    NSArray *keys = [entries.allKeys sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *name in keys) {
        NSData *data = entries[name];
        if (![data isKindOfClass:NSData.class]) continue;
        uint32_t off = (uint32_t)out.length;
        uLong crc = crc32(0L, Z_NULL, 0);
        crc = crc32(crc, (const Bytef *)data.bytes, (uInt)data.length);

        wr32(out, ZLOC);
        wr16(out, 20);              // version needed
        wr16(out, 0x0800);          // flag: UTF-8
        wr16(out, 0);               // method STORE
        wr16(out, dosTime);
        wr16(out, dosDate);
        wr32(out, (uint32_t)crc);
        wr32(out, (uint32_t)data.length);
        wr32(out, (uint32_t)data.length);
        NSData *nb = [name dataUsingEncoding:NSUTF8StringEncoding];
        wr16(out, (uint16_t)nb.length);
        wr16(out, 0);
        [out appendData:nb];
        [out appendData:data];

        NSMutableData *cd = [NSMutableData data];
        wr32(cd, ZCEN);
        wr16(cd, 20); wr16(cd, 20); wr16(cd, 0x0800); wr16(cd, 0);
        wr16(cd, dosTime); wr16(cd, dosDate);
        wr32(cd, (uint32_t)crc);
        wr32(cd, (uint32_t)data.length);
        wr32(cd, (uint32_t)data.length);
        wr16(cd, (uint16_t)nb.length);
        wr16(cd, 0); wr16(cd, 0); wr16(cd, 0); wr16(cd, 0);
        wr32(cd, 0);
        wr32(cd, off);
        [cd appendData:nb];
        [cds addObject:cd];
    }
    uint32_t cdoff = (uint32_t)out.length;
    uint32_t cdsz = 0;
    for (NSData *cd in cds) { [out appendData:cd]; cdsz += (uint32_t)cd.length; }

    wr32(out, ZEOCD);
    wr16(out, 0); wr16(out, 0);
    wr16(out, (uint16_t)cds.count); wr16(out, (uint16_t)cds.count);
    wr32(out, cdsz); wr32(out, cdoff);
    wr16(out, 0);
    return out;
}

+ (BOOL)zipEntries:(NSDictionary<NSString *, NSData *> *)entries toFile:(NSString *)path {
    NSData *d = [self zipEntries:entries];
    if (!d) return NO;
    return [d writeToFile:path atomically:YES];
}

@end