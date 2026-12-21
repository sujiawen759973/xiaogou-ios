#import <UIKit/UIKit.h>

static NSString *const kBase = @"http://115.159.125.83";
static NSString *const kStoreKey = @"hxq_license_v1";

static UIViewController *topController(void) {
    UIWindow *window = UIApplication.sharedApplication.windows.firstObject;
    UIViewController *vc = window.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}
static void postJSON(NSString *path, NSDictionary *body, void (^done)(NSDictionary *, NSError *)) {
    NSURL *url = [NSURL URLWithString:[kBase stringByAppendingString:path]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 12;
    [req setValue:@"application/json; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err) { dispatch_async(dispatch_get_main_queue(), ^{ done(nil, err); }); return; }
        NSDictionary *j = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ done([j isKindOfClass:NSDictionary.class] ? j : nil, nil); });
    }] resume];
}
static NSString *deviceID(void) {
    NSString *s = UIDevice.currentDevice.identifierForVendor.UUIDString;
    return s.length ? s : @"ios-unknown";
}
static void showGate(NSString *notice) {
    UIViewController *top = topController();
    if (!top || [top isKindOfClass:UIAlertController.class]) return;
    NSString *msg = notice.length ? [notice stringByAppendingString:@"\n请输入卡密完成设备绑定"] : @"请输入卡密完成设备绑定";
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"小狗打卡 · 卡密激活" message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"HXQ-XXXX-XXXX-XXXX";
        tf.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"退出" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { exit(0); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"激活" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *code = [[a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] uppercaseString];
        if (![code hasPrefix:@"HXQ-"]) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 300ull * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ showGate(@"卡密格式不对，应为 HXQ-XXXX-XXXX-XXXX"); }); return; }
        NSString *dev = deviceID();
        postJSON(@"/api/activate", @{@"code":code, @"device":dev}, ^(NSDictionary *j, NSError *err) {
            if (!j) { showGate(@"连接授权服务器失败，请检查网络后重试"); return; }
            if (![j[@"ok"] boolValue]) { showGate(j[@"message"] ?: @"激活失败"); return; }
            NSDictionary *save = @{@"code":code, @"device":dev, @"token":j[@"token"] ?: @"", @"expiresAt":j[@"expiresAt"] ?: @0};
            [NSUserDefaults.standardUserDefaults setObject:save forKey:kStoreKey];
            [NSUserDefaults.standardUserDefaults synchronize];
            UIAlertController *ok = [UIAlertController alertControllerWithTitle:@"授权成功" message:[NSString stringWithFormat:@"已绑定本机 · %@", j[@"planName"] ?: @""] preferredStyle:UIAlertControllerStyleAlert];
            [ok addAction:[UIAlertAction actionWithTitle:@"进入小狗打卡" style:UIAlertActionStyleDefault handler:nil]];
            [topController() presentViewController:ok animated:YES completion:nil];
        });
    }]];
    [top presentViewController:a animated:YES completion:nil];
}
static void checkLicense(NSString *notice) {
    NSDictionary *saved = [NSUserDefaults.standardUserDefaults dictionaryForKey:kStoreKey];
    if (!saved || ![saved[@"token"] isKindOfClass:NSString.class] || [saved[@"token"] length] == 0) { showGate(notice); return; }
    NSNumber *exp = [saved[@"expiresAt"] isKindOfClass:NSNumber.class] ? saved[@"expiresAt"] : @0;
    if (exp.longLongValue > 0 && exp.longLongValue < (long long)(NSDate.date.timeIntervalSince1970 * 1000.0)) { showGate(@"卡密已到期"); return; }
    postJSON(@"/api/verify", @{@"code":saved[@"code"] ?: @"", @"device":deviceID(), @"token":saved[@"token"]}, ^(NSDictionary *j, NSError *err) {
        if (!j) return; // offline: retain cached authorization until its expiry
        if (![j[@"ok"] boolValue]) { showGate(j[@"message"] ?: @"授权已失效，请重新激活"); }
    });
}
__attribute__((constructor)) static void xiaogou_init(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        __block int tries = 0;
        NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:0.6 repeats:YES block:^(NSTimer *t) {
            if (!topController()) { if (++tries > 30) [t invalidate]; return; }
            [t invalidate];
            checkLicense(nil);
        }];
        [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
            if (![topController() isKindOfClass:UIAlertController.class]) checkLicense(nil);
        }];
    });
}
