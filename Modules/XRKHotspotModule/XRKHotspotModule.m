// xrkit 个人热点：开关「允许其他人加入」（热点服务本身），和系统控制中心网络模块里的热点按钮同一套。
// 系统按钮（ConnectivityModule 的 CCUIConnectivityHotspotViewController，17.3.1 反汇编核对过）：
//   开 / 关 = Netrb 的 _NETRBClientSetGlobalServiceState(client, 1023 / 1022)
//   状态    = _NETRBClientGetGlobalServiceState(client, &state, &reason)，state == 1023 为开
//   client  = _NETRBClientCreate(主队列, 返回 0 的空 block, NULL)，用完 _NETRBClientDestroy
// 注意：WiFiKit 的 setMISDiscoveryState: 只管「可被发现」，热点服务没开时调它不会开热点
#import "../XRKModule.h"
#import <dlfcn.h>

#define XRK_NETRB_ON  1023
#define XRK_NETRB_OFF 1022

typedef void *(*XRKNETRBCreateFn)(dispatch_queue_t, id, void *);
typedef void (*XRKNETRBDestroyFn)(void *);
typedef BOOL (*XRKNETRBGetStateFn)(void *, int *, int *);
typedef BOOL (*XRKNETRBSetStateFn)(void *, int);

static XRKNETRBCreateFn gNetrbCreate;
static XRKNETRBDestroyFn gNetrbDestroy;
static XRKNETRBGetStateFn gNetrbGetState;
static XRKNETRBSetStateFn gNetrbSetState;

static BOOL XRKNetrbLoad(void) {
    static BOOL ok;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *h = dlopen("/System/Library/PrivateFrameworks/Netrb.framework/Netrb", RTLD_NOW);
        if (!h) return;
        gNetrbCreate = (XRKNETRBCreateFn)dlsym(h, "_NETRBClientCreate");
        gNetrbDestroy = (XRKNETRBDestroyFn)dlsym(h, "_NETRBClientDestroy");
        gNetrbGetState = (XRKNETRBGetStateFn)dlsym(h, "_NETRBClientGetGlobalServiceState");
        gNetrbSetState = (XRKNETRBSetStateFn)dlsym(h, "_NETRBClientSetGlobalServiceState");
        ok = gNetrbCreate && gNetrbDestroy && gNetrbGetState && gNetrbSetState;
    });
    return ok;
}

// 用一个临时 client 做一件事（系统按钮也是每次建、用完就销毁）
static void XRKNetrbWithClient(void (^body)(void *client)) {
    if (!XRKNetrbLoad()) return;
    void *client = gNetrbCreate(dispatch_get_main_queue(), ^int(void) { return 0; }, NULL);
    if (!client) return;
    body(client);
    gNetrbDestroy(client);
}

// 状态缓存：isSelected 在控制中心布局时会被频繁调用，每次都同步走一遍 Netrb 的 IPC 太浪费。
// 1 秒内直接用缓存；热点状态变化通知（SpringBoard 的 SBNetworkTetheringStateChangedNotification）来了就作废
static BOOL gHotspotOn;
static CFAbsoluteTime gHotspotReadTime;

static void XRKHotspotInvalidate(void) { gHotspotReadTime = 0; }

static BOOL XRKHotspotIsOn(void) {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - gHotspotReadTime < 1.0) return gHotspotOn;
    __block int state = 0, reason = 0;
    XRKNetrbWithClient(^(void *client) { gNetrbGetState(client, &state, &reason); });
    gHotspotOn = (state == XRK_NETRB_ON);
    gHotspotReadTime = now;
    return gHotspotOn;
}

@interface XRKHotspotModule : CCUIToggleModule
@property (nonatomic, strong) id stateObserver;
@end

@implementation XRKHotspotModule

- (instancetype)init {
    if ((self = [super init])) {
        NSString *const *name = (NSString *const *)dlsym(RTLD_DEFAULT, "SBNetworkTetheringStateChangedNotification");
        if (name && *name) {
            __weak typeof(self) weakSelf = self;
            self.stateObserver = [[NSNotificationCenter defaultCenter] addObserverForName:*name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                XRKHotspotInvalidate();
                [weakSelf refreshState];
            }];
        }
    }
    return self;
}

- (void)dealloc {
    if (_stateObserver) [[NSNotificationCenter defaultCenter] removeObserver:_stateObserver];
}

- (UIImage *)iconGlyph { return XRKGlyph(@"personalhotspot"); }
- (UIColor *)selectedColor { return UIColor.systemGreenColor; }

- (BOOL)isSelected {
    return XRKHotspotIsOn();
}

- (void)setSelected:(BOOL)selected {
    XRKNetrbWithClient(^(void *client) { gNetrbSetState(client, selected ? XRK_NETRB_ON : XRK_NETRB_OFF); });
    gHotspotOn = selected;
    gHotspotReadTime = CFAbsoluteTimeGetCurrent();
    [super setSelected:selected];
    // 服务启动要一会儿，或者被系统拒绝（比如蜂窝数据关着）：稍后按实际状态刷新，免得按钮亮着热点却没开
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        XRKHotspotInvalidate();
        [weakSelf refreshState];
    });
}

@end
