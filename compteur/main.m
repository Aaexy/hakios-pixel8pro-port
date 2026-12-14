// Compteur: a tiny test application for HakiOS (installed over the cable, not part of the image). A number that
// goes up at every tap and is kept in the application's own preferences: after a restart of the phone, the
// application still on the home screen and the number where it was show that both the installation and the
// application's data are kept.
#import <UIKit/UIKit.h>

@interface CounterController : UIViewController
@property (nonatomic, strong) UILabel *number;
@end

@implementation CounterController
- (void)viewDidLoad {
	[super viewDidLoad];
	self.view.backgroundColor = UIColor.systemBackgroundColor;
	UILabel *title = [UILabel new];
	title.text = @"Compteur";
	title.font = [UIFont boldSystemFontOfSize:34];
	title.translatesAutoresizingMaskIntoConstraints = NO;
	self.number = [UILabel new];
	self.number.font = [UIFont monospacedDigitSystemFontOfSize:96 weight:UIFontWeightBold];
	self.number.translatesAutoresizingMaskIntoConstraints = NO;
	UILabel *hint = [UILabel new];
	hint.text = @"Touche l'écran pour ajouter 1.\nLe nombre reste après un redémarrage.";
	hint.numberOfLines = 0;
	hint.textAlignment = NSTextAlignmentCenter;
	hint.textColor = UIColor.secondaryLabelColor;
	hint.translatesAutoresizingMaskIntoConstraints = NO;
	for (UIView *v in @[ title, self.number, hint ]) {
		[self.view addSubview:v];
		[v.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor].active = YES;
	}
	[title.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:40].active = YES;
	[self.number.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor].active = YES;
	[hint.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-40].active = YES;
	[hint.widthAnchor constraintLessThanOrEqualToAnchor:self.view.widthAnchor constant:-40].active = YES;
	[self.view addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap)]];
	[self show];
}
- (void)show {
	self.number.text = [NSString stringWithFormat:@"%ld", (long)[NSUserDefaults.standardUserDefaults integerForKey:@"count"]];
}
- (void)tap {
	NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
	[d setInteger:[d integerForKey:@"count"] + 1 forKey:@"count"];
	[d synchronize];
	[self show];
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
	self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
	self.window.rootViewController = [CounterController new];
	[self.window makeKeyAndVisible];
	return YES;
}
@end

int main(int argc, char *argv[]) {
	@autoreleasepool {
		return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
	}
}
