// xrkit 屏幕常亮：打开后不自动变暗 / 锁屏，再点一下恢复。
// 用 SpringBoard 的空闲计时器开关：[[UIApp pluginUserAgent] setIdleTimerDisabled:forReason:]（SBUserAgent）。
//   YES → SBIdleTimerGlobalCoordinator -acquireIdleTimerDisableAssertionForReason:，assertion 按 reason 存在 SBUserAgent 里；
//   NO  → 按同一个 reason 取出来 -invalidate。系统在控制中心打开、横幅弹出时也是这一套。
// （以前用的 SBBacklightController -preventIdleSleep 只管「熄屏后系统别休眠」，不管自动锁屏，所以开了没用）
// 状态只在这次 SpringBoard 运行期间有效（注销后恢复正常自动锁定，避免忘了关一直亮着）；按锁屏键照常能锁。
// 只在解锁状态生效：锁屏时（含被通知点亮的锁屏界面）先放掉 assertion，照常自动熄屏，解锁后再拿回来，
// 否则夜里来条通知点亮屏幕就会一直亮到有人去按。锁屏 / 解锁靠加载器发的 XRK_UI_LOCK_NOTIFICATION。
#import "../XRKModule.h"

@interface XRKKeepAwakeModule : CCUIToggleModule
@end

static NSString *const kXRKKeepAwakeReason = @"com.xyrith.xrkit.keepawake";

static id XRKUserAgent(void) {
    id app = UIApplication.sharedApplication;
    return [app respondsToSelector:@selector(pluginUserAgent)] ? ((id (*)(id, SEL))objc_msgSend)(app, @selector(pluginUserAgent)) : nil;
}

// 开关表示要不要常亮；assertion 只在解锁时真正持有
static BOOL gXRKKeepAwakeWanted;

static void XRKKeepAwakeApply(BOOL on) {
    id agent = XRKUserAgent();
    if ([agent respondsToSelector:@selector(setIdleTimerDisabled:forReason:)])
        ((void (*)(id, SEL, BOOL, id))objc_msgSend)(agent, @selector(setIdleTimerDisabled:forReason:), on, kXRKKeepAwakeReason);
}

static BOOL XRKUILocked(void) {
    id lsm = XRKShared("SBLockScreenManager");
    return [lsm respondsToSelector:@selector(isUILocked)] && ((BOOL (*)(id, SEL))objc_msgSend)(lsm, @selector(isUILocked));
}

@implementation XRKKeepAwakeModule

- (instancetype)init {
    if ((self = [super init])) {
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            [[NSNotificationCenter defaultCenter] addObserverForName:XRK_UI_LOCK_NOTIFICATION object:nil queue:NSOperationQueue.mainQueue
                                                          usingBlock:^(NSNotification *note) {
                if (!gXRKKeepAwakeWanted) return;
                XRKKeepAwakeApply(![note.userInfo[@"locked"] boolValue]);
            }];
        });
    }
    return self;
}

- (UIImage *)iconGlyph { return XRKGlyph(@"cup.and.saucer"); }
- (UIImage *)selectedIconGlyph { return XRKGlyph(@"cup.and.saucer.fill"); }
- (UIColor *)selectedColor { return UIColor.systemBrownColor; }

- (BOOL)isSelected {
    return gXRKKeepAwakeWanted;
}

- (void)setSelected:(BOOL)selected {
    gXRKKeepAwakeWanted = selected;
    // 在锁屏界面的控制中心里打开：先记下，解锁后才生效
    XRKKeepAwakeApply(selected && !XRKUILocked());
    [super setSelected:selected];
}

@end
