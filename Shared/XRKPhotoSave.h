// 设置页 → SpringBoard 代存相册的约定（见 Tweak/PhotoSaver.m）：
// 设置页把 PNG 写到 XRK_SAVE_IMAGE_PATH，发 XRK_SAVE_IMAGE_REQUEST；SpringBoard 存完回 DONE 或 FAILED
#pragma once
#define XRK_SAVE_IMAGE_PATH    "/var/mobile/Library/Caches/com.xyrith.xrkit.save-image.png"
#define XRK_SAVE_IMAGE_REQUEST "com.xyrith.xrkit/save-image"
#define XRK_SAVE_IMAGE_DONE    "com.xyrith.xrkit/save-image-done"
#define XRK_SAVE_IMAGE_FAILED  "com.xyrith.xrkit/save-image-failed"
