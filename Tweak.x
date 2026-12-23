// Bản dành cho DOCK TỰ ẨN: thẻ giờ, ngày, pin ở góc trên trái
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

// Vị trí và kích thước thẻ, chỉnh tại đây
static const CGFloat kX = 6, kY = 6, kW = 138, kH = 40;

static __weak id gController;
static id gDisplay;        // màn hình xe, lấy từ lúc CarFlow tạo cửa sổ
static id gCardDisplay;
static UIWindow *gCard;
static UIView *gPanel;
static UILabel *gTime, *gDate, *gPercent;
static UIView *gFill;

// Phần trăm pin chính xác lấy từ SpringBoard
static NSInteger DDBattery(void) {
    Class cls = objc_getClass("SBUIController");
    SEL shared = NSSelectorFromString(@"sharedInstance");
    SEL capacity = NSSelectorFromString(@"batteryCapacityAsPercentage");
    if ([cls respondsToSelector:shared]) {
        id ui = ((id (*)(id, SEL))[(id)cls methodForSelector:shared])(cls, shared);
        if ([ui respondsToSelector:capacity])
            return ((int (*)(id, SEL))[ui methodForSelector:capacity])(ui, capacity);
    }
    UIDevice.currentDevice.batteryMonitoringEnabled = YES;
    return lroundf(UIDevice.currentDevice.batteryLevel * 100);
}

static UILabel *DDText(CGRect frame, CGFloat size, NSTextAlignment align) {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.textColor = UIColor.whiteColor;
    label.textAlignment = align;
    label.font = [UIFont monospacedDigitSystemFontOfSize:size weight:UIFontWeightBold];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.6;
    [gPanel addSubview:label];
    return label;
}

// Tạo cửa sổ bằng chính hàm của CarFlow để hiện được trên màn xe
static void DDBuild(void) {
    gCard.hidden = YES;
    gCard = nil;
    id controller = gController;
    SEL make = NSSelectorFromString(@"passthroughWindow:frame:");
    if (![controller respondsToSelector:make]) return;
    gCard = ((UIWindow *(*)(id, SEL, id, CGRect))[controller methodForSelector:make])(
        controller, make, gDisplay, CGRectMake(kX, kY, kW, kH));
    if (!gCard) return;
    gCardDisplay = gDisplay;
    gCard.userInteractionEnabled = NO; // chạm xuyên qua

    gPanel = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kW, kH)];
    gPanel.backgroundColor = [UIColor colorWithRed:0.05 green:0.08 blue:0.13 alpha:0.82];
    gPanel.layer.cornerRadius = 11;
    gPanel.layer.borderWidth = 1;
    gPanel.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.18].CGColor;
    gPanel.clipsToBounds = YES;
    [(gCard.rootViewController.view ?: gCard) addSubview:gPanel];

    // Giờ lớn bên trái, ngày và pin bên phải
    gTime = DDText(CGRectMake(6, 0, 62, kH), 22, NSTextAlignmentCenter);
    gDate = DDText(CGRectMake(72, 4, kW - 78, 17), 11, NSTextAlignmentLeft);

    UIView *body = [[UIView alloc] initWithFrame:CGRectMake(72, 23, 22, 11)];
    body.layer.borderWidth = 1;
    body.layer.borderColor = UIColor.whiteColor.CGColor;
    body.layer.cornerRadius = 3;
    gFill = [[UIView alloc] initWithFrame:CGRectZero];
    [body addSubview:gFill];
    [gPanel addSubview:body];
    UIView *tip = [[UIView alloc] initWithFrame:CGRectMake(95, 26, 2, 5)];
    tip.backgroundColor = UIColor.whiteColor;
    [gPanel addSubview:tip];
    gPercent = DDText(CGRectMake(101, 20, kW - 105, 17), 11, NSTextAlignmentLeft);
}

static NSString *DDFormat(NSString *format) {
    static NSDateFormatter *formatter;
    if (!formatter) {
        formatter = [NSDateFormatter new];
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"vi_VN"];
    }
    formatter.timeZone = NSTimeZone.localTimeZone;
    formatter.dateFormat = format;
    return [formatter stringFromDate:[NSDate date]];
}

static void DDHideClock(id controller) {
    SEL sel = NSSelectorFromString(@"clock");
    if (![controller respondsToSelector:sel]) return;
    id clock = ((id (*)(id, SEL))[controller methodForSelector:sel])(controller, sel);
    if ([clock isKindOfClass:UIView.class]) ((UIView *)clock).alpha = 0;
}

static void DDRefresh(void) {
    DDHideClock(gController);
    if (!gDisplay) {
        gCard.hidden = YES;
        return;
    }
    if (!gCard || gCardDisplay != gDisplay) DDBuild();
    if (!gCard) return;

    gTime.text = DDFormat(@"HH:mm");
    gDate.text = [DDFormat(@"EEE, dd/MM") stringByReplacingOccurrencesOfString:@"Th " withString:@"Thứ "];

    NSInteger percent = DDBattery();
    UIDevice.currentDevice.batteryMonitoringEnabled = YES;
    UIDeviceBatteryState state = UIDevice.currentDevice.batteryState;
    BOOL charging = state == UIDeviceBatteryStateCharging || state == UIDeviceBatteryStateFull;
    gPercent.text = [NSString stringWithFormat:@"%ld%%%@", (long)percent, charging ? @" ⚡" : @""];
    gFill.frame = CGRectMake(2, 2, 18 * MAX(0, MIN(percent, 100)) / 100.0, 7);
    gFill.backgroundColor = percent <= 20 && !charging ? UIColor.systemRedColor : UIColor.systemGreenColor;

    gCard.windowLevel = 100000; // nằm trên cả menu và popup của CarFlow
    gCard.frame = CGRectMake(kX, kY, kW, kH);
    gCard.hidden = NO;
}

static void DDCapture(id controller) {
    gController = controller;
    dispatch_async(dispatch_get_main_queue(), ^{
        DDRefresh();
        static NSTimer *timer;
        if (!timer) {
            timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) {
                DDRefresh();
            }];
        }
    });
}

%hook CPRCarUIController

- (id)window:(id)display frame:(CGRect)frame {
    if (display) gDisplay = display;
    if (!gController) DDCapture(self);
    return %orig;
}

- (id)passthroughWindow:(id)display frame:(CGRect)frame {
    if (display) gDisplay = display;
    if (!gController) DDCapture(self);
    return %orig;
}

// Ngắt CarPlay
- (void)closeWindows {
    %orig;
    gCard.hidden = YES;
    gCard = nil;
    gDisplay = nil;
}

// Chỉ làm trong suốt thanh giờ góc phải, không đổi logic của CarFlow
- (void)setClockVisible:(BOOL)visible {
    %orig;
    DDHideClock(self);
    if (!gController) DDCapture(self);
}

- (void)setDockBarView:(UIView *)view {
    %orig;
    if (view) DDCapture(self);
}

- (void)updateDockStatus {
    %orig;
    DDCapture(self);
}

%end

%ctor {
    if (objc_getClass("CPRCarUIController")) {
        %init;
    } else {
        NSLog(@"[DockDate] Khong tim thay CPRCarUIController");
    }
}
