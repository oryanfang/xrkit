// 隐藏「“某 App”已从“另一个 App / 其他设备”粘贴」的提示（只拦提示，粘贴照常）
//
// iOS 17（2026-11-20 查清）：这条提示不经过 SpringBoard 的横幅入口，是 DragUI 框架里的守护进程 druid 自己显示的：
//   DRPasteAnnouncer（druid 主程序里，协议 DRPasteAnnouncing）
//     -announcePaste:                               ← 「已从 xx 粘贴」，没有回调，不执行就不显示。拦这个
//     -requestAuthorizationForPaste:replyHandler:   ← 「允许粘贴吗？」授权弹窗，要回调结果，不碰
//     -announceDeniedPaste                          ← 「不允许粘贴」，不碰
//   DRRemotePasteAnnouncer（同一个协议，另一个类）：从其他设备（通用剪贴板，比如 Mac）粘贴时用它，
//     也要拦它的 -announcePaste:（第一版只拦了上面那个，从 Mac 粘贴照样弹）
// 所以 xrkit 也注入 druid（xrkit.plist 的 Executables），在里面只装这一个 hook。
//
// druid 在沙盒里，不一定读得到 xrkit 的偏好，也写不了调试日志 → 都走 Darwin 通知：
//   - SpringBoard 把开关值写进通知的状态值（notify_set_state），druid 每次发提示前读一下（notify_get_state）
//   （试过让 druid 反过来发通知给 SpringBoard 写调试日志，收不到——沙盒不让 druid 发，只能读）
// 系统还有个备用通道（druid 用不了时 pasted 改用 CFUserNotification 提示），平时用不到，没处理。
//
// 从其他设备粘贴大的内容（比如 Mac 上复制的照片）时，传输期间还会弹「Pasting from "xx"…」转圈框 + 取消按钮，
// 同一个开关也把它藏掉，做法见下面 SpringBoard 部分。
#import "XRKCommon.h"
#import <notify.h>

#define XRK_PASTE_STATE   "com.xyrith.xrkit/hidePasteBanner"

#pragma mark - druid 里

static int gXRKPasteToken = NOTIFY_TOKEN_INVALID;

static BOOL XRKPasteBannerHidden(void) {
    if (gXRKPasteToken == NOTIFY_TOKEN_INVALID && notify_register_check(XRK_PASTE_STATE, &gXRKPasteToken) != NOTIFY_STATUS_OK) return NO;
    uint64_t state = 0;
    notify_get_state(gXRKPasteToken, &state);
    return state == 1;
}

%group XRKDruidPaste
%hook DRPasteAnnouncer

- (void)announcePaste:(id)announcement {
    if (XRKPasteBannerHidden()) return;
    %orig;
}

%end
%end

%group XRKDruidRemotePaste
%hook DRRemotePasteAnnouncer

- (void)announcePaste:(id)announcement {
    if (XRKPasteBannerHidden()) return;
    %orig;
}

%end
%end

void XRKInitDruidPaste(void) {
    if (XRKResponds("DRPasteAnnouncer", @[@"announcePaste:"])) %init(XRKDruidPaste);
    if (XRKResponds("DRRemotePasteAnnouncer", @[@"announcePaste:"])) %init(XRKDruidRemotePaste);
}

#pragma mark - SpringBoard 里：把开关值告诉 druid

static int gXRKPasteStateToken = NOTIFY_TOKEN_INVALID;

static void XRKSetPasteState(uint64_t value) {
    if (gXRKPasteStateToken == NOTIFY_TOKEN_INVALID && notify_register_check(XRK_PASTE_STATE, &gXRKPasteStateToken) != NOTIFY_STATUS_OK) return;
    notify_set_state(gXRKPasteStateToken, value);
}

static void XRKPublishPasteState(void) { XRKSetPasteState(XRKOn(kXRKHidePasteBanner) ? 1 : 0); }

void XRKDisableDruidPaste(void) { XRKSetPasteState(0); }

// 「Pasting from "xx"…」转圈框（2026-11-29 反汇编 + 真机确认）：是通用剪贴板守护进程 useractivityd 建的 CFUserNotification
// （UASharedPasteboardClientController -showProgressUI:，带扩展标识 com.apple.UserActivity.UASharedPasteboardiOSUI），
// 由 SpringBoard 建 SBUserNotificationAlert、交给 SBAlertItemsController -activateAlertItem:animated: 显示。这里不让它显示；
// 数据照常传，传完 useractivityd 照常 CFUserNotificationCancel，SpringBoard 只是去掉一个没显示的提示。代价：传输中没有进度、没法取消。
// （试过注入 useractivityd 不执行 -showProgressUI:，在手机上点「粘贴」时框照样出现，所以拦在 SpringBoard，也就不用多注入一个进程）
#define XRK_UA_PASTE_EXT @"com.apple.UserActivity.UASharedPasteboardiOSUI"

%group XRKSBPasteProgress
%hook SBAlertItemsController

- (void)activateAlertItem:(id)item animated:(BOOL)animated {
    if (XRKOn(kXRKHidePasteBanner) && [item isKindOfClass:XRKClass("SBUserNotificationAlert")]) {
        id ext = XRKSafeCall(item, @"extensionIdentifier");
        if ([ext isKindOfClass:NSString.class] && [ext isEqualToString:XRK_UA_PASTE_EXT]) {
            XRKDebugLog(@"[Banners] blocked paste progress alert");
            return;
        }
    }
    %orig;
}

%end
%end

void XRKInitBanners(void) {
    if (XRKResponds("SBAlertItemsController", @[@"activateAlertItem:animated:"]) &&
        XRKResponds("SBUserNotificationAlert", @[@"extensionIdentifier"])) %init(XRKSBPasteProgress);
    XRKPublishPasteState();
    XRKAddRefresher(@[kXRKHidePasteBanner], ^{ XRKPublishPasteState(); });
    XRKDebugLog(@"[Banners] state published, hide=%d", XRKOn(kXRKHidePasteBanner));
}
