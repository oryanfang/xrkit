#!/usr/bin/env python3
# 生成 Prefs/Resources 下的设置页 plist（Root / SpringBoard / LockScreen / ControlCenter / Switcher / Beta）。
# 改设置页就改这里，然后运行：python3 Prefs/make_plists.py
#
# 写法约定（紧凑排版）：
# - 多选项用单行列表（PSLinkListCell，点进去选，右边显示当前值），长说明放进列表页底部（message）
# - 滑块用单行 XRKSliderCell，同一组 name_chars 写成一样，滑块左端才对齐
# - 需要注销才生效的项：respring=True → 名字后面显示橙色小标签「需注销」，说明文字里不再重复
# - 即时生效不写；「下次打开控制中心 / 多任务生效」这类才在组底部说明
import plistlib, os

DOMAIN = "com.xyrith.xrkit"
NOTIFY = "com.xyrith.xrkit/prefschanged"
# 版本号从 control 读（升版本只改 control）
VERSION = next(l.split(":", 1)[1].strip() for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "control"))
               if l.startswith("Version:"))
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Resources")


def group(label=None, footer=None):
    d = {"cell": "PSGroupCell"}
    if label: d["label"] = label
    if footer: d["footerText"] = footer
    return d


def _pref(d, key, default, respring, requires):
    d.update({"key": key, "default": default, "defaults": DOMAIN, "PostNotification": NOTIFY})
    if respring: d["xrkRespring"] = True
    if requires: d["xrkRequires"] = requires
    return d


def switch(label, key, default=False, respring=False, requires=None):
    return _pref({"cell": "PSSwitchCell", "label": label}, key, default, respring, requires)


def choice(label, key, values, titles, default, short=None, message=None, respring=False, requires=None):
    d = {"cell": "PSLinkListCell", "detail": "PSListItemsController", "label": label,
         "validValues": values, "validTitles": titles}
    if short: d["shortTitles"] = short
    if message: d["staticTextMessage"] = message
    return _pref(d, key, default, respring, requires)


def slider(label, key, default, lo, hi, fmt, name_chars, requires=None):
    d = {"cell": "PSStaticTextCell", "cellClass": "XRKSliderCell", "label": label,
         "min": lo, "max": hi, "xrkFormat": fmt, "xrkNameChars": name_chars}
    return _pref(d, key, default, False, requires)


def value(label, text):
    # 只读的一行：名字在左、值在右（XRKSubListController -xrkStaticValue: 返回 xrkValue）
    return {"cell": "PSTitleValueCell", "label": label, "get": "xrkStaticValue:", "xrkValue": text}


def button(label, action):
    return {"cell": "PSButtonCell", "label": label, "action": action}


def link(label, plist, icon=None):
    d = {"cell": "PSLinkCell", "label": label, "detail": "XRKSubListController", "plistName": plist}
    if icon and os.path.exists(os.path.join(OUT, icon)): d["icon"] = icon   # 图标还没画好时先不写
    return d


PAGES = {}

PAGES["Root"] = ("xrkit", [
    group(),
    switch("启用 xrkit", "enabled", True, respring=True),
    group(),
    link("主屏幕", "SpringBoard", "SpringBoard.png"),
    link("图标", "Icons", "Icons.png"),
    link("锁屏", "LockScreen", "LockScreen.png"),
    link("控制中心", "ControlCenter", "ControlCenter.png"),
    link("多任务", "Switcher", "Switcher.png"),
    group("实验", "还在测试、可能不稳定的功能。"),
    link("Beta", "Beta", "Beta.png"),
    group(),
    # 关于的图标用 xrkit 自己的图标（About.png 由 make_logo.swift 导出）
    link("关于", "About", "About.png"),
    # 注销在导航栏右上角（XRKRootListController -viewDidLoad）
])

PAGES["About"] = ("关于", [
    # 只写验证过的，避免夸大：iOS 15、16 能装但没测过，不写"支持"
    group(None, "只在 iOS 17.3.1 上测试过。需要 roothide 越狱环境，只装了巨魔的手机用不了。打开本页时会到 GitHub 查一次有没有新版本。"),
    # 版本行：打开关于页时查 GitHub 最新 Release，有新版就显示「有新版 x.x.x」，点开是 Release 页（XRKSubListController）
    dict(value("版本", VERSION), get="xrkVersionValue:", xrkVersion=True),
    value("作者", "xyrith"),
    value("适用系统", "iOS 17"),
    value("越狱环境", "roothide"),
    # 设置页语言（只影响设置页，XRKLocalize.h）：0 跟随系统 / 1 中文 / 2 English；改了马上重新加载，不用注销
    group(),
    choice("语言", "prefsLanguage", [0, 1, 2], ["跟随系统", "中文", "English"], 0, short=["跟随系统", "中文", "English"]),
    group("软件源与反馈", "软件源地址：https://oryanfang.github.io/repo/\n「反馈问题」会整理一份问题报告，先看全文，再存成带二维码的图片私信给作者，或者去 GitHub 提。"),
    button("软件源", "xrkOpenRepo"),
    button("反馈问题", "xrkOpenIssues"),
    button("Discord", "xrkOpenDiscord"),
    # 捐赠：打开微信赞赏码页（XRKDonateController）
    group(None, "xrkit 免费使用。喜欢的话可以请作者喝杯咖啡。"),
    button("捐赠", "xrkDonate"),
    group(None, "把 xrkit 的所有开关和滑块恢复成默认值，多任务里锁定的 App 也会清空。完成后需要注销。"),
    button("重置所有设置", "xrkResetAll"),
])

PAGES["SpringBoard"] = ("主屏幕", [
    group("隐藏", "「底部搜索按钮」和系统设置里的同一个开关同步。"),
    switch("底部横条", "hideHomeBar"),
    switch("负一屏", "sbHideTodayPage"),
    switch("App 资源库", "sbHideAppLibrary", respring=True),
    switch("页面圆点", "sbHidePageDots"),
    # 不存 xrkit 偏好，直接读写系统设置（XRKRootListController.m 里的 xrkHideSearch）
    {"cell": "PSSwitchCell", "label": "底部搜索按钮", "id": "xrkHideSearch",
     "get": "xrkHideSearch:", "set": "setXrkHideSearch:specifier:"},

    group("布局", "行列数只能比系统多，图标放不下时会自动缩小一点；改回系统后，多出来的图标会被挪到后面的页。"
                 "隐藏「完成」后，点按空白处或从底部上滑退出编辑。"),
    choice("每页列数", "sbColumns", [4, 5, 6], ["4 列（系统）", "5 列", "6 列"], 4, short=["4", "5", "6"], respring=True),
    choice("每页行数", "sbRows", [6, 7, 8], ["6 行（系统）", "7 行", "8 行"], 6, short=["6", "7", "8"], respring=True),
    switch("编辑时隐藏「+」", "sbHideEditAddWidget"),
    switch("编辑时隐藏「完成」", "sbHideEditDone"),
    choice("解锁后进入", "sbUnlockPage", [0, 100, 1, 2, 3, 4, 5],
           ["系统", "上次停留的页", "第 1 页", "第 2 页", "第 3 页", "第 4 页", "第 5 页"], 0,
           short=["系统", "上次", "1", "2", "3", "4", "5"],
           message="「系统」：注销后回到第 1 页。\n「上次停留的页」：一直记住你最后停在哪一页，注销后解锁也回到那里。\n「第 N 页」：每次解锁都进入这一页（页数不够时进最后一页）。"),

    group("文件夹", "显示第一个 App 的图标时，文件夹的角标照常显示，点按仍是打开文件夹。"),
    switch("隐藏文件夹背景", "sbHideFolderBackground"),
    switch("显示第一个 App 的图标", "sbFolderFirstIcon"),

    group("Dock", "减少图标数量前，先把多出来的图标拖出 Dock，否则会被系统挪到主屏幕其他位置。"),
    switch("隐藏整个 Dock", "dockHide"),
    choice("背景", "dockBackgroundStyle", [0, 1, 2, 3], ["系统", "透明", "深色", "浅色"], 0),
    choice("图标数量", "dockIconCount", [3, 4, 5, 6], ["3 个", "4 个（系统）", "5 个", "6 个"], 4,
           short=["3", "4", "5", "6"], message="6 个时图标会自动缩小一点才放得下。", respring=True),

    group(None, "截图后直接存进相册，不弹出左下角的缩略图（控制中心的截屏模块也一样）。"
                 "隐藏粘贴提示：不显示顶部「已从 xx 粘贴」，从其他设备粘贴时也不弹「正在粘贴」转圈框，粘贴照常（大的内容要等传完才出现，中途没法取消）。"),
    switch("截图不显示左下角预览", "noScreenshotPreview"),
    switch("隐藏粘贴提示", "hidePasteBanner"),
])

PAGES["Icons"] = ("图标", [
    group("显示", "静止时半透明：碰到屏幕马上恢复，抬手后过一会儿再淡回去。"),
    switch("隐藏图标名称", "sbHideIconLabels"),
    switch("下载时显示百分比", "sbDownloadPercent"),
    choice("点按时震动", "sbTapHaptic", [0, 1, 2, 3], ["关", "轻", "中", "重"], 0),
    switch("静止时半透明", "sbIdleFade"),
    slider("透明度", "sbIdleFadeAlpha", 0.4, 0.1, 1.0, "percent", 3, requires="sbIdleFade"),
    slider("延迟", "sbIdleFadeDelay", 3.0, 0.5, 10.0, "seconds", 3, requires="sbIdleFade"),

    group("角标"),
    switch("隐藏通知角标", "sbHideBadges"),
    switch("角标使用图标主色调", "sbBadgeIconColor"),

    group("长按图标菜单", "「清除角标」只在图标有角标时出现。「强制退出」「重新打开」只在 App 正在运行时出现；强制退出会顺便把多任务里的卡片划掉。"),
    switch("清除角标", "sbMenuClearBadge"),
    switch("复制 Bundle ID", "sbMenuCopyBundleID"),
    switch("强制退出", "sbMenuForceQuit"),
    switch("重新打开", "sbMenuRelaunch"),
])

PAGES["LockScreen"] = ("锁屏", [
    group("隐藏", "隐藏相机按钮后仍能左滑打开相机，要一起禁掉就打开下面的「禁止左滑打开相机」。"),
    switch("手电筒按钮", "lsHideFlashlight"),
    switch("相机按钮", "lsHideCamera"),
    switch("「上滑打开」", "lsHideCallToAction"),
    switch("右上角控制中心提示条", "lsHideCCGrabber"),

    group("手势"),
    switch("禁止左滑打开相机", "lsDisableCameraSwipe", respring=True),
    switch("禁止下滑搜索", "lsDisableSearch"),

    group("面容识别", "识别成功后直接进主屏幕，不用再上滑。屏幕没亮、在小组件页、待机显示时不会自动进入。"
                     "打开「有通知时停在锁屏」后，锁屏上有通知或音乐时会先停下来。"),
    switch("直接进主屏幕", "lsAutoUnlock"),
    switch("有通知时停在锁屏", "lsAutoUnlockStay", True, requires="lsAutoUnlock"),

    group("显示", "充电时电量显示在锁屏底部两个按钮中间。"),
    switch("充电时显示电量", "lsChargePercent"),
    choice("音乐播放器", "lsNowPlaying", [0, 1, 2], ["系统", "暂停后收起", "完全隐藏"], 0,
           message="「暂停后收起」：暂停后播放器马上从锁屏消失（系统会再留一段时间）。\n「完全隐藏」：播放时也不在锁屏显示。"),
])

PAGES["ControlCenter"] = ("控制中心", [
    group("外观", "100% 是系统原样，下次打开控制中心生效。音乐等模块自己画背景，不受「模块背景」影响。"),
    slider("整体背景", "ccBackgroundAlpha", 1.0, 0.0, 1.0, "percent", 4),
    slider("模块背景", "ccModuleAlpha", 1.0, 0.0, 1.0, "percent", 4),
    slider("模块圆角", "ccCornerScale", 1.0, 0.0, 1.5, "percent", 4),

    group("显示"),
    switch("亮度和音量显示百分比", "ccSliderPercent"),
    switch("隐藏状态栏", "ccHideStatusBar"),

    group("更多控件", "打开并注销后，xrkit 自带的控件（注销、锁屏、截屏、VPN、网速、电池等）和其他插件的控件会出现在「设置 › 控制中心」的「更多控制」里，点绿色 ＋ 加进控制中心（不会自动加）；网络、音乐这些原本固定的控件也能在那里移动或删掉。现在的控件排列会保留。那里看不到新控件时，从多任务里划掉「设置」再打开。装了 CCSupport 时这个开关不起作用。"),
    switch("启用更多控件", "ccModuleLoader", respring=True),
])

PAGES["Switcher"] = ("多任务", [
    group(),
    choice("排列样式", "swStyle", [0, 2, 3], ["系统（堆叠）", "网格", "iPad"], 0, short=["系统", "网格", "iPad"],
           message="「网格」：卡片排成网格，上滑和打开、关闭的手感还是 iPhone 那套。\n"
                   "「iPad」：直接用 iPad 的多任务界面和手势。带卡死保护：万一卡住超过 5 秒，会自动改回「系统」并重启桌面。",
           respring=True),

    group("卡片", "长按卡片锁定 / 解锁：锁住的卡片在 App 图标左边显示小锁，划不掉，清除全部时也会跳过。"
                 "内存占用显示在名称栏右边，打开多任务时每 2 秒更新一次。"),
    switch("隐藏名称和图标", "swHideTitles"),
    switch("长按锁定 App", "swLockApps"),
    switch("往下拉清除全部", "swPullDownClear"),
    switch("显示内存占用", "swShowMemory"),

    group("卡片格式", "100% / 0% 是默认样子，下次打开多任务生效；「iPad」样式下要注销才生效。"),
    slider("大小", "swCardScale", 1.0, 0.6, 1.3, "percent", 4),
    slider("圆角", "swCardCorner", 1.0, 0.0, 2.0, "percent", 4),
    slider("间距", "swCardSpacing", 1.0, 0.5, 2.0, "percent", 4),
    slider("上下位置", "swCardYOffset", 0.0, -0.15, 0.15, "signedPercent", 4),
])

PAGES["Beta"] = ("Beta", [
    group(None, "这里的功能还在测试，可能不稳定。遇到桌面卡住、Dock 错位，先关掉这里的开关；"
                "万一反复重启进了安全模式，xrkit 不会加载，回来关掉即可。"),
    group("Mac 风格 Dock", "竖线右边显示在多任务里、但不在 Dock 里的 App，按最近使用排序，点按打开。"
                           "右边有 App 时 Dock 图标会自动缩小排开。"),
    switch("运行中的 App 显示白点", "dockRunningDots"),
    choice("竖线右边的 App", "dockRecentApps", [0, 1, 2, 3], ["关", "1 个", "2 个", "3 个"], 0),
])

# ---- 英文：中文原文 → 英文。系统语言不是中文时显示英文（XRKLocalize.h 的 XRKL / XRKLocalizeSpecifiers）。
# 设置页的文字和 Prefs/*.m 里 XRKL(@"…") 的文字都放这里；下面会检查有没有漏翻的。
EN = {
    # 首页
    "启用 xrkit": "Enable xrkit", "主屏幕": "Home Screen", "锁屏": "Lock Screen", "控制中心": "Control Center",
    "多任务": "App Switcher", "实验": "Experimental", "还在测试、可能不稳定的功能。": "Features still in testing; may be unstable.",
    "关于": "About", "语言": "Language", "跟随系统": "System", "中文": "中文",
    # 关于
    "只在 iOS 17.3.1 上测试过。需要 roothide 越狱环境，只装了巨魔的手机用不了。打开本页时会到 GitHub 查一次有没有新版本。":
        "Only tested on iOS 17.3.1. Requires a roothide jailbreak; it won't work with TrollStore alone. Opening this page checks GitHub once for a new version.",
    "版本": "Version", "作者": "Author", "适用系统": "Supported iOS", "越狱环境": "Jailbreak",
    "软件源与反馈": "Source & Feedback",
    "软件源地址：https://oryanfang.github.io/repo/\n「反馈问题」会整理一份问题报告，先看全文，再存成带二维码的图片私信给作者，或者去 GitHub 提。":
        "Source: https://oryanfang.github.io/repo/\n\"Report an Issue\" puts together a problem report. Read it first, then send it to the author as an image with a QR code in a private message, or open an issue on GitHub.",
    "软件源": "Source", "反馈问题": "Report an Issue", "捐赠": "Donate", "xrkit 免费使用。喜欢的话可以请作者喝杯咖啡。": "xrkit is free. If you like it, you can buy the author a coffee.", "截屏后打开微信 › 扫一扫 › 相册，选这张截图。": "Take a screenshot, then in WeChat tap Scan › Album and choose it. WeChat accepts Visa and Mastercard.", "打开微信": "Open WeChat",
    "把 xrkit 的所有开关和滑块恢复成默认值，多任务里锁定的 App 也会清空。完成后需要注销。":
        "Restores every xrkit switch and slider to its default and clears locked apps in the App Switcher. Respring afterwards.",
    "重置所有设置": "Reset All Settings",
    # 主屏幕
    "隐藏": "Hide", "「底部搜索按钮」和系统设置里的同一个开关同步。": "\"Search Button\" is the same switch as the one in system Settings.",
    "底部横条": "Home Bar", "负一屏": "Today View", "App 资源库": "App Library", "页面圆点": "Page Dots",
    "底部搜索按钮": "Search Button", "图标名称": "Icon Labels", "通知角标": "Notification Badges",
    "文件夹": "Folders", "显示第一个 App 的图标时，文件夹的角标照常显示，点按仍是打开文件夹。":
        "When showing the first app's icon, the folder's badge still shows and tapping still opens the folder.",
    "隐藏文件夹背景": "Hide Folder Background", "显示第一个 App 的图标": "Show First App's Icon",
    "Dock": "Dock", "减少图标数量前，先把多出来的图标拖出 Dock，否则会被系统挪到主屏幕其他位置。":
        "Before lowering the icon count, drag the extra icons out of the Dock, or the system will move them elsewhere on the Home Screen.",
    "隐藏整个 Dock": "Hide Dock", "背景": "Background", "系统": "System", "透明": "Clear", "深色": "Dark", "浅色": "Light",
    "图标数量": "Icon Count", "3 个": "3", "4 个（系统）": "4 (System)", "5 个": "5", "6 个": "6",
    "6 个时图标会自动缩小一点才放得下。": "With 6 icons, they shrink slightly to fit.",
    "图标": "Icons", "静止时半透明：碰到屏幕马上恢复，抬手后过一会儿再淡回去。":
        "Fade When Idle: icons come back as soon as you touch the screen and fade again a moment after you lift your finger.",
    "角标使用图标主色调": "Badges Use Icon Color", "下载时显示百分比": "Download Percentage", "静止时半透明": "Fade When Idle",
    "透明度": "Opacity", "延迟": "Delay",
    "截图": "Screenshots", "截图后直接存进相册，不弹出左下角的缩略图。控制中心里的截屏模块也一样。":
        "Screenshots go straight to Photos without the thumbnail in the corner. Also applies to the Screenshot module in Control Center.",
    "不显示左下角预览": "No Thumbnail Preview",
    # 锁屏
    "隐藏相机按钮后仍能左滑打开相机，要一起禁掉就打开下面的「禁止左滑打开相机」。":
        "With the camera button hidden you can still swipe left for the camera; turn on \"Disable Camera Swipe\" below to block that too.",
    "手电筒按钮": "Flashlight Button", "相机按钮": "Camera Button", "「上滑打开」": "\"Swipe up to open\"",
    "右上角控制中心提示条": "Control Center Hint", "手势": "Gestures",
    "禁止左滑打开相机": "Disable Camera Swipe", "禁止下滑搜索": "Disable Pull-Down Search",
    "面容识别": "Face ID",
    "识别成功后直接进主屏幕，不用再上滑。屏幕没亮、在小组件页、待机显示时不会自动进入。打开「有通知时停在锁屏」后，锁屏上有通知或音乐时会先停下来。":
        "Go straight to the Home Screen after Face ID, no swipe needed. Not when the screen is off, on the widgets page or in StandBy. With \"Stay When Notified\" on, it stops on the Lock Screen when there are notifications or music.",
    "直接进主屏幕": "Unlock to Home Screen", "有通知时停在锁屏": "Stay When Notified",
    "显示": "Display", "充电时电量显示在锁屏底部两个按钮中间。": "While charging, the battery level shows between the two buttons at the bottom.",
    "充电时显示电量": "Battery While Charging", "音乐播放器": "Now Playing", "暂停后收起": "Hide When Paused", "完全隐藏": "Always Hide",
    "「暂停后收起」：暂停后播放器马上从锁屏消失（系统会再留一段时间）。\n「完全隐藏」：播放时也不在锁屏显示。":
        "Hide When Paused: the player leaves the Lock Screen as soon as you pause (the system keeps it a while).\nAlways Hide: never shown on the Lock Screen, even while playing.",
    # 控制中心
    "外观": "Appearance", "100% 是系统原样，下次打开控制中心生效。音乐等模块自己画背景，不受「模块背景」影响。":
        "100% is the system default. Takes effect the next time Control Center opens. Modules like Music draw their own background and aren't affected by \"Module Background\".",
    "整体背景": "Background", "模块背景": "Module Background", "模块圆角": "Corner Radius",
    "亮度和音量显示百分比": "Slider Percentages", "隐藏状态栏": "Hide Status Bar",
    "更多控件": "More Controls",
    "打开并注销后，xrkit 自带的控件（注销、锁屏、截屏、VPN、网速、电池等）和其他插件的控件会出现在「设置 › 控制中心」的「更多控制」里，点绿色 ＋ 加进控制中心（不会自动加）；网络、音乐这些原本固定的控件也能在那里移动或删掉。现在的控件排列会保留。那里看不到新控件时，从多任务里划掉「设置」再打开。装了 CCSupport 时这个开关不起作用。":
        "After turning this on and respringing, xrkit's own controls (respring, lock, screenshot, VPN, network speed, battery…) and other tweaks' controls appear under More Controls in Settings › Control Center; tap the green + to add them (they aren't added automatically). Fixed controls like Connectivity and Music can be moved or removed there too. Your current layout is kept. If the new controls don't show up there, close Settings in the App Switcher and open it again. Has no effect while CCSupport is installed.",
    "启用更多控件": "Enable More Controls",
    # 多任务
    "排列样式": "Layout", "系统（堆叠）": "System (Stack)", "网格": "Grid", "iPad": "iPad",
    "「网格」：卡片排成网格，上滑和打开、关闭的手感还是 iPhone 那套。\n「iPad」：直接用 iPad 的多任务界面和手势。带卡死保护：万一卡住超过 5 秒，会自动改回「系统」并重启桌面。":
        "Grid: cards in a grid, with iPhone gestures and animations.\niPad: the iPad App Switcher and gestures. Has a freeze guard: if it hangs for more than 5 seconds it switches back to System and restarts SpringBoard.",
    "卡片": "Cards", "长按卡片锁定 / 解锁：锁住的卡片在 App 图标左边显示小锁，划不掉，清除全部时也会跳过。内存占用显示在名称栏右边，打开多任务时每 2 秒更新一次。":
        "Long-press a card to lock or unlock it. Locked cards show a lock next to the app icon, can't be swiped away and are skipped by Clear All. "
        "Memory usage appears on the right of the title bar and updates every 2 seconds while the App Switcher is open.",
    "显示内存占用": "Show Memory Usage",
    # 主屏幕 · 布局
    "布局": "Layout",
    "行列数只能比系统多，图标放不下时会自动缩小一点；改回系统后，多出来的图标会被挪到后面的页。隐藏「完成」后，点按空白处或从底部上滑退出编辑。":
        "Columns and rows can only be increased. Icons shrink a little when they don't fit; switching back to the system size moves the extra icons to later pages. "
        "With \"Done\" hidden, tap an empty area or swipe up from the bottom to stop editing.",
    "每页列数": "Columns", "4 列（系统）": "4 (System)", "5 列": "5", "6 列": "6",
    "每页行数": "Rows", "6 行（系统）": "6 (System)", "7 行": "7", "8 行": "8",
    "长按图标菜单": "Icon Menu",
    "「强制退出」「重新打开」只在 App 正在运行时出现；强制退出会顺便把多任务里的卡片划掉。":
        "\"Force Quit\" and \"Relaunch\" only appear while the app is running. Force Quit also removes its card from the App Switcher.",
    "图标": "Icons", "显示": "Display", "角标": "Badges",
    "隐藏图标名称": "Hide Icon Labels", "隐藏通知角标": "Hide Notification Badges", "清除角标": "Clear Badge",
    "「清除角标」只在图标有角标时出现。「强制退出」「重新打开」只在 App 正在运行时出现；强制退出会顺便把多任务里的卡片划掉。":
        "\"Clear Badge\" only appears when the icon has a badge. \"Force Quit\" and \"Relaunch\" only appear while the app is running. Force Quit also removes its card from the App Switcher.",
    "复制 Bundle ID": "Copy Bundle ID", "强制退出": "Force Quit", "重新打开": "Relaunch",
    "点按时震动": "Haptic on Tap", "轻": "Light", "中": "Medium", "重": "Strong",
    "解锁后进入": "After Unlock", "系统": "System", "上次停留的页": "Last Page", "上次": "Last",
    "第 1 页": "Page 1", "第 2 页": "Page 2", "第 3 页": "Page 3", "第 4 页": "Page 4", "第 5 页": "Page 5",
    "「系统」：注销后回到第 1 页。\n「上次停留的页」：一直记住你最后停在哪一页，注销后解锁也回到那里。\n「第 N 页」：每次解锁都进入这一页（页数不够时进最后一页）。":
        "System: back to page 1 after a respring.\nLast Page: remembers the page you were on, even across resprings.\nPage N: opens this page every time you unlock (or the last page if there are fewer).",
    "提示": "Banners",
    "只隐藏屏幕顶部那条提示，粘贴本身照常。从其他设备（通用剪贴板）粘贴的提示也会隐藏。":
        "Only hides the banner at the top of the screen; pasting still works. Also hides it when pasting from another device (Universal Clipboard).",
    "隐藏粘贴提示": "Hide Paste Alerts",
    "截图不显示左下角预览": "No Screenshot Thumbnail",
    "截图后直接存进相册，不弹出左下角的缩略图（控制中心的截屏模块也一样）。隐藏粘贴提示：不显示顶部「已从 xx 粘贴」，从其他设备粘贴时也不弹「正在粘贴」转圈框，粘贴照常（大的内容要等传完才出现，中途没法取消）。":
        "Screenshots go straight to Photos without the thumbnail in the corner (the Screenshot control too). Hide Paste Alerts: no \"Pasted from…\" banner, and no \"Pasting from…\" spinner when pasting from another device. Pasting still works (large items appear once they finish transferring, and can't be cancelled midway).",
    "编辑时隐藏「+」": "Hide \"+\" While Editing", "编辑时隐藏「完成」": "Hide \"Done\" While Editing",
    "隐藏名称和图标": "Hide Titles and Icons", "长按锁定 App": "Long-Press to Lock", "往下拉清除全部": "Pull Down to Clear All",
    "卡片格式": "Card Style", "100% / 0% 是默认样子，下次打开多任务生效；「iPad」样式下要注销才生效。":
        "100% / 0% is the default. Takes effect the next time the App Switcher opens; in the iPad layout it needs a respring.",
    "大小": "Size", "圆角": "Corners", "间距": "Spacing", "上下位置": "Position",
    # Beta
    "这里的功能还在测试，可能不稳定。遇到桌面卡住、Dock 错位，先关掉这里的开关；万一反复重启进了安全模式，xrkit 不会加载，回来关掉即可。":
        "These features are still in testing and may be unstable. If SpringBoard hangs or the Dock looks wrong, turn them off here; if it ends up in Safe Mode, xrkit won't load, so just come back and turn them off.",
    "Mac 风格 Dock": "Mac-Style Dock",
    "竖线右边显示在多任务里、但不在 Dock 里的 App，按最近使用排序，点按打开。右边有 App 时 Dock 图标会自动缩小排开。":
        "Apps in the App Switcher but not in the Dock appear to the right of a divider, most recent first; tap to open. The Dock icons shrink to make room.",
    "运行中的 App 显示白点": "Dots Under Running Apps", "竖线右边的 App": "Recent Apps", "关": "Off", "1 个": "1", "2 个": "2",
    # Prefs/*.m 里的文字
    "需注销": "Respring", "注销": "Respring", "确定要注销（重启 SpringBoard）吗？": "Respring (restart SpringBoard) now?",
    "取消": "Cancel", "有新版 %@": "Update: %@", "在 Sileo 中添加": "Add to Sileo", "复制地址": "Copy URL",
    "已复制": "Copied", "好": "OK", "重置": "Reset",
    "xrkit 的所有开关和滑块都会恢复默认，多任务里锁定的 App 也会清空。确定吗？":
        "All xrkit switches and sliders will go back to their defaults and locked apps will be cleared. Continue?",
    "已重置": "Reset Done", "有些设置要注销后才会完全恢复，现在注销吗？": "Some settings only fully reset after a respring. Respring now?",
    "稍后": "Later", "%.1f 秒": "%.1f s",
    # 反馈问题页（XRKFeedbackController）
    "当时在做什么，出了什么问题": "What were you doing, and what went wrong?",
    "报告里有 xrkit 版本、iOS 版本、机型、改过的设置（锁定的 App 只写数量）、已装的插件和最近的崩溃记录，不含设备标识和文件路径。全文在下面。":
        "The report has the xrkit and iOS versions, device model, changed settings (locked apps as a count only), installed tweaks and recent crash logs. No device identifiers or file paths. The full text is below.",
    "正在整理…": "Preparing…", "分享图片": "Share Image", "复制": "Copy", "在 GitHub 上反馈": "Report on GitHub",
    "先在帖子里说说问题就好。需要看日志时，把图片私信发给作者。图片里有已装插件的清单，不要贴到公开的帖子里。":
        "Start by describing the problem in a post. If the author needs logs, send this image in a private message. It lists your installed tweaks, so don't post it publicly.",
    "粘贴到私信里发给作者就可以了": "Paste it into a private message to the author.",
    "存为图片": "Save Image", "已存到相册": "Saved to Photos", "需要看日志时，把这张图私信发给作者": "If the author needs logs, send this image in a private message.",
    "图片没有存进相册": "Couldn't Save to Photos", "可以直接把图片分享出去": "You can share the image directly instead.",
}
CODE_STRINGS = ["当时在做什么，出了什么问题", "报告里有 xrkit 版本、iOS 版本、机型、改过的设置（锁定的 App 只写数量）、已装的插件和最近的崩溃记录，不含设备标识和文件路径。全文在下面。",
                "正在整理…", "分享图片", "复制", "在 GitHub 上反馈", "先在帖子里说说问题就好。需要看日志时，把图片私信发给作者。图片里有已装插件的清单，不要贴到公开的帖子里。",
                "粘贴到私信里发给作者就可以了", "反馈问题", "存为图片", "已存到相册", "需要看日志时，把这张图私信发给作者", "图片没有存进相册", "可以直接把图片分享出去",
                "截屏后打开微信 › 扫一扫 › 相册，选这张截图。", "打开微信", "需注销", "注销", "确定要注销（重启 SpringBoard）吗？", "取消", "有新版 %@", "在 Sileo 中添加", "复制地址",
                "已复制", "好", "重置", "xrkit 的所有开关和滑块都会恢复默认，多任务里锁定的 App 也会清空。确定吗？", "已重置",
                "有些设置要注销后才会完全恢复，现在注销吗？", "稍后", "%.1f 秒", "重置所有设置", "软件源"]

def page_strings(title, items):
    out = [title]
    for it in items:
        for k in ("label", "footerText", "staticTextMessage"):
            if it.get(k): out.append(it[k])
        for k in ("validTitles", "shortTitles"):
            out += it.get(k, [])
    return out

needed = set(CODE_STRINGS)
for title, items in PAGES.values():
    needed.update(t for t in page_strings(title, items) if any(ord(c) > 127 for c in t))   # 纯英文 / 数字不用翻
missing = sorted(t for t in needed if t not in EN)
assert not missing, "这些文字还没有英文：\n" + "\n".join(missing)
for lang, table in (("en", EN), ("zh-Hans", {})):   # 中文用原文（空表 = 查不到就用原文）
    d = os.path.join(OUT, lang + ".lproj")
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "Localizable.strings"), "wb") as f:
        plistlib.dump({k: table[k] for k in sorted(needed)} if table else {}, f, sort_keys=True)

for name, (title, items) in PAGES.items():
    with open(os.path.join(OUT, name + ".plist"), "wb") as f:
        plistlib.dump({"title": title, "items": items}, f, sort_keys=True)
    print(f"{name}.plist  {len(items)} 项")
