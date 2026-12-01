#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <sys/sysctl.h>
#import <sys/utsname.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>
#import <stdarg.h>
#import <stdio.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <substrate.h>

#define TWEAK_VERSION_TAG @"1.0.7 (v13)"
#define PREFS_DOMAIN @"com.vn.spoofos18"
#define ROOTLESS_PREFS_PATH @"/var/jb/var/mobile/Library/Preferences/com.vn.spoofos18.plist"
#define ROOTFUL_PREFS_PATH @"/var/mobile/Library/Preferences/com.vn.spoofos18.plist"
#define SHARED_LOG_PATH @"/var/jb/var/mobile/Library/Preferences/com.vn.spoofos18.log"

#define NOTIFY_SYNC_LOGS CFSTR("com.vn.spoofos18.syncnow")
#define NOTIFY_CLEAR_LOGS CFSTR("com.vn.spoofos18.clearlog")

// Trạng thái tĩnh lưu trong RAM để giữ nguyên tác dụng kể cả khi bật vnodebypass sau lúc mở app
static BOOL gIsActiveForCurrentApp = NO;
static NSString *gBundleID = nil;
static NSString *gRealOSVersion = nil;
static NSString *gRealOSVersionUnderscore = nil;
static NSString *gRealBuildVersion = nil;
static NSString *gSpoofVersion = @"18.0";
static NSString *gSpoofVersionUnderscore = @"18_0";
static NSString *gSpoofBuild = @"22A3354";
static NSString *gSpoofDarwinRelease = @"24.0.0";
static NSString *gSpoofKernelVersion = @"Darwin Kernel Version 24.0.0: Mon Aug 12 20:51:54 PDT 2024; root:xnu-11215.1.10~2/RELEASE_ARM64_T8101";
static NSString *gSpoofCFNetworkVer = @"1568.100.1";
static NSInteger gMajorVersion = 18;
static NSInteger gMinorVersion = 0;
static NSInteger gPatchVersion = 0;

static NSData *gSpoofSystemVersionPlistData = nil;
static NSString *gAppLocalLogPath = nil;
static NSString *gFakeSystemVersionPlistPath = nil;
static char gFakeSystemVersionPlistCStr[PATH_MAX] = {0};
static BOOL gFakeSystemVersionPlistReady = NO;

static dispatch_queue_t gLogQueue = nil;
static CFAbsoluteTime gLastNotifyTime = 0;
static NSMutableSet<NSString *> *gLoggedKeys = nil;

// Chống đệ quy khi hook các hàm C cấp thấp (fopen/open/stat/sysctl)
static __thread BOOL tInHookGuard = NO;

@interface LSApplicationProxy : NSObject
+ (instancetype)applicationProxyForIdentifier:(NSString *)identifier;
@property (nonatomic, readonly) NSURL *dataContainerURL;
@end

// Bảng ánh xạ chuẩn 1-1: Version -> Build, Darwin Release, Kernel Version & CFNetwork Version
static NSDictionary *SOSVersionBuildMap(void) {
    return @{
        @"17.0":   @{
            @"build": @"21A329",
            @"darwin": @"23.0.0",
            @"kver": @"Darwin Kernel Version 23.0.0: Fri Sep 15 14:41:43 PDT 2023; root:xnu-10002.1.13~1/RELEASE_ARM64_T8101",
            @"cfnet": @"1474"
        },
        @"17.1":   @{
            @"build": @"21B74",
            @"darwin": @"23.1.0",
            @"kver": @"Darwin Kernel Version 23.1.0: Mon Oct  9 21:27:24 PDT 2023; root:xnu-10002.41.9~6/RELEASE_ARM64_T8101",
            @"cfnet": @"1485"
        },
        @"17.2":   @{
            @"build": @"21C62",
            @"darwin": @"23.2.0",
            @"kver": @"Darwin Kernel Version 23.2.0: Wed Nov 15 21:53:18 PST 2023; root:xnu-10002.61.3~2/RELEASE_ARM64_T8101",
            @"cfnet": @"1490.0.4"
        },
        @"17.3":   @{
            @"build": @"21D50",
            @"darwin": @"23.3.0",
            @"kver": @"Darwin Kernel Version 23.3.0: Wed Dec 20 21:30:27 PST 2023; root:xnu-10002.81.5~7/RELEASE_ARM64_T8101",
            @"cfnet": @"1492.0.1"
        },
        @"17.4":   @{
            @"build": @"21E219",
            @"darwin": @"23.4.0",
            @"kver": @"Darwin Kernel Version 23.4.0: Wed Feb 21 21:44:43 PST 2024; root:xnu-10063.101.15~2/RELEASE_ARM64_T8101",
            @"cfnet": @"1494.0.7"
        },
        @"17.5":   @{
            @"build": @"21F79",
            @"darwin": @"23.5.0",
            @"kver": @"Darwin Kernel Version 23.5.0: Wed May  1 20:16:51 PDT 2024; root:xnu-10063.121.3~5/RELEASE_ARM64_T8101",
            @"cfnet": @"1496.0.7"
        },
        @"17.6":   @{
            @"build": @"21G80",
            @"darwin": @"23.6.0",
            @"kver": @"Darwin Kernel Version 23.6.0: Mon Jul 29 21:14:30 PDT 2024; root:xnu-10063.141.1~2/RELEASE_ARM64_T8101",
            @"cfnet": @"1498.700.2"
        },
        @"17.7":   @{
            @"build": @"21H16",
            @"darwin": @"23.6.0",
            @"kver": @"Darwin Kernel Version 23.6.0: Wed Jul 31 20:48:52 PDT 2024; root:xnu-10063.141.1.700.5~1/RELEASE_ARM64_T8101",
            @"cfnet": @"1498.700.2"
        },
        @"18.0":   @{
            @"build": @"22A3354",
            @"darwin": @"24.0.0",
            @"kver": @"Darwin Kernel Version 24.0.0: Mon Aug 12 20:51:54 PDT 2024; root:xnu-11215.1.10~2/RELEASE_ARM64_T8101",
            @"cfnet": @"1568.100.1"
        },
        @"18.0.1": @{
            @"build": @"22A3370",
            @"darwin": @"24.0.0",
            @"kver": @"Darwin Kernel Version 24.0.0: Tue Sep 24 23:39:07 PDT 2024; root:xnu-11215.1.12~1/RELEASE_ARM64_T8101",
            @"cfnet": @"1568.100.1"
        },
        @"18.1":   @{
            @"build": @"22B83",
            @"darwin": @"24.1.0",
            @"kver": @"Darwin Kernel Version 24.1.0: Thu Oct 10 21:05:14 PDT 2024; root:xnu-11215.41.3~2/RELEASE_ARM64_T8101",
            @"cfnet": @"1568.200.51"
        },
        @"18.1.1": @{
            @"build": @"22B91",
            @"darwin": @"24.1.0",
            @"kver": @"Darwin Kernel Version 24.1.0: Thu Nov 14 18:15:21 PST 2024; root:xnu-11215.41.3~13/RELEASE_ARM64_T8101",
            @"cfnet": @"1568.200.51"
        },
        @"18.2":   @{
            @"build": @"22C152",
            @"darwin": @"24.2.0",
            @"kver": @"Darwin Kernel Version 24.2.0: Fri Dec  6 19:02:41 PST 2024; root:xnu-11215.61.5~2/RELEASE_ARM64_T8101",
            @"cfnet": @"1568.300.101"
        },
        @"18.2.1": @{
            @"build": @"22C161",
            @"darwin": @"24.2.0",
            @"kver": @"Darwin Kernel Version 24.2.0: Thu Dec 19 20:28:11 PST 2024; root:xnu-11215.61.5~6/RELEASE_ARM64_T8101",
            @"cfnet": @"1568.300.101"
        },
        @"18.3":   @{
            @"build": @"22D63",
            @"darwin": @"24.3.0",
            @"kver": @"Darwin Kernel Version 24.3.0: Thu Jan  2 20:24:16 PST 2025; root:xnu-11215.81.4~3/RELEASE_ARM64_T8101",
            @"cfnet": @"3826.400.120"
        }
    };
}

static NSDictionary *SOSLoadPrefs(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:ROOTLESS_PREFS_PATH];
    if (!prefs) {
        prefs = [NSDictionary dictionaryWithContentsOfFile:ROOTFUL_PREFS_PATH];
    }
    return prefs;
}

static void SOSAppendDataToFile(NSData *data, NSString *filePath) {
    if (!data || !filePath) return;
    tInHookGuard = YES;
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
    tInHookGuard = NO;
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

        SOSAppendDataToFile(data, gAppLocalLogPath);

        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (now - gLastNotifyTime >= 0.5) {
            gLastNotifyTime = now;
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), NOTIFY_SYNC_LOGS, NULL, NULL, YES);
        }
    });
}

static BOOL SOSShouldLogOnceForKey(NSString *uniqueKey) {
    if (!gLoggedKeys || !uniqueKey) return YES;
    @synchronized (gLoggedKeys) {
        if ([gLoggedKeys containsObject:uniqueKey]) return NO;
        [gLoggedKeys addObject:uniqueKey];
        return YES;
    }
}

static inline BOOL SOSIsSystemVersionPath(const char *path) {
    if (!path) return NO;
    return (strcmp(path, "/System/Library/CoreServices/SystemVersion.plist") == 0 ||
            strcmp(path, "/System/Library/CoreServices/SystemVersion-embedded.plist") == 0);
}

static NSString *SOSSanitizeStringValue(NSString *input) {
    if (![input isKindOfClass:[NSString class]] || input.length == 0) return input;
    NSString *out = input;

    if (gRealOSVersion.length > 0 && [out containsString:gRealOSVersion]) {
        out = [out stringByReplacingOccurrencesOfString:gRealOSVersion withString:gSpoofVersion];
    }
    if (gRealOSVersionUnderscore.length > 0 && [out containsString:gRealOSVersionUnderscore]) {
        out = [out stringByReplacingOccurrencesOfString:gRealOSVersionUnderscore withString:gSpoofVersionUnderscore];
    }
    if (gRealBuildVersion.length > 0 && [out containsString:gRealBuildVersion]) {
        out = [out stringByReplacingOccurrencesOfString:gRealBuildVersion withString:gSpoofBuild];
    }

    if ([out rangeOfString:@"Darwin/"].location != NSNotFound) {
        NSRegularExpression *rxDarwin = [NSRegularExpression regularExpressionWithPattern:@"Darwin/2[0-3]\\.[0-9]+(\\.[0-9]+)?" options:0 error:nil];
        if (rxDarwin) {
            out = [rxDarwin stringByReplacingMatchesInString:out options:0 range:NSMakeRange(0, out.length) withTemplate:[NSString stringWithFormat:@"Darwin/%@", gSpoofDarwinRelease]];
        }
    }

    if ([out containsString:@"CFNetwork/"]) {
        NSRegularExpression *rxCFNet = [NSRegularExpression regularExpressionWithPattern:@"CFNetwork/1[2-4][0-9]{2}(\\.[0-9]+)*" options:0 error:nil];
        if (rxCFNet) {
            out = [rxCFNet stringByReplacingMatchesInString:out options:0 range:NSMakeRange(0, out.length) withTemplate:[NSString stringWithFormat:@"CFNetwork/%@", gSpoofCFNetworkVer]];
        }
    }
    return out;
}

// ============================================================================
// CẦU NỐI THU THẬP LOG CHẠY TRONG SPRINGBOARD (ĐỌC ĐƯỢC SANDBOX MỌI APP)
// ============================================================================
static dispatch_queue_t gSBCollectorQueue = nil;

static void SOSSpringBoardCollectLogs(void) {
    if (!gSBCollectorQueue) return;
    dispatch_async(gSBCollectorQueue, ^{
        @autoreleasepool {
            NSDictionary *prefs = SOSLoadPrefs();
            NSDictionary *enabledApps = prefs[@"enabledApps"];
            Class proxyClass = objc_getClass("LSApplicationProxy");

            NSMutableString *collected = [NSMutableString string];
            if ([enabledApps isKindOfClass:[NSDictionary class]] && proxyClass) {
                for (NSString *bid in enabledApps.allKeys) {
                    if (![enabledApps[bid] boolValue]) continue;
                    id proxy = [proxyClass applicationProxyForIdentifier:bid];
                    NSURL *containerURL = [proxy dataContainerURL];
                    if (containerURL.path.length > 0) {
                        NSString *appLogPath = [[containerURL.path stringByAppendingPathComponent:@"tmp"] stringByAppendingPathComponent:@"spoofos18_diag.log"];
                        NSString *appLog = [NSString stringWithContentsOfFile:appLogPath encoding:NSUTF8StringEncoding error:nil];
                        if (appLog.length > 0) {
                            [collected appendFormat:@"=== APP: %@ ===\n%@\n", bid, appLog];
                        }
                    }
                }
            }

            if (collected.length > 0) {
                [collected writeToFile:SHARED_LOG_PATH atomically:YES encoding:NSUTF8StringEncoding error:nil];
                chmod([SHARED_LOG_PATH UTF8String], 0666);
            }
        }
    });
}

static void SOSSpringBoardClearLogs(void) {
    if (!gSBCollectorQueue) return;
    dispatch_async(gSBCollectorQueue, ^{
        @autoreleasepool {
            NSFileManager *fm = [NSFileManager defaultManager];
            [fm removeItemAtPath:SHARED_LOG_PATH error:nil];

            NSDictionary *prefs = SOSLoadPrefs();
            NSDictionary *enabledApps = prefs[@"enabledApps"];
            Class proxyClass = objc_getClass("LSApplicationProxy");
            if ([enabledApps isKindOfClass:[NSDictionary class]] && proxyClass) {
                for (NSString *bid in enabledApps.allKeys) {
                    id proxy = [proxyClass applicationProxyForIdentifier:bid];
                    NSURL *containerURL = [proxy dataContainerURL];
                    if (containerURL.path.length > 0) {
                        NSString *appLogPath = [[containerURL.path stringByAppendingPathComponent:@"tmp"] stringByAppendingPathComponent:@"spoofos18_diag.log"];
                        [fm removeItemAtPath:appLogPath error:nil];
                    }
                }
            }
        }
    });
}

static void SOSDarwinCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    if (!name) return;
    if (CFStringCompare(name, NOTIFY_SYNC_LOGS, 0) == kCFCompareEqualTo) {
        SOSSpringBoardCollectLogs();
    } else if (CFStringCompare(name, NOTIFY_CLEAR_LOGS, 0) == kCFCompareEqualTo) {
        SOSSpringBoardClearLogs();
    }
}

// ============================================================================
// CỬA 1: UIDevice
// ============================================================================
%group SpoofHooks

%hook UIDevice
- (NSString *)systemVersion {
    NSString *orig = %orig;
    if (SOSShouldLogOnceForKey(@"UIDevice.systemVersion")) {
        SOSWriteLog(@"1. UIDevice.systemVersion", [NSString stringWithFormat:@"Goc: %@ | Gia: %@", orig, gSpoofVersion]);
    }
    return gSpoofVersion;
}
%end

// ============================================================================
// CỬA 2: NSProcessInfo
// ============================================================================
%hook NSProcessInfo
- (NSOperatingSystemVersion)operatingSystemVersion {
    NSOperatingSystemVersion origVer = %orig;
    NSOperatingSystemVersion ver;
    ver.majorVersion = gMajorVersion;
    ver.minorVersion = gMinorVersion;
    ver.patchVersion = gPatchVersion;
    if (SOSShouldLogOnceForKey(@"NSProcessInfo.operatingSystemVersion")) {
        SOSWriteLog(@"2. NSProcessInfo.operatingSystemVersion",
                    [NSString stringWithFormat:@"Goc: %ld.%ld.%ld | Gia: %ld.%ld.%ld",
                     (long)origVer.majorVersion, (long)origVer.minorVersion, (long)origVer.patchVersion,
                     (long)gMajorVersion, (long)gMinorVersion, (long)gPatchVersion]);
    }
    return ver;
}

- (NSString *)operatingSystemVersionString {
    NSString *orig = %orig;
    NSString *fakeStr = [NSString stringWithFormat:@"Version %@ (Build %@)", gSpoofVersion, gSpoofBuild];
    if (SOSShouldLogOnceForKey(@"NSProcessInfo.operatingSystemVersionString")) {
        SOSWriteLog(@"2b. NSProcessInfo.operatingSystemVersionString", [NSString stringWithFormat:@"Goc: %@ | Gia: %@", orig, fakeStr]);
    }
    return fakeStr;
}

- (BOOL)isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion)version {
    BOOL origResult = %orig;
    BOOL result = NO;
    if (gMajorVersion > version.majorVersion) result = YES;
    else if (gMajorVersion == version.majorVersion) {
        if (gMinorVersion > version.minorVersion) result = YES;
        else if (gMinorVersion == version.minorVersion) {
            result = (gPatchVersion >= version.patchVersion);
        }
    }
    NSString *k = [NSString stringWithFormat:@"isOSAtLeast_%ld.%ld.%ld", (long)version.majorVersion, (long)version.minorVersion, (long)version.patchVersion];
    if (SOSShouldLogOnceForKey(k)) {
        SOSWriteLog(@"2c. NSProcessInfo.isOperatingSystemAtLeastVersion",
                    [NSString stringWithFormat:@"Hoi: %ld.%ld.%ld | Goc: %@ -> Gia: %@",
                     (long)version.majorVersion, (long)version.minorVersion, (long)version.patchVersion,
                     origResult ? @"YES" : @"NO", result ? @"YES" : @"NO"]);
    }
    return result;
}
%end

// ============================================================================
// CỬA 3 & 4: MobileGestalt
// ============================================================================
static BOOL SOSIsOSVersionKey(NSString *key) {
    return ([key isEqualToString:@"ProductVersion"] ||
            [key isEqualToString:@"OSVersion"] ||
            [key isEqualToString:@"FirmwareVersion"]);
}

static BOOL SOSIsBuildVersionKey(NSString *key) {
    return ([key isEqualToString:@"BuildVersion"] ||
            [key isEqualToString:@"SupplementalBuildVersion"] ||
            [key isEqualToString:@"SupplementalOSBuildVersion"]);
}

static CFTypeRef (*orig_MGCopyAnswer)(CFStringRef property, CFDictionaryRef options);
static CFTypeRef hook_MGCopyAnswer(CFStringRef property, CFDictionaryRef options) {
    if (property && gIsActiveForCurrentApp) {
        NSString *key = (__bridge NSString *)property;
        if (SOSIsOSVersionKey(key)) {
            if (SOSShouldLogOnceForKey([@"MGCopy_OS_" stringByAppendingString:key])) {
                SOSWriteLog(@"3. MobileGestalt.OSVersion (MGCopyAnswer)", [NSString stringWithFormat:@"Key: %@ -> Gia: %@", key, gSpoofVersion]);
            }
            return CFBridgingRetain([gSpoofVersion copy]);
        }
        if (SOSIsBuildVersionKey(key)) {
            if (SOSShouldLogOnceForKey([@"MGCopy_Build_" stringByAppendingString:key])) {
                SOSWriteLog(@"4. MobileGestalt.BuildVersion (MGCopyAnswer)", [NSString stringWithFormat:@"Key: %@ -> Gia: %@", key, gSpoofBuild]);
            }
            return CFBridgingRetain([gSpoofBuild copy]);
        }
        if ([key rangeOfString:@"Version" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [key rangeOfString:@"Build" options:NSCaseInsensitiveSearch].location != NSNotFound) {
            CFTypeRef raw = orig_MGCopyAnswer ? orig_MGCopyAnswer(property, options) : NULL;
            if (SOSShouldLogOnceForKey([@"MGCopyOther_" stringByAppendingString:key])) {
                SOSWriteLog(@"3x. MobileGestalt (Key khac)", [NSString stringWithFormat:@"Key: %@ -> Goc: %@", key, raw]);
            }
            return raw;
        }
    }
    return orig_MGCopyAnswer ? orig_MGCopyAnswer(property, options) : NULL;
}

static CFStringRef (*orig_MGGetStringAnswer)(CFStringRef property);
static CFStringRef hook_MGGetStringAnswer(CFStringRef property) {
    if (property && gIsActiveForCurrentApp) {
        NSString *key = (__bridge NSString *)property;
        if (SOSIsOSVersionKey(key)) {
            if (SOSShouldLogOnceForKey([@"MGStr_OS_" stringByAppendingString:key])) {
                SOSWriteLog(@"3b. MobileGestalt.OSVersion (MGGetStringAnswer)", [NSString stringWithFormat:@"Key: %@ -> Gia: %@", key, gSpoofVersion]);
            }
            return (CFStringRef)CFBridgingRetain([gSpoofVersion copy]);
        }
        if (SOSIsBuildVersionKey(key)) {
            if (SOSShouldLogOnceForKey([@"MGStr_Build_" stringByAppendingString:key])) {
                SOSWriteLog(@"4b. MobileGestalt.BuildVersion (MGGetStringAnswer)", [NSString stringWithFormat:@"Key: %@ -> Gia: %@", key, gSpoofBuild]);
            }
            return (CFStringRef)CFBridgingRetain([gSpoofBuild copy]);
        }
    }
    return orig_MGGetStringAnswer ? orig_MGGetStringAnswer(property) : NULL;
}

// ============================================================================
// CỬA 5: sysctlbyname, sysctl (MIB) & uname (release + version + osproductversion + kern.version)
// ============================================================================
static NSString *SOSReplacementForSysctlName(const char *name) {
    if (!name) return nil;
    if (strcmp(name, "kern.osversion") == 0) return gSpoofBuild;
    if (strcmp(name, "kern.osrelease") == 0) return gSpoofDarwinRelease;
    if (strcmp(name, "kern.version") == 0) return gSpoofKernelVersion;
    if (strcmp(name, "kern.osproductversion") == 0) return gSpoofVersion;
    return nil;
}

static int (*orig_sysctlbyname)(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen);
static int hook_sysctlbyname(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    if (tInHookGuard || !gIsActiveForCurrentApp || !name) {
        return orig_sysctlbyname(name, oldp, oldlenp, newp, newlen);
    }

    NSString *replacement = SOSReplacementForSysctlName(name);
    if (replacement) {
        const char *cStr = [replacement UTF8String];
        size_t needed = strlen(cStr) + 1;
        if (oldp == NULL) {
            if (oldlenp) *oldlenp = needed;
            return 0;
        }
        if (oldlenp) {
            if (*oldlenp < needed) {
                *oldlenp = needed;
                errno = ENOMEM;
                return -1;
            }
            memcpy(oldp, cStr, needed);
            *oldlenp = needed;
            if (SOSShouldLogOnceForKey([NSString stringWithFormat:@"sysctlbyname_%s", name])) {
                SOSWriteLog(@"5. sysctlbyname", [NSString stringWithFormat:@"%s -> Gia: %@", name, replacement]);
            }
            return 0;
        }
    }

    // Ghi log các khóa sysctl liên quan đến OS/kern chưa nằm trong danh sách thay thế
    if (strncmp(name, "kern.", 5) == 0 &&
        (strstr(name, "os") != NULL || strstr(name, "ver") != NULL || strstr(name, "build") != NULL)) {
        if (SOSShouldLogOnceForKey([NSString stringWithFormat:@"sysctlbyname_other_%s", name])) {
            SOSWriteLog(@"5x. sysctlbyname (Chua hook)", [NSString stringWithFormat:@"App hoi: %s", name]);
        }
    }

    return orig_sysctlbyname(name, oldp, oldlenp, newp, newlen);
}

static int (*orig_sysctl)(int *name, u_int namelen, void *oldp, size_t *oldlenp, void *newp, size_t newlen);
static int hook_sysctl(int *name, u_int namelen, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    if (tInHookGuard || !gIsActiveForCurrentApp || !name || namelen < 2 || name[0] != CTL_KERN) {
        return orig_sysctl(name, namelen, oldp, oldlenp, newp, newlen);
    }

    NSString *replacement = nil;
    NSString *label = nil;
    if (name[1] == KERN_OSVERSION) {
        replacement = gSpoofBuild;
        label = @"CTL_KERN.KERN_OSVERSION (kern.osversion)";
    } else if (name[1] == KERN_OSRELEASE) {
        replacement = gSpoofDarwinRelease;
        label = @"CTL_KERN.KERN_OSRELEASE (kern.osrelease)";
    } else if (name[1] == KERN_VERSION) {
        replacement = gSpoofKernelVersion;
        label = @"CTL_KERN.KERN_VERSION (kern.version)";
    }

    if (replacement) {
        const char *cStr = [replacement UTF8String];
        size_t needed = strlen(cStr) + 1;
        if (oldp == NULL) {
            if (oldlenp) *oldlenp = needed;
            return 0;
        }
        if (oldlenp) {
            if (*oldlenp < needed) {
                *oldlenp = needed;
                errno = ENOMEM;
                return -1;
            }
            memcpy(oldp, cStr, needed);
            *oldlenp = needed;
            if (SOSShouldLogOnceForKey(label)) {
                SOSWriteLog(@"5a. sysctl (MIB)", [NSString stringWithFormat:@"%@ -> Gia: %@", label, replacement]);
            }
            return 0;
        }
    }

    return orig_sysctl(name, namelen, oldp, oldlenp, newp, newlen);
}

static int (*orig_uname)(struct utsname *buf);
static int hook_uname(struct utsname *buf) {
    int ret = orig_uname(buf);
    if (ret == 0 && buf && gIsActiveForCurrentApp && !tInHookGuard) {
        char origRel[sizeof(buf->release)];
        char origVer[sizeof(buf->version)];
        strlcpy(origRel, buf->release, sizeof(origRel));
        strlcpy(origVer, buf->version, sizeof(origVer));

        strlcpy(buf->release, [gSpoofDarwinRelease UTF8String], sizeof(buf->release));
        strlcpy(buf->version, [gSpoofKernelVersion UTF8String], sizeof(buf->version));

        if (SOSShouldLogOnceForKey(@"uname_full")) {
            SOSWriteLog(@"5b. uname (release + version)",
                        [NSString stringWithFormat:@"release: %s -> %@ | version: %s -> %@",
                         origRel, gSpoofDarwinRelease, origVer, gSpoofKernelVersion]);
        }
    }
    return ret;
}

// ============================================================================
// CỬA 6: Redirect an toàn SystemVersion.plist ở tầng C (fopen / open / openat / stat / access)
// ============================================================================
static FILE *(*orig_fopen)(const char *filename, const char *mode);
static FILE *hook_fopen(const char *filename, const char *mode) {
    if (!tInHookGuard && gIsActiveForCurrentApp && gFakeSystemVersionPlistReady && SOSIsSystemVersionPath(filename)) {
        if (SOSShouldLogOnceForKey([NSString stringWithFormat:@"fopen_%s", filename])) {
            SOSWriteLog(@"6a. C-Layer fopen(SystemVersion.plist)",
                        [NSString stringWithFormat:@"Redirect %s -> %s", filename, gFakeSystemVersionPlistCStr]);
        }
        return orig_fopen(gFakeSystemVersionPlistCStr, mode);
    }
    return orig_fopen(filename, mode);
}

static int (*orig_open)(const char *path, int oflag, ...);
static int hook_open(const char *path, int oflag, ...) {
    mode_t mode = 0;
    if (oflag & O_CREAT) {
        va_list args;
        va_start(args, oflag);
        mode = (mode_t)va_arg(args, int);
        va_end(args);
    }

    const char *targetPath = path;
    if (!tInHookGuard && gIsActiveForCurrentApp && gFakeSystemVersionPlistReady && SOSIsSystemVersionPath(path)) {
        targetPath = gFakeSystemVersionPlistCStr;
        if (SOSShouldLogOnceForKey([NSString stringWithFormat:@"open_%s", path])) {
            SOSWriteLog(@"6a2. C-Layer open(SystemVersion.plist)",
                        [NSString stringWithFormat:@"Redirect %s -> %s", path, gFakeSystemVersionPlistCStr]);
        }
    }

    if (oflag & O_CREAT) {
        return orig_open(targetPath, oflag, mode);
    }
    return orig_open(targetPath, oflag);
}

static int (*orig_openat)(int fd, const char *path, int oflag, ...);
static int hook_openat(int fd, const char *path, int oflag, ...) {
    mode_t mode = 0;
    if (oflag & O_CREAT) {
        va_list args;
        va_start(args, oflag);
        mode = (mode_t)va_arg(args, int);
        va_end(args);
    }

    const char *targetPath = path;
    if (!tInHookGuard && gIsActiveForCurrentApp && gFakeSystemVersionPlistReady && SOSIsSystemVersionPath(path)) {
        targetPath = gFakeSystemVersionPlistCStr;
        if (SOSShouldLogOnceForKey([NSString stringWithFormat:@"openat_%s", path])) {
            SOSWriteLog(@"6a3. C-Layer openat(SystemVersion.plist)",
                        [NSString stringWithFormat:@"Redirect %s -> %s", path, gFakeSystemVersionPlistCStr]);
        }
    }

    if (oflag & O_CREAT) {
        return orig_openat(fd, targetPath, oflag, mode);
    }
    return orig_openat(fd, targetPath, oflag);
}

static int (*orig_stat)(const char *path, struct stat *buf);
static int hook_stat(const char *path, struct stat *buf) {
    if (!tInHookGuard && gIsActiveForCurrentApp && gFakeSystemVersionPlistReady && SOSIsSystemVersionPath(path)) {
        if (SOSShouldLogOnceForKey([NSString stringWithFormat:@"stat_%s", path])) {
            SOSWriteLog(@"6a4. C-Layer stat(SystemVersion.plist)",
                        [NSString stringWithFormat:@"Redirect %s -> %s", path, gFakeSystemVersionPlistCStr]);
        }
        return orig_stat(gFakeSystemVersionPlistCStr, buf);
    }
    return orig_stat(path, buf);
}

static int (*orig_access)(const char *path, int mode);
static int hook_access(const char *path, int mode) {
    if (!tInHookGuard && gIsActiveForCurrentApp && gFakeSystemVersionPlistReady && SOSIsSystemVersionPath(path)) {
        if (SOSShouldLogOnceForKey([NSString stringWithFormat:@"access_%s", path])) {
            SOSWriteLog(@"6a5. C-Layer access(SystemVersion.plist)",
                        [NSString stringWithFormat:@"Redirect %s -> %s", path, gFakeSystemVersionPlistCStr]);
        }
        return orig_access(gFakeSystemVersionPlistCStr, mode);
    }
    return orig_access(path, mode);
}

// ============================================================================
// CỬA 6B: SystemVersion.plist ở tầng Objective-C (NSDictionary & NSData)
// ============================================================================
%hook NSDictionary
+ (id)dictionaryWithContentsOfFile:(NSString *)path {
    id res = %orig;
    if (gIsActiveForCurrentApp && [path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"] && [res isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *mut = [(NSDictionary *)res mutableCopy];
        mut[@"ProductVersion"] = gSpoofVersion;
        mut[@"ProductBuildVersion"] = gSpoofBuild;
        if (SOSShouldLogOnceForKey(@"NSDict_file")) {
            SOSWriteLog(@"6b. NSDictionary(SystemVersion.plist)", [NSString stringWithFormat:@"Gia: %@ (%@)", gSpoofVersion, gSpoofBuild]);
        }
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
        if (SOSShouldLogOnceForKey(@"NSDict_initFile")) {
            SOSWriteLog(@"6c. NSDictionary init(SystemVersion.plist)", [NSString stringWithFormat:@"Gia: %@ (%@)", gSpoofVersion, gSpoofBuild]);
        }
        return [mut copy];
    }
    return res;
}

+ (id)dictionaryWithContentsOfURL:(NSURL *)url error:(NSError **)error {
    id res = %orig;
    if (gIsActiveForCurrentApp && [url.path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"] && [res isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *mut = [(NSDictionary *)res mutableCopy];
        mut[@"ProductVersion"] = gSpoofVersion;
        mut[@"ProductBuildVersion"] = gSpoofBuild;
        if (SOSShouldLogOnceForKey(@"NSDict_url")) {
            SOSWriteLog(@"6d. NSDictionary URL(SystemVersion.plist)", [NSString stringWithFormat:@"Gia: %@ (%@)", gSpoofVersion, gSpoofBuild]);
        }
        return [mut copy];
    }
    return res;
}
%end

%hook NSData
+ (id)dataWithContentsOfFile:(NSString *)path {
    if (gIsActiveForCurrentApp && gSpoofSystemVersionPlistData && [path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"]) {
        if (SOSShouldLogOnceForKey(@"NSData_file")) {
            SOSWriteLog(@"6e. NSData(SystemVersion.plist)", [NSString stringWithFormat:@"Gia: %@ (%@)", gSpoofVersion, gSpoofBuild]);
        }
        return gSpoofSystemVersionPlistData;
    }
    return %orig;
}

+ (id)dataWithContentsOfFile:(NSString *)path options:(NSDataReadingOptions)readOptionsMask error:(NSError **)errorPtr {
    if (gIsActiveForCurrentApp && gSpoofSystemVersionPlistData && [path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"]) {
        if (SOSShouldLogOnceForKey(@"NSData_fileOpts")) {
            SOSWriteLog(@"6f. NSData opts(SystemVersion.plist)", [NSString stringWithFormat:@"Gia: %@ (%@)", gSpoofVersion, gSpoofBuild]);
        }
        return gSpoofSystemVersionPlistData;
    }
    return %orig;
}

+ (id)dataWithContentsOfURL:(NSURL *)url {
    if (gIsActiveForCurrentApp && gSpoofSystemVersionPlistData && [url.path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"]) {
        if (SOSShouldLogOnceForKey(@"NSData_url")) {
            SOSWriteLog(@"6g. NSData URL(SystemVersion.plist)", [NSString stringWithFormat:@"Gia: %@ (%@)", gSpoofVersion, gSpoofBuild]);
        }
        return gSpoofSystemVersionPlistData;
    }
    return %orig;
}

+ (id)dataWithContentsOfURL:(NSURL *)url options:(NSDataReadingOptions)readOptionsMask error:(NSError **)errorPtr {
    if (gIsActiveForCurrentApp && gSpoofSystemVersionPlistData && [url.path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"]) {
        if (SOSShouldLogOnceForKey(@"NSData_urlOpts")) {
            SOSWriteLog(@"6h. NSData URL opts(SystemVersion.plist)", [NSString stringWithFormat:@"Gia: %@ (%@)", gSpoofVersion, gSpoofBuild]);
        }
        return gSpoofSystemVersionPlistData;
    }
    return %orig;
}
%end

// ============================================================================
// CỬA 7: NSBundle hệ thống
// ============================================================================
%hook NSBundle
- (id)objectForInfoDictionaryKey:(NSString *)key {
    id val = %orig;
    if (gIsActiveForCurrentApp && [val isKindOfClass:[NSString class]] && gRealOSVersion.length > 0 && [(NSString *)val isEqualToString:gRealOSVersion]) {
        NSString *bPath = [self bundlePath];
        if ([bPath hasPrefix:@"/System/Library/"]) {
            if (SOSShouldLogOnceForKey([NSString stringWithFormat:@"NSBundle_%@_%@", bPath.lastPathComponent, key])) {
                SOSWriteLog(@"7. NSBundle.infoDictionary", [NSString stringWithFormat:@"%@ [%@]: %@ -> Gia: %@", bPath.lastPathComponent, key, val, gSpoofVersion]);
            }
            return gSpoofVersion;
        }
    }
    return val;
}
%end

// ============================================================================
// CỬA 8: HTTP Request & CFNetwork User-Agent
// ============================================================================
static NSURLRequest *SOSSanitizeURLRequest(NSURLRequest *request) {
    if (!request || !gIsActiveForCurrentApp) return request;

    NSMutableURLRequest *mut = [request isKindOfClass:[NSMutableURLRequest class]]
        ? (NSMutableURLRequest *)request
        : [request mutableCopy];

    NSDictionary<NSString *, NSString *> *headers = [mut allHTTPHeaderFields];
    NSString *existingUA = nil;

    for (NSString *hKey in headers.allKeys) {
        NSString *hVal = headers[hKey];
        if ([hKey caseInsensitiveCompare:@"User-Agent"] == NSOrderedSame) {
            existingUA = hVal;
        }
        NSString *cleanVal = SOSSanitizeStringValue(hVal);
        if (![cleanVal isEqualToString:hVal]) {
            [mut setValue:cleanVal forHTTPHeaderField:hKey];
            if (SOSShouldLogOnceForKey([@"HeaderFix_" stringByAppendingString:hKey])) {
                SOSWriteLog(@"8a. HTTP Header Fix", [NSString stringWithFormat:@"%@: %@ -> %@", hKey, hVal, cleanVal]);
            }
        }
    }

    if (!existingUA || existingUA.length == 0) {
        NSDictionary *info = [[NSBundle mainBundle] infoDictionary];
        NSString *execName = info[@"CFBundleExecutable"] ?: @"App";
        NSString *appVer = info[@"CFBundleVersion"] ?: @"1";
        NSString *spoofUA = [NSString stringWithFormat:@"%@/%@ CFNetwork/%@ Darwin/%@", execName, appVer, gSpoofCFNetworkVer, gSpoofDarwinRelease];
        [mut setValue:spoofUA forHTTPHeaderField:@"User-Agent"];
        if (SOSShouldLogOnceForKey(@"DefaultUAInjected")) {
            SOSWriteLog(@"8b. CFNetwork User-Agent", [NSString stringWithFormat:@"Da thay mac dinh -> %@", spoofUA]);
        }
    }

    NSString *host = mut.URL.host ?: @"unknown";
    if (SOSShouldLogOnceForKey([@"HTTP_Host_" stringByAppendingString:host])) {
        SOSWriteLog(@"8c. HTTP Request", [NSString stringWithFormat:@"Host: %@ | UA: %@", host, [mut valueForHTTPHeaderField:@"User-Agent"]]);
    }

    return mut;
}

%hook NSMutableURLRequest
- (void)setValue:(NSString *)value forHTTPHeaderField:(NSString *)field {
    NSString *clean = gIsActiveForCurrentApp ? SOSSanitizeStringValue(value) : value;
    %orig(clean, field);
}

- (void)addValue:(NSString *)value forHTTPHeaderField:(NSString *)field {
    NSString *clean = gIsActiveForCurrentApp ? SOSSanitizeStringValue(value) : value;
    %orig(clean, field);
}
%end

%hook NSURLSession
- (NSURLSessionDataTask *)dataTaskWithRequest:(NSURLRequest *)request {
    return %orig(SOSSanitizeURLRequest(request));
}

- (NSURLSessionDataTask *)dataTaskWithRequest:(NSURLRequest *)request completionHandler:(void (^)(NSData *data, NSURLResponse *response, NSError *error))completionHandler {
    return %orig(SOSSanitizeURLRequest(request), completionHandler);
}

- (NSURLSessionUploadTask *)uploadTaskWithRequest:(NSURLRequest *)request fromData:(NSData *)bodyData {
    return %orig(SOSSanitizeURLRequest(request), bodyData);
}

- (NSURLSessionUploadTask *)uploadTaskWithRequest:(NSURLRequest *)request fromData:(NSData *)bodyData completionHandler:(void (^)(NSData *data, NSURLResponse *response, NSError *error))completionHandler {
    return %orig(SOSSanitizeURLRequest(request), bodyData, completionHandler);
}
%end

%end // end group SpoofHooks

// ============================================================================
// KHỞI TẠO TĨNH TẠI %ctor (ĐỌC 1 LẦN VÀO RAM + TẠO FILE PLIST GIẢ TRONG /tmp)
// ============================================================================
%ctor {
    @autoreleasepool {
        gBundleID = [[NSBundle mainBundle] bundleIdentifier];
        if (!gBundleID) return;

        // Trong SpringBoard: chỉ bật bộ gom log xuyên sandbox
        if ([gBundleID isEqualToString:@"com.apple.springboard"]) {
            gSBCollectorQueue = dispatch_queue_create("com.vn.spoofos18.sbcollector", DISPATCH_QUEUE_SERIAL);
            CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
            CFNotificationCenterAddObserver(darwin, NULL, SOSDarwinCallback, NOTIFY_SYNC_LOGS, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
            CFNotificationCenterAddObserver(darwin, NULL, SOSDarwinCallback, NOTIFY_CLEAR_LOGS, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
            return;
        }

        // Bỏ qua Cài đặt và backboardd để đảm bảo an toàn tuyệt đối
        if ([gBundleID isEqualToString:@"com.apple.Preferences"] ||
            [gBundleID isEqualToString:@"com.apple.backboardd"]) {
            return;
        }

        NSDictionary *prefs = SOSLoadPrefs();
        if (!prefs) return;

        BOOL globalEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : NO;
        if (!globalEnabled) return;

        NSDictionary *enabledApps = prefs[@"enabledApps"];
        if (![enabledApps isKindOfClass:[NSDictionary class]]) return;

        BOOL appSelected = [enabledApps[gBundleID] boolValue];
        if (!appSelected) return;

        // Lưu phiên bản & build thật trước khi hook
        NSDictionary *realSysDict = [NSDictionary dictionaryWithContentsOfFile:@"/System/Library/CoreServices/SystemVersion.plist"];
        gRealOSVersion = [realSysDict[@"ProductVersion"] copy] ?: @"16.3.1";
        gRealOSVersionUnderscore = [gRealOSVersion stringByReplacingOccurrencesOfString:@"." withString:@"_"];
        gRealBuildVersion = [realSysDict[@"ProductBuildVersion"] copy] ?: @"";

        // Đọc version đã chọn (mặc định 18.0)
        NSString *selectedVer = prefs[@"spoofVersion"];
        if ([selectedVer isKindOfClass:[NSString class]] && selectedVer.length > 0) {
            gSpoofVersion = [selectedVer copy];
        } else {
            gSpoofVersion = @"18.0";
        }
        gSpoofVersionUnderscore = [gSpoofVersion stringByReplacingOccurrencesOfString:@"." withString:@"_"];

        NSDictionary *map = SOSVersionBuildMap();
        NSDictionary *entry = map[gSpoofVersion];
        if (entry) {
            gSpoofBuild = [entry[@"build"] copy];
            gSpoofDarwinRelease = [entry[@"darwin"] copy];
            gSpoofKernelVersion = [entry[@"kver"] copy];
            gSpoofCFNetworkVer = [entry[@"cfnet"] copy];
        } else {
            gSpoofBuild = @"22A3354";
            gSpoofDarwinRelease = @"24.0.0";
            gSpoofKernelVersion = @"Darwin Kernel Version 24.0.0: Mon Aug 12 20:51:54 PDT 2024; root:xnu-11215.1.10~2/RELEASE_ARM64_T8101";
            gSpoofCFNetworkVer = @"1568.100.1";
        }

        // Tạo dữ liệu & file SystemVersion.plist giả trong sandbox của app để redirect an toàn cho fopen/open/stat/access
        NSMutableDictionary *fakePlistDict = [realSysDict mutableCopy] ?: [NSMutableDictionary dictionary];
        fakePlistDict[@"ProductName"] = @"iPhone OS";
        fakePlistDict[@"ProductVersion"] = gSpoofVersion;
        fakePlistDict[@"ProductBuildVersion"] = gSpoofBuild;
        gSpoofSystemVersionPlistData = [NSPropertyListSerialization dataWithPropertyList:fakePlistDict
                                                                                  format:NSPropertyListXMLFormat_v1_0
                                                                                 options:0
                                                                                   error:nil];

        gFakeSystemVersionPlistPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"spoofos18_sysver.plist"];
        if (gSpoofSystemVersionPlistData && [gSpoofSystemVersionPlistData writeToFile:gFakeSystemVersionPlistPath atomically:YES]) {
            strlcpy(gFakeSystemVersionPlistCStr, [gFakeSystemVersionPlistPath UTF8String], sizeof(gFakeSystemVersionPlistCStr));
            gFakeSystemVersionPlistReady = YES;
        }

        // Tách major.minor.patch
        NSArray<NSString *> *parts = [gSpoofVersion componentsSeparatedByString:@"."];
        gMajorVersion = parts.count > 0 ? [parts[0] integerValue] : 18;
        gMinorVersion = parts.count > 1 ? [parts[1] integerValue] : 0;
        gPatchVersion = parts.count > 2 ? [parts[2] integerValue] : 0;

        gIsActiveForCurrentApp = YES;
        gLoggedKeys = [NSMutableSet set];
        gLogQueue = dispatch_queue_create("com.vn.spoofos18.logqueue", DISPATCH_QUEUE_SERIAL);
        gAppLocalLogPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"spoofos18_diag.log"];

        // Xóa log phiên cũ của app này để log mới luôn sạch
        [[NSFileManager defaultManager] removeItemAtPath:gAppLocalLogPath error:nil];

        // Kích hoạt Objective-C hooks
        %init(SpoofHooks);

        // Kích hoạt MobileGestalt hooks
        void *mgHandle = dlopen("/usr/lib/libMobileGestalt.dylib", RTLD_LAZY);
        if (mgHandle) {
            void *symCopy = dlsym(mgHandle, "MGCopyAnswer");
            if (symCopy) MSHookFunction(symCopy, (void *)hook_MGCopyAnswer, (void **)&orig_MGCopyAnswer);

            void *symGetStr = dlsym(mgHandle, "MGGetStringAnswer");
            if (symGetStr) MSHookFunction(symGetStr, (void *)hook_MGGetStringAnswer, (void **)&orig_MGGetStringAnswer);
        }

        // Kích hoạt C-layer sysctl / uname hooks
        MSHookFunction((void *)sysctlbyname, (void *)hook_sysctlbyname, (void **)&orig_sysctlbyname);
        MSHookFunction((void *)sysctl, (void *)hook_sysctl, (void **)&orig_sysctl);
        MSHookFunction((void *)uname, (void *)hook_uname, (void **)&orig_uname);

        // Kích hoạt redirect an toàn SystemVersion.plist ở tầng C
        MSHookFunction((void *)fopen, (void *)hook_fopen, (void **)&orig_fopen);
        MSHookFunction((void *)open, (void *)hook_open, (void **)&orig_open);
        MSHookFunction((void *)openat, (void *)hook_openat, (void **)&orig_openat);
        MSHookFunction((void *)stat, (void *)hook_stat, (void **)&orig_stat);
        MSHookFunction((void *)access, (void *)hook_access, (void **)&orig_access);

        SOSWriteLog(@"0. KHOI TAO TWEAK",
                    [NSString stringWithFormat:@"Ban %@ | Nap vao %@ | Goc: %@ (%@) -> Gia: iOS %@ (Build %@, Darwin %@, RedirectPlist: %@)",
                     TWEAK_VERSION_TAG, gBundleID, gRealOSVersion, gRealBuildVersion, gSpoofVersion, gSpoofBuild, gSpoofDarwinRelease,
                     gFakeSystemVersionPlistReady ? @"OK" : @"NO"]);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), NOTIFY_SYNC_LOGS, NULL, NULL, YES);
    }
}
