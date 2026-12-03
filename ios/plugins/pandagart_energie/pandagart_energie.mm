// Pandagart Akademy · état de l’appareil iOS pour la cité (Ville v2, lot 5) : mode économie d’énergie et
// « Réduire les animations ».
//
// AUCUN en-tête Godot : ce fichier se compile seul avec le SDK iOS (xcrun clang, voir
// tools/macos/plugins-ios.sh). Il écrit Documents/appareil-ios.json (user://appareil-ios.json côté jeu) :
//   {"economie_energie": true|false, "reduire_animations": true|false}
// au lancement, au retour au premier plan et à chaque changement signalé par iOS. scripts/ui_motion.gd
// (power_saving(), system_preference()) le relit au plus une fois par seconde.
//
// L’export iOS de Godot appelle pandagart_energie_init() / deinit() (fonctions C++, pas extern "C"),
// déclarées dans pandagart_energie.gdip.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

static NSString *const kFileName = @"appareil-ios.json";

static NSMutableArray *observers = nil;

static void write_state(void) {
	NSDictionary *state = @{
		@"economie_energie": @([[NSProcessInfo processInfo] isLowPowerModeEnabled]),
		@"reduire_animations": @(UIAccessibilityIsReduceMotionEnabled()),
	};
	NSData *data = [NSJSONSerialization dataWithJSONObject:state options:0 error:nil];
	NSURL *documents = [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory
															  inDomains:NSUserDomainMask] firstObject];
	if (data != nil && documents != nil) {
		[data writeToURL:[documents URLByAppendingPathComponent:kFileName] atomically:YES];
	}
}

void pandagart_energie_init() {
	if (observers != nil) {
		return;
	}
	observers = [NSMutableArray array];
	NSNotificationCenter *notifications = [NSNotificationCenter defaultCenter];
	NSOperationQueue *main = [NSOperationQueue mainQueue];
	for (NSString *name in @[NSProcessInfoPowerStateDidChangeNotification,
			UIAccessibilityReduceMotionStatusDidChangeNotification, UIApplicationWillEnterForegroundNotification]) {
		[observers addObject:[notifications addObserverForName:name object:nil queue:main
													 usingBlock:^(NSNotification *note) {
			write_state();
		}]];
	}
	write_state();
}

void pandagart_energie_deinit() {
	if (observers == nil) {
		return;
	}
	for (id observer in observers) {
		[[NSNotificationCenter defaultCenter] removeObserver:observer];
	}
	observers = nil;
}
