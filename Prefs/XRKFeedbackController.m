#import "XRKFeedbackController.h"
#import <mach-o/dyld.h>
#import <sys/utsname.h>
#import "XRKLocalize.h"
#import "XRKReport.h"
#import "XRKReportImage.h"
#import "XRKPhotoSave.h"

#pragma mark - 报告内容

// 设置页 plist 里写着的默认值：只列跟默认不一样的设置（开关拨过又拨回来，偏好里也会留着值）
static NSDictionary<NSString *, id> *XRKSettingDefaults(void) {
    NSMutableDictionary *defaults = [NSMutableDictionary dictionary];
    for (NSString *path in [XRKPrefsBundle() pathsForResourcesOfType:@"plist" inDirectory:nil]) {
        for (NSDictionary *item in [NSDictionary dictionaryWithContentsOfFile:path][@"items"]) {
            if (![item isKindOfClass:NSDictionary.class]) continue;
            NSString *key = item[@"key"];
            if ([key isKindOfClass:NSString.class] && item[@"default"]) defaults[key] = item[@"default"];
        }
    }
    return defaults;
}

// 滑块拖回默认值附近也会存下 0.996 这种数，差不到 1% 的当作没改
static BOOL XRKSameSetting(id value, id normal) {
    if ([value isKindOfClass:NSNumber.class] && [normal isKindOfClass:NSNumber.class]) {
        double a = [value doubleValue], b = [normal doubleValue];
        return fabs(a - b) <= MAX(fabs(b), 1) * 0.01;
    }
    return [value isEqual:normal];
}

static NSString *XRKChangedSettings(void) {
    CFStringRef domain = CFSTR("com.xyrith.xrkit");
    CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    NSArray *keys = CFBridgingRelease(CFPreferencesCopyKeyList(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    NSDictionary *prefs = keys.count ? CFBridgingRelease(CFPreferencesCopyMultiple((__bridge CFArrayRef)keys, domain,
                                                                                   kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) : @{};
    NSDictionary *defaults = XRKSettingDefaults();
    NSMutableArray *changed = [NSMutableArray array];
    for (NSString *key in [prefs.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        id v = prefs[key], normal = defaults[key];
        // 数组、字典只写项数：锁定的 App 是哪些不外传
        if ([v isKindOfClass:NSArray.class] || [v isKindOfClass:NSDictionary.class]) {
            if ([v count]) [changed addObject:[NSString stringWithFormat:@"%@=%lu items", key, (unsigned long)[v count]]];
        } else if (normal) {   // 设置页里没有的键是旧版留下的或内部状态，不算设置
            if (XRKSameSetting(v, normal)) continue;
            BOOL fraction = [v isKindOfClass:NSNumber.class] && [v doubleValue] != floor([v doubleValue]);
            [changed addObject:fraction ? [NSString stringWithFormat:@"%@=%.3g", key, [v doubleValue]] : [NSString stringWithFormat:@"%@=%@", key, v]];
        }
    }
    return changed.count ? [changed componentsJoinedByString:@", "] : @"none";
}

static BOOL XRKImageLoaded(NSString *name) {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *path = _dyld_get_image_name(i);
        if (path && [@(path).lastPathComponent isEqualToString:name]) return YES;
    }
    return NO;
}

// 第一段：版本、系统、机型、动过的设置、运行状态。图片上直接印这一段
static NSString *XRKProblemInfo(NSString *version) {
    struct utsname u;
    uname(&u);
    // 「设置」里也注入了 xrkit（控制中心模块加载器）：没加载说明注入有问题；装着 CCSupport 时加载器不工作
    NSString *status = [NSString stringWithFormat:@"Loaded in Settings: %@, CCSupport: %@",
                        XRKImageLoaded(@"xrkit.dylib") ? @"yes" : @"no", XRKImageLoaded(@"CCSupport.dylib") ? @"yes" : @"no"];
    return [NSString stringWithFormat:@"xrkit %@\niOS %@ · %s · roothide\n%@\nChanged settings: %@",
            version ?: @"?", UIDevice.currentDevice.systemVersion, u.machine, status, XRKChangedSettings()];
}

// 设置页 bundle 装在 <越狱根目录>/Library/PreferenceBundles 里，软件包清单从同一个根目录找
static NSString *XRKTweaksInfo(void) {
    NSString *root = XRKPrefsBundle().bundlePath.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent;
    NSString *status = [NSString stringWithContentsOfFile:[root stringByAppendingPathComponent:@"Library/dpkg/status"] encoding:NSUTF8StringEncoding error:nil];
    NSArray *list = XRKTweakList(status);
    return [NSString stringWithFormat:@"Tweaks: %@", status ? [NSString stringWithFormat:@"%lu\n%@", (unsigned long)list.count, [list componentsJoinedByString:@", "]] : @"unreadable"];
}

// 注入了谁就看谁：SpringBoard、「设置」、druid（粘贴提示）。跟 xrkit 有关的在前，崩在同一处的已经合并
static NSArray<NSString *> *XRKCrashes(void) {
    NSString *folder = @"/var/mobile/Library/Logs/CrashReporter";
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    BOOL readable = NO;
    for (NSString *dir in @[ folder, [folder stringByAppendingPathComponent:@"Retired"] ]) {
        NSArray<NSString *> *names = [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil];
        if (names) readable = YES;
        for (NSString *name in names) [paths addObject:[dir stringByAppendingPathComponent:name]];
    }
    if (!readable) return nil;
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *who in @[ @"SpringBoard", @"Preferences", @"druid" ])
        for (NSString *path in XRKNewestCrashes(paths, who, 5))
            [out addObject:XRKCrashSummary([NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil]) ?: [NSString stringWithFormat:@"%@ unreadable", path.lastPathComponent]];
    return XRKMergeCrashes(XRKSortCrashes(out));
}

// 报告统一用英文：要贴进 GitHub Issue，读图工具也按一种写法读
static NSString *XRKWholeReport(NSString *info) {
    NSArray<NSString *> *crashes = XRKCrashes();
    NSString *first = crashes.count ? [@"\n" stringByAppendingString:crashes[0]] : crashes ? @"none" : @"unreadable";
    NSMutableArray *parts = [NSMutableArray arrayWithObjects:info, [NSString stringWithFormat:@"Crash: %@", first], XRKTweaksInfo(), nil];
    // 其余的崩溃放最后：二维码装不下时先丢它们
    if (crashes.count > 1) [parts addObject:[NSString stringWithFormat:@"Other crashes:\n%@", [[crashes subarrayWithRange:NSMakeRange(1, crashes.count - 1)] componentsJoinedByString:@"\n\n"]]];
    return [parts componentsJoinedByString:@"\n\n"];
}

#pragma mark - 页面

@interface XRKFeedbackController () <UITextFieldDelegate>
@end

@implementation XRKFeedbackController {
    NSString *_version;
    UITextField *_story;   // 出了什么问题，写了就放在报告最前面
    UITextView *_text;
    NSString *_report;
    NSMutableArray<UIButton *> *_senders;   // 报告整理好之前不能点
    UIButton *_shareImage;
    BOOL _waitingSave;
}

- (instancetype)initWithVersion:(NSString *)version {
    if ((self = [super initWithNibName:nil bundle:nil])) _version = [version copy];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = XRKL(@"反馈问题");
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;

    _story = [UITextField new];
    _story.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _story.placeholder = XRKL(@"当时在做什么，出了什么问题");
    _story.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    _story.layer.cornerRadius = 10;
    _story.layer.cornerCurve = kCACornerCurveContinuous;
    _story.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 1)];
    _story.leftViewMode = UITextFieldViewModeAlways;
    _story.clearButtonMode = UITextFieldViewModeWhileEditing;
    _story.returnKeyType = UIReturnKeyDone;
    _story.delegate = self;
    [_story.heightAnchor constraintEqualToConstant:44].active = YES;

    UILabel *tip = [self note:XRKL(@"报告里有 xrkit 版本、iOS 版本、机型、改过的设置（锁定的 App 只写数量）、已装的插件和最近的崩溃记录，不含设备标识和文件路径。全文在下面。")];

    _text = [UITextView new];
    _text.editable = NO;
    _text.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    _text.layer.cornerRadius = 10;
    _text.layer.cornerCurve = kCACornerCurveContinuous;
    _text.textContainerInset = UIEdgeInsetsMake(10, 8, 10, 8);
    _text.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    _text.textColor = UIColor.labelColor;
    _text.text = XRKL(@"正在整理…");
    [_text setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisVertical];

    _senders = [NSMutableArray array];
    _shareImage = [self button:XRKL(@"分享图片") filled:NO action:@selector(shareImage)];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[ [self button:XRKL(@"存为图片") filled:YES action:@selector(saveImage)],
                                                                         [self button:XRKL(@"复制") filled:NO action:@selector(copyReport)], _shareImage ]];
    row.spacing = 12;
    row.distribution = UIStackViewDistributionFillEqually;

    UILabel *how = [self note:XRKL(@"先在帖子里说说问题就好。需要看日志时，把图片私信发给作者。图片里有已装插件的清单，不要贴到公开的帖子里。")];
    how.textAlignment = NSTextAlignmentCenter;
    UIButton *github = [self button:XRKL(@"在 GitHub 上反馈") filled:NO action:@selector(openGitHub)];
    [_senders removeObject:github];
    github.enabled = YES;

    UIStackView *page = [[UIStackView alloc] initWithArrangedSubviews:@[ _story, tip, _text, row, how, github ]];
    page.axis = UILayoutConstraintAxisVertical;
    page.spacing = 12;
    [page setCustomSpacing:4 afterView:how];
    page.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:page];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [page.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [page.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-8],
        [page.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
        [page.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20],
    ]];

    // 不用 cancelsTouchesInView：点空白收键盘，按钮照样能点
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self.view action:@selector(endEditing:)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];

    NSString *info = XRKProblemInfo(_version);
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{   // 崩溃日志可能有好几 MB
        NSString *report = XRKWholeReport(info);
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf show:report]; });
    });
}

- (UILabel *)note:(NSString *)text {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    l.textColor = UIColor.secondaryLabelColor;
    l.numberOfLines = 0;
    return l;
}

- (UIButton *)button:(NSString *)title filled:(BOOL)filled action:(SEL)action {
    UIButtonConfiguration *c = filled ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration grayButtonConfiguration];
    c.title = title;
    c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    c.contentInsets = NSDirectionalEdgeInsetsMake(12, 8, 12, 8);
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:nil];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    b.enabled = NO;
    [_senders addObject:b];
    return b;
}

- (BOOL)textFieldShouldReturn:(UITextField *)field { [field resignFirstResponder]; return YES; }

- (NSString *)storyText { return [_story.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; }

// 复制出去的和图片里二维码装的是同一份
- (NSString *)whole {
    NSString *story = self.storyText;
    return story.length ? [NSString stringWithFormat:@"%@\n\n%@", story, _report] : _report;
}

- (void)show:(NSString *)report {
    _report = report;
    _text.text = report;
    for (UIButton *b in _senders) b.enabled = YES;
}

// 「设置」App 没有相册权限，自己存会被系统结束：交给 SpringBoard 存（Tweak/PhotoSaver.m），等它回话
- (void)saveImage {
    NSData *png = UIImagePNGRepresentation(XRKReportImage(self.storyText, _report));
    if (![png writeToFile:@XRK_SAVE_IMAGE_PATH atomically:YES]) {
        [self saveFinished:NO];
        return;
    }
    CFNotificationCenterRef center = CFNotificationCenterGetDarwinNotifyCenter();
    const void *me = (__bridge const void *)self;
    CFNotificationCenterAddObserver(center, me, XRKSaveReply, CFSTR(XRK_SAVE_IMAGE_DONE), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(center, me, XRKSaveReply, CFSTR(XRK_SAVE_IMAGE_FAILED), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    _waitingSave = YES;
    CFNotificationCenterPostNotification(center, CFSTR(XRK_SAVE_IMAGE_REQUEST), NULL, NULL, true);
    // SpringBoard 里的 xrkit 没加载（比如刚装还没注销）就不会回话
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf saveFinished:NO];
    });
}

static void XRKSaveReply(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    XRKFeedbackController *me = (__bridge XRKFeedbackController *)observer;
    BOOL ok = CFEqual(name, CFSTR(XRK_SAVE_IMAGE_DONE));
    dispatch_async(dispatch_get_main_queue(), ^{ [me saveFinished:ok]; });
}

- (void)saveFinished:(BOOL)ok {
    if (!_waitingSave) return;
    _waitingSave = NO;
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge const void *)self);
    if (ok) {
        [self say:XRKL(@"已存到相册") body:XRKL(@"需要看日志时，把这张图私信发给作者")];
        return;
    }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:XRKL(@"图片没有存进相册") message:XRKL(@"可以直接把图片分享出去") preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:XRKL(@"取消") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:XRKL(@"分享图片") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self shareImage]; }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)dealloc {
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge const void *)self);
}

// 分享面板里的「存储图像」也是「设置」自己存，同样会被结束，去掉
- (void)shareImage {
    UIImage *image = XRKReportImage(self.storyText, _report);
    UIActivityViewController *a = [[UIActivityViewController alloc] initWithActivityItems:@[ image ] applicationActivities:nil];
    a.excludedActivityTypes = @[ UIActivityTypeSaveToCameraRoll, UIActivityTypeAssignToContact ];
    a.popoverPresentationController.sourceView = _shareImage;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)say:(NSString *)title body:(NSString *)body {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:body preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:XRKL(@"好") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)copyReport {
    UIPasteboard.generalPasteboard.string = self.whole;
    [self say:XRKL(@"已复制") body:XRKL(@"粘贴到私信里发给作者就可以了")];
}

- (void)openGitHub {
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://github.com/oryanfang/xrkit/issues/new"] options:@{} completionHandler:nil];
}

@end
