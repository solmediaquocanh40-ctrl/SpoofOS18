#import "SOSRootListController.h"
#import <objc/runtime.h>

#define SHARED_LOG_PATH @"/var/jb/var/mobile/Library/Preferences/com.vn.spoofos18.log"
#define ROOTLESS_PREFS_PATH @"/var/jb/var/mobile/Library/Preferences/com.vn.spoofos18.plist"

@interface LSApplicationProxy (SOSLog)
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

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:ROOTLESS_PREFS_PATH];
    id val = prefs[specifier.properties[@"key"]];
    return val ?: specifier.properties[@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSMutableDictionary *prefs = [NSMutableDictionary dictionaryWithContentsOfFile:ROOTLESS_PREFS_PATH] ?: [NSMutableDictionary dictionary];
    NSString *key = specifier.properties[@"key"];
    if (key && value) {
        prefs[key] = value;
        [prefs writeToFile:ROOTLESS_PREFS_PATH atomically:YES];
    }
}

- (NSArray<NSString *> *)allAppSandboxLogPaths {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:ROOTLESS_PREFS_PATH];
    NSDictionary *enabledApps = prefs[@"enabledApps"];
    Class proxyClass = objc_getClass("LSApplicationProxy");

    if ([enabledApps isKindOfClass:[NSDictionary class]] && proxyClass) {
        for (NSString *bid in enabledApps.allKeys) {
            if (![enabledApps[bid] boolValue]) continue;
            id proxy = [proxyClass applicationProxyForIdentifier:bid];
            NSURL *containerURL = [proxy dataContainerURL];
            if (containerURL.path.length > 0) {
                NSString *logFile = [[containerURL.path stringByAppendingPathComponent:@"tmp"] stringByAppendingPathComponent:@"spoofos18_diag.log"];
                [paths addObject:logFile];
            }
        }
    }
    return paths;
}

- (NSString *)readCombinedLogContent {
    NSMutableString *combined = [NSMutableString string];

    // 1. Đọc log từ sandbox tmp/ của từng ứng dụng đã bật
    for (NSString *path in [self allAppSandboxLogPaths]) {
        NSString *appLog = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
        if (appLog.length > 0) {
            [combined appendString:appLog];
        }
    }

    // 2. Đọc thêm log dùng chung nếu có
    NSString *sharedContent = [NSString stringWithContentsOfFile:SHARED_LOG_PATH encoding:NSUTF8StringEncoding error:nil];
    if (sharedContent.length > 0 && [combined rangeOfString:sharedContent].location == NSNotFound) {
        [combined appendString:sharedContent];
    }

    if (combined.length == 0) {
        return @"Chưa có dữ liệu log nào được ghi nhận.\nHãy bật tweak, chọn app cần theo dõi rồi mở app đó lên.";
    }
    return [combined copy];
}

- (void)showAlertTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)viewLogAction {
    NSString *logText = [self readCombinedLogContent];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Log chẩn đoán" message:logText preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Copy Log" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        [UIPasteboard generalPasteboard].string = logText;
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)copyLogAction {
    NSString *logText = [self readCombinedLogContent];
    [UIPasteboard generalPasteboard].string = logText;
    [self showAlertTitle:@"Đã sao chép" message:@"Toàn bộ nội dung log đã được copy vào bộ nhớ tạm."];
}

- (void)shareLogAction {
    NSString *logText = [self readCombinedLogContent];
    if ([logText hasPrefix:@"Chưa có dữ liệu log"]) {
        [self showAlertTitle:@"Chưa có file log" message:@"Hiện tại chưa có dữ liệu log nào để chia sẻ."];
        return;
    }

    NSString *exportPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"SpoofOS18_Diagnostic.log"];
    [logText writeToFile:exportPath atomically:YES encoding:NSUTF8StringEncoding error:nil];

    NSURL *fileURL = [NSURL fileURLWithPath:exportPath];
    UIActivityViewController *activityVC = [[UIActivityViewController alloc] initWithActivityItems:@[fileURL] applicationActivities:nil];
    if (activityVC.popoverPresentationController) {
        activityVC.popoverPresentationController.sourceView = self.view;
        activityVC.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2.0, self.view.bounds.size.height / 2.0, 1, 1);
    }
    [self presentViewController:activityVC animated:YES completion:nil];
}

- (void)clearLogAction {
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:SHARED_LOG_PATH error:nil];
    for (NSString *path in [self allAppSandboxLogPaths]) {
        [fm removeItemAtPath:path error:nil];
    }
    [self showAlertTitle:@"Đã xóa log" message:@"Toàn bộ lịch sử log chẩn đoán đã được làm sạch."];
}

@end
