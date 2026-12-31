#import "XRKReportImage.h"
#import <CoreImage/CoreImage.h>
#import "XRKReport.h"

static const CGFloat kWidth = 1080, kEdge = 48;

static CGImageRef XRKCreateCode(NSString *text) CF_RETURNS_RETAINED;
static CGImageRef XRKCreateCode(NSString *text) {
    CIFilter *f = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    [f setValue:[text dataUsingEncoding:NSASCIIStringEncoding] forKey:@"inputMessage"];
    [f setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage *image = f.outputImage;
    return image ? [[CIContext contextWithOptions:nil] createCGImage:image fromRect:image.extent] : NULL;
}

UIImage *XRKReportImage(NSString *story, NSString *report) {
    NSString *code = XRKReportCode(story.length ? [NSString stringWithFormat:@"%@\n\n%@", story, report] : report);
    // 上面给人看的只有第一段：版本、机型和设置，其余在二维码里
    NSString *brief = [report componentsSeparatedByString:@"\n\n"].firstObject ?: @"";
    UIColor *ink = [UIColor colorWithWhite:.1 alpha:1];
    NSMutableParagraphStyle *loose = [NSMutableParagraphStyle new];
    loose.lineSpacing = 8;
    NSAttributedString *top = [[NSAttributedString alloc] initWithString:story ?: @"" attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:44 weight:UIFontWeightSemibold], NSForegroundColorAttributeName: ink, NSParagraphStyleAttributeName: loose }];
    NSAttributedString *body = [[NSAttributedString alloc] initWithString:brief attributes:@{
        NSFontAttributeName: [UIFont monospacedSystemFontOfSize:28 weight:UIFontWeightRegular],
        NSForegroundColorAttributeName: [ink colorWithAlphaComponent:.72], NSParagraphStyleAttributeName: loose }];
    CGFloat inside = kWidth - kEdge * 2;
    NSStringDrawingOptions how = NSStringDrawingUsesLineFragmentOrigin;
    CGFloat topH = story.length ? ceil([top boundingRectWithSize:CGSizeMake(inside, CGFLOAT_MAX) options:how context:nil].size.height) + 24 : 0;
    CGFloat bodyH = ceil([body boundingRectWithSize:CGSizeMake(inside, CGFLOAT_MAX) options:how context:nil].size.height);
    CGImageRef qr = code ? XRKCreateCode(code) : NULL;
    // 每个黑白格占整数个像素，边缘才利落
    CGFloat side = qr ? floor(inside / CGImageGetWidth(qr)) * CGImageGetWidth(qr) : 0;
    CGSize size = CGSizeMake(kWidth, kEdge + topH + bodyH + kEdge + side + kEdge);
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
    format.scale = 1;
    format.opaque = YES;
    UIImage *image = [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [UIColor.whiteColor setFill];
        [ctx fillRect:(CGRect){ CGPointZero, size }];
        [top drawWithRect:CGRectMake(kEdge, kEdge, inside, topH) options:how context:nil];
        [body drawWithRect:CGRectMake(kEdge, kEdge + topH, inside, bodyH) options:how context:nil];
        CGContextSetInterpolationQuality(ctx.CGContext, kCGInterpolationNone);
        if (qr) [[UIImage imageWithCGImage:qr] drawInRect:CGRectMake(floor((kWidth - side) / 2), kEdge + topH + bodyH + kEdge, side, side)];
    }];
    CGImageRelease(qr);
    return image;
}
