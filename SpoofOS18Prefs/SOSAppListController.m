#import "SOSAppListController.h"
#import <objc/runtime.h>

#define ROOTLESS_PREFS_PATH @"/var/jb/var/mobile/Library/Preferences/com.vn.spoofos18.plist"

@interface LSApplicationProxy : NSObject
@property (nonatomic, readonly) NSString *applicationIdentifier;
@property (nonatomic, readonly) NSString *localizedName;
@property (nonatomic, readonly) NSString *applicationType;
@end

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (NSArray<LSApplicationProxy *> *)allInstalledApplications;
@end

@interface UIImage (PrivateIcon)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundleIdentifier format:(int)format scale:(CGFloat)scale;
@end

@interface SOSAppItem : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *bundleID;
@property (nonatomic, assign) BOOL isSystem;
@property (nonatomic, strong) UIImage *icon;
@end

@implementation SOSAppItem
@end

@interface SOSAppListController ()
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<SOSAppItem *> *userApps;
@property (nonatomic, strong) NSArray<SOSAppItem *> *systemApps;
@property (nonatomic, strong) NSArray<SOSAppItem *> *filteredApps;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *enabledApps;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation SOSAppListController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Chọn ứng dụng";

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.delegate = self;
    self.tableView.dataSource = self;
    self.tableView.rowHeight = 56.0;
    [self.view addSubview:self.tableView];

    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:ROOTLESS_PREFS_PATH];
    NSDictionary *savedMap = prefs[@"enabledApps"];
    self.enabledApps = [savedMap isKindOfClass:[NSDictionary class]] ? [savedMap mutableCopy] : [NSMutableDictionary dictionary];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"Tìm tên app hoặc Bundle ID...";
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:self.spinner];
    [self.spinner startAnimating];

    [self scanInstalledApplications];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    self.tableView.frame = self.view.bounds;
}

- (void)saveEnabledAppsToDisk {
    NSMutableDictionary *prefs = [NSMutableDictionary dictionaryWithContentsOfFile:ROOTLESS_PREFS_PATH] ?: [NSMutableDictionary dictionary];
    prefs[@"enabledApps"] = [self.enabledApps copy];
    [prefs writeToFile:ROOTLESS_PREFS_PATH atomically:YES];
}

- (void)addManualBundleIDAction {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Thêm Bundle ID thủ công"
                                                                   message:@"Nhập chính xác Bundle ID của ứng dụng/game (ví dụ: com.hanggame.tengame):"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull textField) {
        textField.placeholder = @"com.example.game";
        textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Thêm & Bật" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *bid = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (bid.length > 0) {
            self.enabledApps[bid] = @YES;
            [self saveEnabledAppsToDisk];

            BOOL exists = NO;
            for (SOSAppItem *it in self.userApps) {
                if ([it.bundleID isEqualToString:bid]) { exists = YES; break; }
            }
            if (!exists) {
                SOSAppItem *custom = [[SOSAppItem alloc] init];
                custom.name = bid;
                custom.bundleID = bid;
                custom.isSystem = NO;
                NSMutableArray *updated = [self.userApps mutableCopy] ?: [NSMutableArray array];
                [updated insertObject:custom atIndex:0];
                self.userApps = [updated copy];
            }
            [self.tableView reloadData];
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)scanInstalledApplications {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        Class workspaceClass = objc_getClass("LSApplicationWorkspace");
        LSApplicationWorkspace *workspace = [workspaceClass defaultWorkspace];
        NSArray *allProxies = [workspace allInstalledApplications];

        NSMutableArray<SOSAppItem *> *users = [NSMutableArray array];
        NSMutableArray<SOSAppItem *> *systems = [NSMutableArray array];
        NSMutableSet<NSString *> *seenIDs = [NSMutableSet set];
        CGFloat scale = [UIScreen mainScreen].scale;

        for (id proxy in allProxies) {
            NSString *bid = [proxy applicationIdentifier];
            if (!bid || bid.length == 0) continue;
            [seenIDs addObject:bid];

            NSString *name = [proxy localizedName];
            if (!name || name.length == 0) name = bid;

            NSString *type = [proxy applicationType] ?: @"User";
            BOOL isSys = ![type isEqualToString:@"User"];

            SOSAppItem *item = [[SOSAppItem alloc] init];
            item.name = name;
            item.bundleID = bid;
            item.isSystem = isSys;

            if ([UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) {
                item.icon = [UIImage _applicationIconImageForBundleIdentifier:bid format:0 scale:scale];
            }

            if (isSys) {
                [systems addObject:item];
            } else {
                [users addObject:item];
            }
        }

        for (NSString *savedBid in self.enabledApps.allKeys) {
            if ([self.enabledApps[savedBid] boolValue] && ![seenIDs containsObject:savedBid]) {
                SOSAppItem *custom = [[SOSAppItem alloc] init];
                custom.name = savedBid;
                custom.bundleID = savedBid;
                custom.isSystem = NO;
                [users addObject:custom];
            }
        }

        NSSortDescriptor *sortByName = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(localizedCaseInsensitiveCompare:)];
        [users sortUsingDescriptors:@[sortByName]];
        [systems sortUsingDescriptors:@[sortByName]];

        dispatch_async(dispatch_get_main_queue(), ^{
            self.userApps = [users copy];
            self.systemApps = [systems copy];
            [self.spinner stopAnimating];
            self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                                                                   target:self
                                                                                                   action:@selector(addManualBundleIDAction)];
            [self.tableView reloadData];
        });
    });
}

- (BOOL)isSearching {
    return self.searchController.isActive && self.searchController.searchBar.text.length > 0;
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    NSString *query = searchController.searchBar.text;
    if (query.length == 0) {
        self.filteredApps = nil;
        [self.tableView reloadData];
        return;
    }

    NSPredicate *pred = [NSPredicate predicateWithFormat:@"name CONTAINS[cd] %@ OR bundleID CONTAINS[cd] %@", query, query];
    NSMutableArray *combined = [NSMutableArray array];
    [combined addObjectsFromArray:[self.userApps filteredArrayUsingPredicate:pred]];
    [combined addObjectsFromArray:[self.systemApps filteredArrayUsingPredicate:pred]];
    self.filteredApps = [combined copy];
    [self.tableView reloadData];
}

#pragma mark - TableView DataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self isSearching] ? 1 : 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if ([self isSearching]) return @"Kết quả tìm kiếm";
    return (section == 0) ? [NSString stringWithFormat:@"Ứng dụng người dùng (%lu)", (unsigned long)self.userApps.count]
                          : [NSString stringWithFormat:@"Ứng dụng hệ thống (%lu)", (unsigned long)self.systemApps.count];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if ([self isSearching]) return self.filteredApps.count;
    return (section == 0) ? self.userApps.count : self.systemApps.count;
}

- (SOSAppItem *)itemAtIndexPath:(NSIndexPath *)indexPath {
    if ([self isSearching]) return self.filteredApps[indexPath.row];
    return (indexPath.section == 0) ? self.userApps[indexPath.row] : self.systemApps[indexPath.row];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellID = @"SOSAppCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellID];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }

    SOSAppItem *item = [self itemAtIndexPath:indexPath];
    cell.textLabel.text = item.name;
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    cell.detailTextLabel.text = item.bundleID;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
    cell.imageView.image = item.icon;

    UISwitch *toggle = [[UISwitch alloc] init];
    toggle.on = [self.enabledApps[item.bundleID] boolValue];
    toggle.accessibilityIdentifier = item.bundleID;
    [toggle addTarget:self action:@selector(appSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;

    return cell;
}

- (void)appSwitchChanged:(UISwitch *)sender {
    NSString *bid = sender.accessibilityIdentifier;
    if (!bid) return;

    if (sender.isOn) {
        self.enabledApps[bid] = @YES;
    } else {
        [self.enabledApps removeObjectForKey:bid];
    }
    [self saveEnabledAppsToDisk];
}

@end
