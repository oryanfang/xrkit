#import "XRKTest.h"

int gXRKFailures = 0;

int main(void) {
    @autoreleasepool {
        test_report();
    }
    if (gXRKFailures) fprintf(stderr, "\n%d 项失败\n", gXRKFailures);
    else printf("全部通过\n");
    return gXRKFailures ? 1 : 0;
}
