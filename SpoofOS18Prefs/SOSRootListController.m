#import "SOSRootListController.h"
#import <objc/runtime.h>

#define SHARED_LOG_PATH @"/var/jb/var/mobile/Library/Preferences/com.vn.spoofos18.log"
#define ROOTLESS_PREFS_PATH @"/var/jb/var/mobile/Library/Preferences/com.vn.spoofos18.plist"
#define ROOTFUL_PREFS_PATH @"/var/mobile/Library/Preferences/com.vn.spoofos18.plist"

#define NOTIFY_SYNC_LOGS CFSTR("com.vn.spoofos18.syncnow")
#define NOTIFY_CLEAR_LOGS CFSTR("com.vn.spoofos18.clearlog")

@interface LSApplicationProxy : NSObject
+ (instancetype)applicationProxyForIdentifier:(NSString *)identifier;
@property (nonatomic, readonly) NSURL *dataContainerURL;
@end

@implementation SOSRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (NSDictionary *)loadCurrentPrefs {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:ROOTLESS_PREFS_PATH];
    if (!prefs) {
        prefs = [NSDictionary dictionaryWithContentsOfFile:ROOTFUL_PREFS_PATH];
    }
    return prefs ?: @{};
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSDictionary *prefs = [self loadCurrentPrefs];
    id val = prefs[specifier.properties[@"key"]];
    return val ?: specifier.properties[@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSMutableDictionary *prefs = [[self loadCurrentPrefs] mutableCopy];
    NSString *key = specifier.properties[@"key"];
    if (key && value) {
        prefs[key] = value;
        [prefs writeToFile:ROOTLESS_PREFS_PATH atomically:YES];
    }
}

- (void)requestSpringBoardLogSyncWithCompletion:(void (^)(NSString *logText, BOOL hasRealLog))completion {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), NOTIFY_SYNC_LOGS, NULL, NULL, YES);

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSString *sharedContent = [NSString stringWithContentsOfFile:SHARED_LOG_PATH encoding:NSUTF8StringEncoding error:nil];
        if (sharedContent.length > 0) {
            if (completion) completion(sharedContent, YES);
            return;
        }

        NSDictionary *prefs = [self loadCurrentPrefs];
        NSDictionary *enabledApps = [prefs[@"enabledApps"] isKindOfClass:[NSDictionary class]] ? prefs[@"enabledApps"] : @{};
        Class proxyClass = objc_getClass("LSApplicationProxy");

        NSMutableString *directCombined = [NSMutableString string];
        if (proxyClass) {
            for (NSString *bid in enabledApps.allKeys) {
                if (![enabledApps[bid] boolValue]) continue;
                id proxy = [proxyClass applicationProxyForIdentifier:bid];
                NSURL *containerURL = [proxy dataContainerURL];
                if (containerURL.path.length > 0) {
                    NSString *logFile = [[containerURL.path stringByAppendingPathComponent:@"tmp"] stringByAppendingPathComponent:@"spoofos18_diag.log"];
                    NSString *appLog = [NSString stringWithContentsOfFile:logFile encoding:NSUTF8StringEncoding error:nil];
                    if (appLog.length > 0) {
                        [directCombined appendFormat:@"=== APP: %@ ===\n%@\n", bid, appLog];
                    }
                }
            }
        }

        if (directCombined.length > 0) {
            if (completion) completion([directCombined copy], YES);
            return;
        }

        BOOL isEnabled = [prefs[@"enabled"] boolValue];
        NSString *ver = prefs[@"spoofVersion"] ?: @"18.0";
        NSMutableArray *selectedList = [NSMutableArray array];
        for (NSString *bid in enabledApps.allKeys) {
            if ([enabledApps[bid] boolValue]) [selectedList addObject:bid];
        }

        NSString *statusMsg = [NSString stringWithFormat:
            @"Chưa có dữ liệu log nào được ghi nhận.\n\n"
            @"• Phiên bản tweak: v1.0.7\n"
            @"• Công tắc tổng: %@\n"
            @"• Phiên bản giả lập: iOS %@\n"
            @"• App đã chọn (%lu): %@\n\n"
            @"Hướng dẫn: Bật công tắc tổng, chọn app trong danh sách, vuốt tắt hẳn app (đa nhiệm) rồi mở lại app để bắt đầu ghi log.",
            isEnabled ? @"ĐANG BẬT" : @"ĐANG TẮT",
            ver,
            (unsigned long)selectedList.count,
            selectedList.count > 0 ? [selectedList componentsJoinedByString:@", "] : @"Chưa chọn app nào"
        ];
        if (completion) completion(statusMsg, NO);
    });
}

- (void)showAlertTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)viewLogAction:(PSSpecifier *)specifier {
    [self requestSpringBoardLogSyncWithCompletion:^(NSString *logText, BOOL hasRealLog) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Log chẩn đoán (v1.0.7)" message:logText preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Copy Log" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            [UIPasteboard generalPasteboard].string = logText;
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    }];
}

- (void)copyLogAction:(PSSpecifier *)specifier {
    [self requestSpringBoardLogSyncWithCompletion:^(NSString *logText, BOOL hasRealLog) {
        [UIPasteboard generalPasteboard].string = logText;
        [self showAlertTitle:hasRealLog ? @"Đã sao chép Log" : @"Chưa có Log mới"
                     message:hasRealLog ? @"Toàn bộ nội dung log đã được copy vào bộ nhớ tạm." : logText];
    }];
}

- (void)shareLogAction:(PSSpecifier *)specifier {
    [self requestSpringBoardLogSyncWithCompletion:^(NSString *logText, BOOL hasRealLog) {
        if (!hasRealLog) {
            [self showAlertTitle:@"Chưa có dữ liệu Log" message:logText];
            return;
        }

        UIActivityViewController *activityVC = [[UIActivityViewController alloc] initWithActivityItems:@[logText] applicationActivities:nil];
        if (activityVC.popoverPresentationController) {
            activityVC.popoverPresentationController.sourceView = self.view;
            activityVC.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2.0, self.view.bounds.size.height / 2.0, 1, 1);
        }
        [self presentViewController:activityVC animated:YES completion:nil];
    }];
}

- (void)clearLogAction:(PSSpecifier *)specifier {
    [[NSFileManager defaultManager] removeItemAtPath:SHARED_LOG_PATH error:nil];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), NOTIFY_CLEAR_LOGS, NULL, NULL, YES);
    [self showAlertTitle:@"Đã xóa log" message:@"Toàn bộ lịch sử log chẩn đoán trong hệ thống và sandbox đã được làm sạch."];
}

@end
