// 极简单测：失败只计数、打印，不中断，一次看到所有问题
#pragma once
#import <Foundation/Foundation.h>

extern int gXRKFailures;

#define XRKExpect(cond, ...) do { \
    if (!(cond)) { \
        gXRKFailures++; \
        fprintf(stderr, "✗ %s:%d %s %s\n", __FILE__, __LINE__, #cond, [[NSString stringWithFormat:@"" __VA_ARGS__] UTF8String]); \
    } \
} while (0)

void test_report(void);
