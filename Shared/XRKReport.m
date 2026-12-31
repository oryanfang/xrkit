#import "XRKReport.h"

static const NSUInteger kMostFrames = 40;

static id XRKKind(id value, Class kind) { return [value isKindOfClass:kind] ? value : nil; }

static NSString *XRKFrames(NSArray *frames, NSArray *images) {
    NSMutableArray *lines = [NSMutableArray array];
    for (id f in frames) {
        NSDictionary *frame = XRKKind(f, NSDictionary.class);
        NSNumber *index = XRKKind(frame[@"imageIndex"], NSNumber.class), *offset = XRKKind(frame[@"imageOffset"], NSNumber.class);
        if (!index || !offset) continue;
        NSDictionary *image = index.unsignedIntegerValue < images.count ? XRKKind(images[index.unsignedIntegerValue], NSDictionary.class) : nil;
        NSString *name = XRKKind(image[@"name"], NSString.class) ?: @"?", *symbol = XRKKind(frame[@"symbol"], NSString.class);
        NSString *line = [NSString stringWithFormat:@"%lu %@+0x%llx", (unsigned long)lines.count, name, offset.unsignedLongLongValue];
        if (symbol) line = [line stringByAppendingFormat:@" %@+%llu", symbol, [XRKKind(frame[@"symbolLocation"], NSNumber.class) unsignedLongLongValue]];
        [lines addObject:line];
        if (lines.count >= kMostFrames) break;
    }
    return [lines componentsJoinedByString:@"\n"];
}

// 系统写的说明文字：去掉文件路径（只留最后一段）和编号，太长就截
static NSString *XRKPlain(id value) {
    NSString *s = XRKKind(value, NSString.class);
    if (!s.length) return nil;
    s = [s stringByReplacingOccurrencesOfString:@"/(?:[^\\s/\"'()<>]+/)+" withString:@"" options:NSRegularExpressionSearch range:NSMakeRange(0, s.length)];
    s = [s stringByReplacingOccurrencesOfString:@"[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}" withString:@"…" options:NSRegularExpressionSearch range:NSMakeRange(0, s.length)];
    s = [s stringByReplacingOccurrencesOfString:@"\\s+" withString:@" " options:NSRegularExpressionSearch range:NSMakeRange(0, s.length)];
    return s.length > 240 ? [[s substringToIndex:[s rangeOfComposedCharacterSequenceAtIndex:240].location] stringByAppendingString:@"…"] : s;
}

NSArray<NSString *> *XRKNewestCrashes(NSArray<NSString *> *paths, NSString *process, NSUInteger most) {
    // 「SpringBoard-2026-…」才是崩溃，「SpringBoard.cpu_resource-2026-…」是耗电一类的记录。名字里带时间，倒着排就是新的在前
    NSMutableDictionary<NSString *, NSString *> *byName = [NSMutableDictionary dictionary];
    for (NSString *path in paths) {
        NSString *name = path.lastPathComponent;
        if ([name hasPrefix:[process stringByAppendingString:@"-"]] && ([name hasSuffix:@".ips"] || [name hasSuffix:@".ips.synced"])) byName[[name stringByReplacingOccurrencesOfString:@".synced" withString:@""]] = path;
    }
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *name in [[byName.allKeys sortedArrayUsingSelector:@selector(compare:)] reverseObjectEnumerator]) {
        if (out.count >= most) break;
        [out addObject:byName[name]];
    }
    return out;
}

NSString *XRKCrashSummary(NSString *ips) {
    // 第一行是概要，后面整个是正文，各是一段 JSON
    NSRange cut = [ips rangeOfString:@"\n"];
    if (!ips.length || cut.location == NSNotFound) return nil;
    NSData *data = [[ips substringFromIndex:cut.location + 1] dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *body = XRKKind(data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil, NSDictionary.class);
    NSArray *threads = XRKKind(body[@"threads"], NSArray.class), *images = XRKKind(body[@"usedImages"], NSArray.class);
    if (!threads || !images) return nil;
    NSDictionary *exception = XRKKind(body[@"exception"], NSDictionary.class), *system = XRKKind(body[@"osVersion"], NSDictionary.class);
    NSMutableArray *out = [NSMutableArray array];
    // 时间只留当地的钟点，不带时区：时区会透露大概在哪里
    NSString *when = XRKKind(body[@"captureTime"], NSString.class) ?: @"?";
    when = [when stringByReplacingOccurrencesOfString:@"(\\.\\d+)?\\s*[+-]\\d{4}$" withString:@"" options:NSRegularExpressionSearch range:NSMakeRange(0, when.length)];
    [out addObject:[NSString stringWithFormat:@"%@  %@  %@", body[@"procName"] ?: @"?", when, system[@"train"] ?: @""]];
    [out addObject:[NSString stringWithFormat:@"%@  %@  %@", exception[@"type"] ?: @"?", exception[@"signal"] ?: @"", exception[@"subtype"] ?: @""]];
    // 抛出的异常说了什么；被系统强行结束的（比如卡住太久），原因写在 termination 里
    NSDictionary *reason = XRKKind(body[@"exceptionReason"], NSDictionary.class), *end = XRKKind(body[@"termination"], NSDictionary.class);
    NSString *said = XRKPlain(reason[@"composed_message"]), *why = XRKPlain(end[@"indicator"]);
    if (said) [out addObject:[NSString stringWithFormat:@"%@: %@", XRKPlain(reason[@"name"]) ?: @"NSException", said]];
    if (why) [out addObject:[NSString stringWithFormat:@"%@: %@", XRKPlain(end[@"namespace"]) ?: @"?", why]];
    NSString *detail = XRKPlain([XRKKind(end[@"reasons"], NSArray.class) firstObject]) ?: XRKPlain([XRKKind(end[@"details"], NSArray.class) firstObject]);
    if (detail) [out addObject:detail];
    // xrkit 那个库的编号，用来认是哪一版
    for (id i in images) {
        NSDictionary *image = XRKKind(i, NSDictionary.class);
        if ([image[@"name"] isEqual:@"xrkit.dylib"]) [out addObject:[NSString stringWithFormat:@"xrkit.dylib %@", image[@"uuid"] ?: @""]];
    }
    NSArray *thrown = XRKKind(body[@"lastExceptionBacktrace"], NSArray.class);
    if (thrown.count) [out addObject:[@"-- exception\n" stringByAppendingString:XRKFrames(thrown, images)]];
    NSUInteger faulting = [XRKKind(body[@"faultingThread"], NSNumber.class) unsignedIntegerValue];
    NSDictionary *thread = faulting < threads.count ? XRKKind(threads[faulting], NSDictionary.class) : nil;
    NSString *stack = XRKFrames(XRKKind(thread[@"frames"], NSArray.class), images);
    if (stack.length) [out addObject:[NSString stringWithFormat:@"-- thread %lu\n%@", (unsigned long)faulting, stack]];
    return [out componentsJoinedByString:@"\n"];
}

NSArray<NSString *> *XRKSortCrashes(NSArray<NSString *> *summaries) {
    // 「xrkit.dylib 编号」那一行每份注入过的进程崩溃都有，只认调用栈里的「3 xrkit.dylib+0x…」；
    // 控制中心模块（XRKxxxModule）和设置页（xrkitPrefs）是单独的库，也算
    BOOL (^ours)(NSString *) = ^BOOL(NSString *s) {
        return [s rangeOfString:@"\\n\\d+ (xrkit\\.dylib|xrkitPrefs|XRK[A-Za-z]+Module)\\+" options:NSRegularExpressionSearch].location != NSNotFound;
    };
    NSString *(^when)(NSString *) = ^NSString *(NSString *s) {
        NSRange r = [s rangeOfString:@"\\d{4}-\\d\\d-\\d\\d [\\d:]+" options:NSRegularExpressionSearch];
        return r.location == NSNotFound ? @"" : [s substringWithRange:r];
    };
    return [summaries sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        BOOL x = ours(a), y = ours(b);
        if (x != y) return x ? NSOrderedAscending : NSOrderedDescending;
        return [when(b) compare:when(a)];
    }];
}

NSArray<NSString *> *XRKMergeCrashes(NSArray<NSString *> *summaries) {
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSString *> *first = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSMutableArray *> *again = [NSMutableDictionary dictionary];
    for (NSString *s in summaries) {
        // 第一行是时间，第二行的出错地址每次都可能不同，只比后面的调用栈
        NSArray *lines = [s componentsSeparatedByString:@"\n"];
        NSString *key = lines.count > 2 ? [[lines subarrayWithRange:NSMakeRange(2, lines.count - 2)] componentsJoinedByString:@"\n"] : s;
        if (!first[key]) { first[key] = s; again[key] = [NSMutableArray array]; [order addObject:key]; }
        else [again[key] addObject:lines[0]];
    }
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *key in order) [out addObject:again[key].count ? [NSString stringWithFormat:@"%@\n= %@", first[key], [again[key] componentsJoinedByString:@"\n= "]] : first[key]];
    return out;
}

static const NSUInteger kCodeBytes = 1300;   // 再多格子就太密，平台压过的图认不出

static NSString *XRKBase45(NSData *data) {
    static const char set[] = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:";
    const uint8_t *p = data.bytes;
    NSMutableString *s = [NSMutableString string];
    for (NSUInteger i = 0; i < data.length; i += 2) {
        BOOL two = i + 1 < data.length;
        unsigned v = two ? p[i] * 256u + p[i + 1] : p[i];
        [s appendFormat:@"%c%c", set[v % 45], set[v / 45 % 45]];
        if (two) [s appendFormat:@"%c", set[v / 2025]];
    }
    return s;
}

static NSData *XRKPack(NSString *s) { return [[s dataUsingEncoding:NSUTF8StringEncoding] compressedDataUsingAlgorithm:NSDataCompressionAlgorithmZlib error:nil]; }

NSString *XRKReportCode(NSString *report) {
    if (!report.length) return nil;
    NSData *packed = XRKPack(report);
    if (packed.length > kCodeBytes) {
        // 二分找装得下的最长一段；从完整的字后面截
        NSUInteger low = 0, high = report.length;
        while (high - low > 1) {
            NSUInteger mid = (low + high) / 2;
            if (XRKPack([[report substringToIndex:[report rangeOfComposedCharacterSequenceAtIndex:mid].location] stringByAppendingString:@"…"]).length <= kCodeBytes) low = mid;
            else high = mid;
        }
        packed = XRKPack([[report substringToIndex:[report rangeOfComposedCharacterSequenceAtIndex:low].location] stringByAppendingString:@"…"]);
    }
    return packed ? [@"XR1:" stringByAppendingString:XRKBase45(packed)] : nil;
}

NSArray<NSString *> *XRKTweakList(NSString *status) {
    NSMutableArray *list = [NSMutableArray array];
    for (NSString *block in [status componentsSeparatedByString:@"\n\n"]) {
        NSMutableDictionary *field = [NSMutableDictionary dictionary];
        for (NSString *line in [block componentsSeparatedByString:@"\n"]) {
            NSRange colon = [line rangeOfString:@": "];
            if (colon.location == NSNotFound || [line hasPrefix:@" "]) continue;
            field[[line substringToIndex:colon.location]] = [line substringFromIndex:NSMaxRange(colon)];
        }
        NSString *needs = [[NSString stringWithFormat:@"%@ %@", field[@"Depends"] ?: @"", field[@"Pre-Depends"] ?: @""] lowercaseString];
        BOOL tweak = [needs containsString:@"substrate"] || [needs containsString:@"ellekit"] || [needs containsString:@"substitute"];
        if (tweak && field[@"Package"] && [field[@"Status"] hasSuffix:@" installed"])
            [list addObject:[NSString stringWithFormat:@"%@ %@", field[@"Package"], field[@"Version"] ?: @""]];
    }
    return [list sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
}
