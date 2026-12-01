// xrkit 屏幕常亮：打开后不自动变暗 / 锁屏，再点一下恢复。
// 用 SpringBoard 的空闲计时器开关：[[UIApp pluginUserAgent] setIdleTimerDisabled:forReason:]（SBUserAgent）。
//   YES → SBIdleTimerGlobalCoordinator -acquireIdleTimerDisableAssertionForReason:，assertion 按 reason 存在 SBUserAgent 里；
//   NO  → 按同一个 reason 取出来 -invalidate。系统在控制中心打开、横幅弹出时也是这一套。
// （以前用的 SBBacklightController -preventIdleSleep 只管「熄屏后系统别休眠」，不管自动锁屏，所以开了没用）
// 状态只在这次 SpringBoard 运行期间有效（注销后恢复正常自动锁定，避免忘了关一直亮着）；按锁屏键照常能锁。
#import "../XRKModule.h"

@interface XRKKeepAwakeModule : CCUIToggleModule
@end

static NSString *const kXRKKeepAwakeReason = @"com.xyrith.xrkit.keepawake";

static id XRKUserAgent(void) {
    id app = UIApplication.sharedApplication;
    return [app respondsToSelector:@selector(pluginUserAgent)] ? ((id (*)(id, SEL))objc_msgSend)(app, @selector(pluginUserAgent)) : nil;
}

@implementation XRKKeepAwakeModule

- (UIImage *)iconGlyph { return XRKGlyph(@"cup.and.saucer"); }
- (UIImage *)selectedIconGlyph { return XRKGlyph(@"cup.and.saucer.fill"); }
- (UIColor *)selectedColor { return UIColor.systemBrownColor; }

// 以 SpringBoard 里的真实状态为准
- (BOOL)isSelected {
    id agent = XRKUserAgent();
    if (![agent respondsToSelector:@selector(isIdleTimerDisabledForReason:)]) return NO;
    return ((BOOL (*)(id, SEL, id))objc_msgSend)(agent, @selector(isIdleTimerDisabledForReason:), kXRKKeepAwakeReason);
}

- (void)setSelected:(BOOL)selected {
    id agent = XRKUserAgent();
    if ([agent respondsToSelector:@selector(setIdleTimerDisabled:forReason:)])
        ((void (*)(id, SEL, BOOL, id))objc_msgSend)(agent, @selector(setIdleTimerDisabled:forReason:), selected, kXRKKeepAwakeReason);
    [super setSelected:[self isSelected]];
}

@end
