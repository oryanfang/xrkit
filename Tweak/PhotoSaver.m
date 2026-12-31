// 替「设置」里的 xrkit 页面往相册存图片（反馈问题的报告图）。
// 「设置」App 的 Info.plist 没有相册用途说明，它自己存图会被系统直接结束；SpringBoard 自带相册写入权限
// （com.apple.private.tcc.allow 里有 kTCCServicePhotosAdd），所以由设置页把 PNG 写到约定的位置，发通知让这边存，存完回一个通知。
// 只认约定位置上的 PNG，读完就删，太大的不要。
#import "XRKCommon.h"
#import "XRKPhotoSave.h"
#import <UIKit/UIKit.h>

@interface XRKPhotoSaver : NSObject
@end

@implementation XRKPhotoSaver
- (void)image:(UIImage *)image saved:(NSError *)error context:(void *)context {
    XRKDebugLog(@"[PhotoSaver] saved error=%@", error);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         error ? CFSTR(XRK_SAVE_IMAGE_FAILED) : CFSTR(XRK_SAVE_IMAGE_DONE), NULL, NULL, true);
}
@end

static void XRKSaveImageRequested(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        static XRKPhotoSaver *saver;
        if (!saver) saver = [XRKPhotoSaver new];
        NSString *path = @XRK_SAVE_IMAGE_PATH;
        NSData *data = [NSData dataWithContentsOfFile:path];
        [NSFileManager.defaultManager removeItemAtPath:path error:nil];
        static const uint8_t png[8] = { 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n' };
        UIImage *image = data.length > 8 && data.length < 20 * 1024 * 1024 && !memcmp(data.bytes, png, 8) ? [UIImage imageWithData:data] : nil;
        if (!image) {
            [saver image:nil saved:[NSError errorWithDomain:@"xrkit" code:1 userInfo:nil] context:NULL];
            return;
        }
        UIImageWriteToSavedPhotosAlbum(image, saver, @selector(image:saved:context:), NULL);
    });
}

void XRKInitPhotoSaver(void) {
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, XRKSaveImageRequested,
                                    CFSTR(XRK_SAVE_IMAGE_REQUEST), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
}
