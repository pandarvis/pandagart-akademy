// Pandagart Akademy · point d’entrée natif iOS du mode économie d’énergie (Ville v2, lot 5).

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#include "pandagart_energie.h"

#include "core/config/engine.h"

static PandagartEnergie *energie = nullptr;

void PandagartEnergie::_bind_methods() {
	ClassDB::bind_method(D_METHOD("is_low_power_mode_enabled"), &PandagartEnergie::is_low_power_mode_enabled);
	ClassDB::bind_method(D_METHOD("is_reduce_motion_enabled"), &PandagartEnergie::is_reduce_motion_enabled);
	ClassDB::bind_method(D_METHOD("share_photo", "png"), &PandagartEnergie::share_photo);
}

// Lu à chaque image par la cité : la propriété est mise à jour par iOS, sans notification à suivre.
bool PandagartEnergie::is_low_power_mode_enabled() const {
	return [[NSProcessInfo processInfo] isLowPowerModeEnabled];
}

// Réglages → Accessibilité → Mouvement → Réduire les animations. Le pilote iOS de Godot 4.7 renvoie -1
// (préférence inconnue) ; scripts/ui_motion.gd (system_preference()) lit alors ce point d’entrée.
bool PandagartEnergie::is_reduce_motion_enabled() const {
	return UIAccessibilityIsReduceMotionEnabled();
}

bool PandagartEnergie::share_photo(const PackedByteArray &p_png) const {
	if (![NSThread isMainThread] || p_png.is_empty()) {
		return false;
	}
	UIViewController *presenter = nil;
	for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
		if (scene.activationState != UISceneActivationStateForegroundActive ||
				![scene isKindOfClass:UIWindowScene.class]) {
			continue;
		}
		for (UIWindow *window in ((UIWindowScene *)scene).windows) {
			if (window.isKeyWindow) {
				presenter = window.rootViewController;
				break;
			}
		}
		if (presenter) {
			break;
		}
	}
	if (!presenter) {
		id<UIApplicationDelegate> delegate = UIApplication.sharedApplication.delegate;
		if ([delegate respondsToSelector:@selector(window)]) {
			presenter = delegate.window.rootViewController;
		}
	}
	while (presenter.presentedViewController) {
		presenter = presenter.presentedViewController;
	}
	if (!presenter.view.window || presenter.isBeingDismissed) {
		return false;
	}
	NSString *filename = [NSString stringWithFormat:@"Pandagart-%@.png", NSUUID.UUID.UUIDString];
	NSURL *file = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:filename]];
	NSData *data = [NSData dataWithBytes:p_png.ptr() length:(NSUInteger)p_png.size()];
	if (![data writeToURL:file options:NSDataWritingAtomic error:nullptr]) {
		return false;
	}
	UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
	sheet.excludedActivityTypes = @[ UIActivityTypeSaveToCameraRoll ];
	sheet.popoverPresentationController.sourceView = presenter.view;
	sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(presenter.view.bounds), CGRectGetMaxY(presenter.view.bounds) - 48, 1, 1);
	sheet.completionWithItemsHandler = ^(UIActivityType activity, BOOL completed, NSArray *items, NSError *error) {
		[[NSFileManager defaultManager] removeItemAtURL:file error:nullptr];
	};
	[presenter presentViewController:sheet animated:YES completion:nil];
	return true;
}

void pandagart_energie_init() {
	energie = memnew(PandagartEnergie);
	Engine::get_singleton()->add_singleton(Engine::Singleton("PandagartEnergie", energie));
}

void pandagart_energie_deinit() {
	if (energie) {
		memdelete(energie);
		energie = nullptr;
	}
}
