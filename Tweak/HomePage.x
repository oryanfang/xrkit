// 主屏幕：解锁后进入哪一页（系统 / 上次停留的页 / 固定第 N 页）
//
// 系统本来就会在锁屏、解锁之间记住页面，但注销（重启 SpringBoard）后总是回到第一页。
//   - 「上次停留的页」：页码一变就记进偏好（跨注销保留），解锁后翻回去
//   - 「第 N 页」：每次解锁都翻到这一页
// iOS 17（符号确认）：SBRootFolderController -folderView:currentPageIndexDidChange:（翻页停下后的回调）、
// -currentPageIndex / -firstIconPageIndex（第一页图标页的下标，前面可能还有负一屏）/ -setCurrentPageIndex:animated:；
// 什么时候翻：锁屏时（SBLockScreenManager -_setUILocked:YES）就翻好——主屏幕被锁屏盖着看不见，解锁时那页早画好了。
// 解锁动画里才翻会闪一下灰（目标页的图标还没画出来，2026-11-19 真机看到的）。
// 注销后第一次锁屏时主屏幕可能还没建好，所以启动后再补一次，解锁完成（-_finishUIUnlockFromSource:withOptions:）也兜一次底
#import "XRKCommon.h"

@interface SBRootFolderController : NSObject
- (long long)currentPageIndex;
- (long long)firstIconPageIndex;
- (BOOL)setCurrentPageIndex:(long long)index animated:(BOOL)animated;
- (id)folder;
@end

@interface NSObject (XRKHomePage)
+ (instancetype)sharedInstance;
- (id)iconManager;
- (SBRootFolderController *)rootFolderController;
- (unsigned long long)listCount;
@end

// 偏好 sbUnlockPage：0 系统 / 100 上次停留的页 / 1～5 第 N 页
static const NSInteger kXRKPageLast = 100;

// 上次停留的图标页（从 0 数，-1 = 还不知道）。偏好快照只在启动 / 改设置时重读，自己写进去的值读不回来，所以内存里另存一份
static long long gXRKLastPage = -1;

static NSInteger XRKUnlockPageMode(void) {
    return lround(XRKDouble(kXRKSbUnlockPage, 0, 0, kXRKPageLast));
}

static SBRootFolderController *XRKRootController(void) {
    id ic = [objc_getClass("SBIconController") sharedInstance];
    id manager = [ic respondsToSelector:@selector(iconManager)] ? [ic iconManager] : nil;
    return [manager respondsToSelector:@selector(rootFolderController)] ? [manager rootFolderController] : nil;
}

// 第 n 页图标页（从 0 数）→ 下标；超过总页数就停在最后一页
static long long XRKPageIndex(SBRootFolderController *root, long long iconPage) {
    long long first = [root firstIconPageIndex];
    id folder = [root respondsToSelector:@selector(folder)] ? [root folder] : nil;
    long long count = [folder respondsToSelector:@selector(listCount)] ? (long long)[folder listCount] : 0;
    if (count > 0) iconPage = MIN(iconPage, count - 1);
    return first + MAX(0, iconPage);
}

static void XRKGoToUnlockPage(NSString *why) {
    NSInteger mode = XRKUnlockPageMode();
    if (mode == 0) return;
    SBRootFolderController *root = XRKRootController();
    if (!root) return;
    long long iconPage;
    if (mode == kXRKPageLast) {
        if (gXRKLastPage < 0) return;
        iconPage = gXRKLastPage;
    } else {
        iconPage = mode - 1;
    }
    long long target = XRKPageIndex(root, iconPage);
    if ([root currentPageIndex] == target) return;
    BOOL ok = [root setCurrentPageIndex:target animated:NO];
    XRKDebugLog(@"[HomePage] %@ → page %lld (index %lld) ok=%d", why, iconPage + 1, target, ok);
}

%group XRKHomePage
%hook SBRootFolderController

- (void)folderView:(id)folderView currentPageIndexDidChange:(long long)index {
    %orig;
    if (XRKUnlockPageMode() != kXRKPageLast) return;
    long long iconPage = index - [self firstIconPageIndex];
    if (iconPage < 0) return;   // 负一屏不记
    if (iconPage == gXRKLastPage) return;
    gXRKLastPage = iconPage;
    XRKWritePref(kXRKSbLastHomePage, @(iconPage));
}

%end

%hook SBLockScreenManager

- (void)_setUILocked:(BOOL)locked {
    %orig;
    if (locked) dispatch_async(dispatch_get_main_queue(), ^{ XRKGoToUnlockPage(@"lock"); });
}

- (void)_finishUIUnlockFromSource:(int)source withOptions:(id)options {
    %orig;
    dispatch_async(dispatch_get_main_queue(), ^{ XRKGoToUnlockPage(@"unlock"); });
}

%end
%end

void XRKInitHomePage(void) {
    BOOL ok = XRKResponds("SBRootFolderController", @[@"folderView:currentPageIndexDidChange:", @"currentPageIndex",
                                                      @"firstIconPageIndex", @"setCurrentPageIndex:animated:"]) &&
              XRKResponds("SBLockScreenManager", @[@"_finishUIUnlockFromSource:withOptions:", @"_setUILocked:", @"isUILocked"]) &&
              XRKResponds("SBIconController", @[@"iconManager"]);
    id saved = [[XRKPrefs shared] objectForKey:kXRKSbLastHomePage];
    if ([saved respondsToSelector:@selector(longLongValue)]) gXRKLastPage = [saved longLongValue];
    XRKDebugLog(@"[HomePage] ok=%d mode=%ld last=%lld", ok, (long)XRKUnlockPageMode(), gXRKLastPage);
    if (!ok) return;
    %init(XRKHomePage);
    // 注销后：主屏幕建好、还停在锁屏时先翻好（不在启动的这一轮里取单例，见 HANDOFF 的坑）
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        id lsm = [objc_getClass("SBLockScreenManager") sharedInstance];
        if ([lsm respondsToSelector:@selector(isUILocked)] && ((BOOL (*)(id, SEL))objc_msgSend)(lsm, @selector(isUILocked))) XRKGoToUnlockPage(@"boot");
    });
}
