#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <sys/sysctl.h>
#import <sys/utsname.h>
#import <dlfcn.h>
#import <substrate.h>

#define PREFS_DOMAIN @"com.vn.spoofos18"
#define ROOTLESS_PREFS_PATH @"/var/jb/var/mobile/Library/Preferences/com.vn.spoofos18.plist"
#define ROOTFUL_PREFS_PATH @"/var/mobile/Library/Preferences/com.vn.spoofos18.plist"
#define SHARED_LOG_DIR @"/var/jb/var/mobile/Library/Preferences"

// Trạng thái tĩnh lưu trong RAM để giữ nguyên tác dụng kể cả khi bật vnodebypass sau lúc mở app
static BOOL gIsActiveForCurrentApp = NO;
static NSString *gBundleID = nil;
static NSString *gSpoofVersion = @"18.0";
static NSString *gSpoofBuild = @"22A3354";
static NSString *gSpoofDarwinRelease = @"24.0.0";
static NSInteger gMajorVersion = 18;
static NSInteger gMinorVersion = 0;
static NSInteger gPatchVersion = 0;

static NSString *gAppLocalLogPath = nil;
static dispatch_queue_t gLogQueue = nil;

// Bảng ánh xạ chuẩn 1-1: Version -> Build & Darwin Release
static NSDictionary *SOSVersionBuildMap(void) {
    return @{
        @"17.0":   @{@"build": @"21A329",  @"darwin": @"23.0.0"},
        @"17.1":   @{@"build": @"21B74",   @"darwin": @"23.1.0"},
        @"17.2":   @{@"build": @"21C62",   @"darwin": @"23.2.0"},
        @"17.3":   @{@"build": @"21D50",   @"darwin": @"23.3.0"},
        @"17.4":   @{@"build": @"21E219",  @"darwin": @"23.4.0"},
        @"17.5":   @{@"build": @"21F79",   @"darwin": @"23.5.0"},
        @"17.6":   @{@"build": @"21G80",   @"darwin": @"23.6.0"},
        @"17.7":   @{@"build": @"21H16",   @"darwin": @"23.6.0"},
        @"18.0":   @{@"build": @"22A3354", @"darwin": @"24.0.0"},
        @"18.0.1": @{@"build": @"22A3370", @"darwin": @"24.0.0"},
        @"18.1":   @{@"build": @"22B83",   @"darwin": @"24.1.0"},
        @"18.1.1": @{@"build": @"22B91",   @"darwin": @"24.1.0"},
        @"18.2":   @{@"build": @"22C152",  @"darwin": @"24.2.0"},
        @"18.2.1": @{@"build": @"22C161",  @"darwin": @"24.2.0"},
        @"18.3":   @{@"build": @"22D63",   @"darwin": @"24.3.0"}
    };
}

static void SOSAppendDataToFile(NSData *data, NSString *filePath) {
    if (!data || !filePath) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:filePath]) {
        [data writeToFile:filePath atomically:YES];
    } else {
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:filePath];
        if (fh) {
            [fh seekToEndOfFile];
            [fh writeData:data];
            [fh closeFile];
        }
    }
}

static void SOSWriteLog(NSString *gate, NSString *detail) {
    if (!gIsActiveForCurrentApp || !gLogQueue) return;

    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    [fmt setDateFormat:@"HH:mm:ss.SSS"];
    NSString *ts = [fmt stringFromDate:[NSDate date]];
    NSString *line = [NSString stringWithFormat:@"[%@] [%@] %@ -> %@\n", ts, gBundleID ?: @"unknown", gate, detail];

    dispatch_async(gLogQueue, ^{
        NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
        if (!data) return;

        // 1. Ghi vào thư mục tmp của sandbox app (luôn ghi được kể cả khi vnodebypass ẩn /var/jb)
        SOSAppendDataToFile(data, gAppLocalLogPath);

        // 2. Thử ghi thêm ra file log dùng chung nếu tiến trình có quyền ghi ngoài sandbox
        NSString *sharedLog = [SHARED_LOG_DIR stringByAppendingPathComponent:@"com.vn.spoofos18.log"];
        SOSAppendDataToFile(data, sharedLog);
    });
}

// ============================================================================
// CỬA 1: UIDevice
// ============================================================================
%group SpoofHooks

%hook UIDevice
- (NSString *)systemVersion {
    NSString *orig = %orig;
    SOSWriteLog(@"1. UIDevice.systemVersion", [NSString stringWithFormat:@"Goc: %@ | Gia: %@", orig, gSpoofVersion]);
    return gSpoofVersion;
}
%end

// ============================================================================
// CỬA 2: NSProcessInfo
// ============================================================================
%hook NSProcessInfo
- (NSOperatingSystemVersion)operatingSystemVersion {
    NSOperatingSystemVersion ver;
    ver.majorVersion = gMajorVersion;
    ver.minorVersion = gMinorVersion;
    ver.patchVersion = gPatchVersion;
    SOSWriteLog(@"2. NSProcessInfo.operatingSystemVersion", [NSString stringWithFormat:@"Gia: %ld.%ld.%ld", (long)gMajorVersion, (long)gMinorVersion, (long)gPatchVersion]);
    return ver;
}

- (NSString *)operatingSystemVersionString {
    NSString *orig = %orig;
    NSString *fakeStr = [NSString stringWithFormat:@"Version %@ (Build %@)", gSpoofVersion, gSpoofBuild];
    SOSWriteLog(@"2b. NSProcessInfo.operatingSystemVersionString", [NSString stringWithFormat:@"Goc: %@ | Gia: %@", orig, fakeStr]);
    return fakeStr;
}

- (BOOL)isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion)version {
    BOOL result = NO;
    if (gMajorVersion > version.majorVersion) result = YES;
    else if (gMajorVersion == version.majorVersion) {
        if (gMinorVersion > version.minorVersion) result = YES;
        else if (gMinorVersion == version.minorVersion) {
            result = (gPatchVersion >= version.patchVersion);
        }
    }
    SOSWriteLog(@"2c. NSProcessInfo.isOperatingSystemAtLeastVersion", [NSString stringWithFormat:@"Hoi: %ld.%ld.%ld -> Tra ve: %@", (long)version.majorVersion, (long)version.minorVersion, (long)version.patchVersion, result ? @"YES" : @"NO"]);
    return result;
}
%end

// ============================================================================
// CỬA 3 & 4: MobileGestalt (ProductVersion, BuildVersion, OSVersion)
// ============================================================================
static CFTypeRef (*orig_MGCopyAnswer)(CFStringRef property, CFDictionaryRef options);
static CFTypeRef hook_MGCopyAnswer(CFStringRef property, CFDictionaryRef options) {
    if (property && gIsActiveForCurrentApp) {
        NSString *key = (__bridge NSString *)property;
        if ([key isEqualToString:@"ProductVersion"] || [key isEqualToString:@"OSVersion"]) {
            SOSWriteLog(@"3. MobileGestalt (MGCopyAnswer)", [NSString stringWithFormat:@"Key: %@ -> Gia: %@", key, gSpoofVersion]);
            return CFBridgingRetain([gSpoofVersion copy]);
        }
        if ([key isEqualToString:@"BuildVersion"]) {
            SOSWriteLog(@"4. MobileGestalt (MGCopyAnswer)", [NSString stringWithFormat:@"Key: %@ -> Gia: %@", key, gSpoofBuild]);
            return CFBridgingRetain([gSpoofBuild copy]);
        }
    }
    return orig_MGCopyAnswer ? orig_MGCopyAnswer(property, options) : NULL;
}

static CFStringRef (*orig_MGGetStringAnswer)(CFStringRef property);
static CFStringRef hook_MGGetStringAnswer(CFStringRef property) {
    if (property && gIsActiveForCurrentApp) {
        NSString *key = (__bridge NSString *)property;
        if ([key isEqualToString:@"ProductVersion"] || [key isEqualToString:@"OSVersion"]) {
            SOSWriteLog(@"3b. MobileGestalt (MGGetStringAnswer)", [NSString stringWithFormat:@"Key: %@ -> Gia: %@", key, gSpoofVersion]);
            return (CFStringRef)CFBridgingRetain([gSpoofVersion copy]);
        }
        if ([key isEqualToString:@"BuildVersion"]) {
            SOSWriteLog(@"4b. MobileGestalt (MGGetStringAnswer)", [NSString stringWithFormat:@"Key: %@ -> Gia: %@", key, gSpoofBuild]);
            return (CFStringRef)CFBridgingRetain([gSpoofBuild copy]);
        }
    }
    return orig_MGGetStringAnswer ? orig_MGGetStringAnswer(property) : NULL;
}

// ============================================================================
// CỬA 5: sysctlbyname & uname (C/C++ Game Engine check)
// ============================================================================
static int (*orig_sysctlbyname)(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen);
static int hook_sysctlbyname(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    int ret = orig_sysctlbyname(name, oldp, oldlenp, newp, newlen);
    if (ret == 0 && name && gIsActiveForCurrentApp) {
        NSString *replacement = nil;
        if (strcmp(name, "kern.osversion") == 0) {
            replacement = gSpoofBuild;
        } else if (strcmp(name, "kern.osrelease") == 0) {
            replacement = gSpoofDarwinRelease;
        }

        if (replacement) {
            const char *cStr = [replacement UTF8String];
            size_t needed = strlen(cStr) + 1;
            if (oldp == NULL) {
                if (oldlenp) *oldlenp = needed;
            } else if (oldlenp && *oldlenp >= needed) {
                memcpy(oldp, cStr, needed);
                *oldlenp = needed;
                SOSWriteLog(@"5. sysctlbyname", [NSString stringWithFormat:@"%s -> Gia: %@", name, replacement]);
            }
        }
    }
    return ret;
}

static int (*orig_uname)(struct utsname *buf);
static int hook_uname(struct utsname *buf) {
    int ret = orig_uname(buf);
    if (ret == 0 && buf && gIsActiveForCurrentApp) {
        strlcpy(buf->release, [gSpoofDarwinRelease UTF8String], sizeof(buf->release));
        SOSWriteLog(@"5b. uname", [NSString stringWithFormat:@"release -> Gia: %@", gSpoofDarwinRelease]);
    }
    return ret;
}

// ============================================================================
// CỬA PHỤ AN TOÀN: SystemVersion.plist trong RAM (chỉ lọc 1 file duy nhất)
// ============================================================================
%hook NSDictionary
+ (id)dictionaryWithContentsOfFile:(NSString *)path {
    id res = %orig;
    if (gIsActiveForCurrentApp && [path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"] && [res isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *mut = [(NSDictionary *)res mutableCopy];
        mut[@"ProductVersion"] = gSpoofVersion;
        mut[@"ProductBuildVersion"] = gSpoofBuild;
        SOSWriteLog(@"6. SystemVersion.plist (RAM)", [NSString stringWithFormat:@"Gia: %@ (%@)", gSpoofVersion, gSpoofBuild]);
        return [mut copy];
    }
    return res;
}

- (id)initWithContentsOfFile:(NSString *)path {
    id res = %orig;
    if (gIsActiveForCurrentApp && [path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"] && [res isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *mut = [(NSDictionary *)res mutableCopy];
        mut[@"ProductVersion"] = gSpoofVersion;
        mut[@"ProductBuildVersion"] = gSpoofBuild;
        SOSWriteLog(@"6b. SystemVersion.plist init (RAM)", [NSString stringWithFormat:@"Gia: %@ (%@)", gSpoofVersion, gSpoofBuild]);
        return [mut copy];
    }
    return res;
}
%end

%end // end group SpoofHooks

// ============================================================================
// KHỞI TẠO TĨNH TẠI %ctor (ĐỌC 1 LẦN VÀO RAM)
// ============================================================================
%ctor {
    @autoreleasepool {
        gBundleID = [[NSBundle mainBundle] bundleIdentifier];
        if (!gBundleID) return;

        // Bỏ qua các tiến trình hệ thống cốt lõi để đảm bảo an toàn tuyệt đối
        if ([gBundleID isEqualToString:@"com.apple.springboard"] ||
            [gBundleID isEqualToString:@"com.apple.Preferences"] ||
            [gBundleID isEqualToString:@"com.apple.backboardd"]) {
            return;
        }

        NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:ROOTLESS_PREFS_PATH];
        if (!prefs) {
            prefs = [NSDictionary dictionaryWithContentsOfFile:ROOTFUL_PREFS_PATH];
        }
        if (!prefs) return;

        BOOL globalEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : NO;
        if (!globalEnabled) return;

        NSDictionary *enabledApps = prefs[@"enabledApps"];
        if (![enabledApps isKindOfClass:[NSDictionary class]]) return;

        BOOL appSelected = [enabledApps[gBundleID] boolValue];
        if (!appSelected) return;

        // Đọc version đã chọn (mặc định 18.0)
        NSString *selectedVer = prefs[@"spoofVersion"];
        if ([selectedVer isKindOfClass:[NSString class]] && selectedVer.length > 0) {
            gSpoofVersion = [selectedVer copy];
        } else {
            gSpoofVersion = @"18.0";
        }

        NSDictionary *map = SOSVersionBuildMap();
        NSDictionary *entry = map[gSpoofVersion];
        if (entry) {
            gSpoofBuild = [entry[@"build"] copy];
            gSpoofDarwinRelease = [entry[@"darwin"] copy];
        } else {
            gSpoofBuild = @"22A3354";
            gSpoofDarwinRelease = @"24.0.0";
        }

        // Tách major.minor.patch
        NSArray<NSString *> *parts = [gSpoofVersion componentsSeparatedByString:@"."];
        gMajorVersion = parts.count > 0 ? [parts[0] integerValue] : 18;
        gMinorVersion = parts.count > 1 ? [parts[1] integerValue] : 0;
        gPatchVersion = parts.count > 2 ? [parts[2] integerValue] : 0;

        gIsActiveForCurrentApp = YES;
        gLogQueue = dispatch_queue_create("com.vn.spoofos18.logqueue", DISPATCH_QUEUE_SERIAL);
        gAppLocalLogPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"spoofos18_diag.log"];

        // Xóa log phiên cũ của app này để log mới luôn sạch
        [[NSFileManager defaultManager] removeItemAtPath:gAppLocalLogPath error:nil];

        // Kích hoạt Objective-C hooks
        %init(SpoofHooks);

        // Kích hoạt C function hooks
        void *mgHandle = dlopen("/usr/lib/libMobileGestalt.dylib", RTLD_LAZY);
        if (mgHandle) {
            void *symCopy = dlsym(mgHandle, "MGCopyAnswer");
            if (symCopy) MSHookFunction(symCopy, (void *)hook_MGCopyAnswer, (void **)&orig_MGCopyAnswer);

            void *symGetStr = dlsym(mgHandle, "MGGetStringAnswer");
            if (symGetStr) MSHookFunction(symGetStr, (void *)hook_MGGetStringAnswer, (void **)&orig_MGGetStringAnswer);
        }

        MSHookFunction((void *)sysctlbyname, (void *)hook_sysctlbyname, (void **)&orig_sysctlbyname);
        MSHookFunction((void *)uname, (void *)hook_uname, (void **)&orig_uname);

        SOSWriteLog(@"0. KHOI TAO TWEAK", [NSString stringWithFormat:@"Da nap vao %@ | Gia lap iOS %@ (Build %@)", gBundleID, gSpoofVersion, gSpoofBuild]);
    }
}
