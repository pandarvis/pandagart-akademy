// Pandagart Akademy · feuille de partage iOS du mode photo de la cité (Messages, AirDrop, Enregistrer
// l’image dans Photos…).
//
// AUCUN en-tête Godot : ce fichier se compile seul avec le SDK iOS (xcrun clang, voir
// tools/macos/plugins-ios.sh). Il dialogue avec le jeu (scripts/photo_share.gd) par fichiers, dans
// Documents/partage/ (user://partage/ côté jeu) :
//   - pret.json, écrit ici à chaque lancement : le jeu sait que le plugin est dans l’app ;
//   - le jeu écrit la photo (PNG) puis demande.json : {"format": 1, "identifiant": "photo-…", "chemin": "Pandagart-….png"}
//     (« chemin » : nom du fichier dans Documents/partage/) ;
//   - un minuteur léger sur le fil principal voit la demande, la supprime (accusé de réception), présente
//     UIActivityViewController depuis le contrôleur au premier plan, puis, quand la feuille se ferme, écrit
//     partage-resultat.json : {"identifiant": "photo-…", "etat": "termine" | "annule" | "erreur", "activite": "…"}
//     et supprime la photo.
// Enregistrer l’image dans Photos exige NSPhotoLibraryAddUsageDescription (préréglage iOS de export_presets.cfg).
//
// L’export iOS de Godot appelle pandagart_partage_init() / deinit() (fonctions C++, pas extern "C"),
// déclarées dans pandagart_partage.gdip.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

static NSString *const kFolder = @"partage";
static NSString *const kRequest = @"demande.json";
static NSString *const kResult = @"partage-resultat.json";
static NSString *const kMarker = @"pret.json";
static const NSTimeInterval kInterval = 0.3;
// Messages ou AirDrop peuvent encore lire le fichier juste après la fermeture de la feuille.
static const int64_t kRemoveDelay = 3;

static NSTimer *watch_timer = nil;
static BOOL presenting = NO;

static NSString *share_folder(void) {
	NSURL *documents = [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory
															  inDomains:NSUserDomainMask] firstObject];
	return [documents.path stringByAppendingPathComponent:kFolder];
}

static void write_json(NSString *name, NSDictionary *object) {
	NSString *folder = share_folder();
	[[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
	NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
	if (data != nil) {
		[data writeToFile:[folder stringByAppendingPathComponent:name] atomically:YES];
	}
}

static void write_result(NSString *identifier, NSString *state, NSString *activity) {
	NSMutableDictionary *result = [NSMutableDictionary dictionary];
	result[@"format"] = @1;
	result[@"identifiant"] = identifier ?: @"";
	result[@"etat"] = state;
	if (activity.length > 0) {
		result[@"activite"] = activity;
	}
	write_json(kResult, result);
}

static void remove_later(NSString *path) {
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, kRemoveDelay * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
		[[NSFileManager defaultManager] removeItemAtPath:path error:nil];
	});
}

static UIWindow *front_window(void) {
	UIApplication *application = [UIApplication sharedApplication];
	UIWindow *fallback = nil;
	for (UIScene *scene in application.connectedScenes) {
		if (![scene isKindOfClass:[UIWindowScene class]] || scene.activationState != UISceneActivationStateForegroundActive) {
			continue;
		}
		for (UIWindow *window in ((UIWindowScene *)scene).windows) {
			if (window.isKeyWindow) {
				return window;
			}
			if (fallback == nil && !window.hidden && window.rootViewController != nil) {
				fallback = window;
			}
		}
	}
	if (fallback != nil) {
		return fallback;
	}
	id<UIApplicationDelegate> delegate = application.delegate;
	if ([delegate respondsToSelector:@selector(window)]) {
		return delegate.window;
	}
	return nil;
}

// Contrôleur au premier plan : la racine de la fenêtre clé, puis ce qu’elle présente.
static UIViewController *front_controller(void) {
	UIViewController *controller = front_window().rootViewController;
	while (controller.presentedViewController != nil && !controller.presentedViewController.isBeingDismissed) {
		controller = controller.presentedViewController;
	}
	return controller;
}

static void check_request(void) {
	if (presenting) {
		return;
	}
	NSFileManager *files = [NSFileManager defaultManager];
	NSString *folder = share_folder();
	NSString *request_path = [folder stringByAppendingPathComponent:kRequest];
	if (![files fileExistsAtPath:request_path]) {
		return;
	}
	NSData *data = [NSData dataWithContentsOfFile:request_path];
	// Accusé de réception : le jeu sait que la demande est prise.
	[files removeItemAtPath:request_path error:nil];
	id parsed = data != nil ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
	NSDictionary *request = [parsed isKindOfClass:[NSDictionary class]] ? parsed : nil;
	NSString *identifier = [request[@"identifiant"] isKindOfClass:[NSString class]] ? request[@"identifiant"] : @"";
	NSString *name = [request[@"chemin"] isKindOfClass:[NSString class]] ? [request[@"chemin"] lastPathComponent] : @"";
	NSString *image_path = name.length > 0 ? [folder stringByAppendingPathComponent:name] : nil;
	if (identifier.length == 0 || image_path == nil || ![[name.pathExtension lowercaseString] isEqualToString:@"png"]
			|| ![files fileExistsAtPath:image_path]) {
		NSLog(@"Pandagart · demande de partage illisible.");
		write_result(identifier, @"erreur", nil);
		if (image_path != nil) {
			[files removeItemAtPath:image_path error:nil];
		}
		return;
	}
	UIViewController *front = front_controller();
	if (front == nil || front.view.window == nil) {
		NSLog(@"Pandagart · aucun contrôleur au premier plan pour partager la photo.");
		write_result(identifier, @"erreur", nil);
		[files removeItemAtPath:image_path error:nil];
		return;
	}
	NSURL *image_url = [NSURL fileURLWithPath:image_path];
	UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:@[image_url]
																		applicationActivities:nil];
	sheet.excludedActivityTypes = @[UIActivityTypeAssignToContact, UIActivityTypeAddToReadingList];
	UIPopoverPresentationController *popover = sheet.popoverPresentationController;
	if (popover != nil) {
		CGRect bounds = front.view.bounds;
		popover.sourceView = front.view;
		popover.sourceRect = CGRectMake(CGRectGetMidX(bounds), CGRectGetMaxY(bounds) - 1.0, 1.0, 1.0);
		popover.permittedArrowDirections = UIPopoverArrowDirectionDown;
	}
	sheet.completionWithItemsHandler = ^(UIActivityType activity, BOOL completed, NSArray *returned, NSError *error) {
		presenting = NO;
		NSString *state = completed ? @"termine" : (error != nil ? @"erreur" : @"annule");
		if (error != nil) {
			NSLog(@"Pandagart · partage de la photo en échec : %@", error.localizedDescription);
		}
		write_result(identifier, state, activity);
		remove_later(image_path);
	};
	presenting = YES;
	[front presentViewController:sheet animated:YES completion:nil];
}

static void start_watch(void) {
	if (watch_timer != nil) {
		return;
	}
	NSFileManager *files = [NSFileManager defaultManager];
	NSString *folder = share_folder();
	// Une demande d’un lancement précédent ne doit pas ouvrir la feuille d’elle-même.
	[files removeItemAtPath:[folder stringByAppendingPathComponent:kRequest] error:nil];
	write_json(kMarker, @{@"format": @1, @"plugin": @"PandagartPartage"});
	watch_timer = [NSTimer timerWithTimeInterval:kInterval repeats:YES block:^(NSTimer *timer) {
		check_request();
	}];
	watch_timer.tolerance = 0.1;
	[[NSRunLoop mainRunLoop] addTimer:watch_timer forMode:NSRunLoopCommonModes];
}

void pandagart_partage_init() {
	if ([NSThread isMainThread]) {
		start_watch();
	} else {
		dispatch_async(dispatch_get_main_queue(), ^{
			start_watch();
		});
	}
}

void pandagart_partage_deinit() {
	void (^stop)(void) = ^{
		[watch_timer invalidate];
		watch_timer = nil;
		presenting = NO;
	};
	if ([NSThread isMainThread]) {
		stop();
	} else {
		dispatch_async(dispatch_get_main_queue(), stop);
	}
}
