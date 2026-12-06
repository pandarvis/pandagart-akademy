// Pandagart Akademy · notifications locales iOS (« Le Camp de bûcherons est terminé »), même jeu fermé.
//
// AUCUN en-tête Godot : ce fichier se compile seul avec le SDK iOS (xcrun clang, voir
// tools/macos/plugins-ios.sh). Le jeu (scripts/notifications.gd) écrit Documents/notifications.json
// (user:// = Documents sur iOS) ; ce plugin le lit :
//   - à l’entrée en arrière-plan : remplace les notifications programmées par celles du fichier ;
//   - au retour au premier plan : retire les notifications déjà passées et, si le jeu a écrit
//     "demander_autorisation": true, demande l’autorisation à iOS (une seule fois : iOS mémorise la réponse).
// Compte Apple gratuit : pas de push APNs, uniquement des UNNotificationRequest locales.
//
// L’export iOS de Godot appelle pandagart_notifications_init() / deinit() (fonctions C++, pas extern "C"),
// déclarées dans pandagart_notifications.gdip.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>

static NSString *const kFileName = @"notifications.json";
static NSString *const kPrefix = @"pandagart.";
static const NSUInteger kMaximum = 6;

static NSMutableArray *observers = nil;
static BOOL launch_handled = NO;

static NSString *notifications_path(void) {
	NSURL *documents = [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory
															  inDomains:NSUserDomainMask] firstObject];
	return [documents.path stringByAppendingPathComponent:kFileName];
}

static NSDictionary *read_document(void) {
	NSData *data = [NSData dataWithContentsOfFile:notifications_path()];
	if (data == nil) {
		return nil;
	}
	id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
	return [parsed isKindOfClass:[NSDictionary class]] ? parsed : nil;
}

static BOOL flag(NSDictionary *document, NSString *key) {
	id value = document[key];
	return [value isKindOfClass:[NSNumber class]] && [value boolValue];
}

static BOOL authorized(UNNotificationSettings *settings) {
	if (settings.authorizationStatus == UNAuthorizationStatusAuthorized) {
		return YES;
	}
	if (@available(iOS 12.0, *)) {
		return settings.authorizationStatus == UNAuthorizationStatusProvisional;
	}
	return NO;
}

// Identifiants des requêtes de Pandagart parmi celles de l’app.
static NSArray<NSString *> *own_identifiers(NSArray *requests, BOOL only_past) {
	NSMutableArray<NSString *> *identifiers = [NSMutableArray array];
	NSDate *now = [NSDate date];
	for (id item in requests) {
		UNNotificationRequest *request = [item isKindOfClass:[UNNotification class]] ? [item request] : item;
		if (![request.identifier hasPrefix:kPrefix]) {
			continue;
		}
		if (only_past) {
			NSDate *next = nil;
			if ([request.trigger isKindOfClass:[UNTimeIntervalNotificationTrigger class]]) {
				next = [(UNTimeIntervalNotificationTrigger *)request.trigger nextTriggerDate];
			} else if ([request.trigger isKindOfClass:[UNCalendarNotificationTrigger class]]) {
				next = [(UNCalendarNotificationTrigger *)request.trigger nextTriggerDate];
			}
			if (next != nil && [next compare:now] == NSOrderedDescending) {
				continue;
			}
		}
		[identifiers addObject:request.identifier];
	}
	return identifiers;
}

static UNNotificationRequest *make_request(NSDictionary *item, NSTimeInterval now) {
	if (![item isKindOfClass:[NSDictionary class]]) {
		return nil;
	}
	NSString *identifier = item[@"id"];
	NSString *title = item[@"titre"];
	NSString *body = item[@"texte"];
	NSNumber *date = item[@"date"];
	if (![identifier isKindOfClass:[NSString class]] || ![identifier hasPrefix:kPrefix]
			|| ![title isKindOfClass:[NSString class]] || ![body isKindOfClass:[NSString class]]
			|| ![date isKindOfClass:[NSNumber class]]) {
		return nil;
	}
	NSTimeInterval delay = date.doubleValue - now;
	if (delay < 1.0) {
		return nil;
	}
	UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
	content.title = title;
	content.body = body;
	content.sound = [UNNotificationSound defaultSound];
	content.threadIdentifier = @"pandagart";
	UNTimeIntervalNotificationTrigger *trigger = [UNTimeIntervalNotificationTrigger triggerWithTimeInterval:delay
																									repeats:NO];
	return [UNNotificationRequest requestWithIdentifier:identifier content:content trigger:trigger];
}

// Arrière-plan : remplacer les notifications de Pandagart par celles du fichier.
static void schedule_from_file(void) {
	UIApplication *application = [UIApplication sharedApplication];
	__block UIBackgroundTaskIdentifier task = UIBackgroundTaskInvalid;
	void (^finish)(void) = ^{
		void (^end)(void) = ^{
			if (task != UIBackgroundTaskInvalid) {
				[application endBackgroundTask:task];
				task = UIBackgroundTaskInvalid;
			}
		};
		if ([NSThread isMainThread]) {
			end();
		} else {
			dispatch_async(dispatch_get_main_queue(), end);
		}
	};
	task = [application beginBackgroundTaskWithName:@"PandagartNotifications" expirationHandler:finish];
	NSDictionary *document = read_document();
	UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
	[center getPendingNotificationRequestsWithCompletionHandler:^(NSArray<UNNotificationRequest *> *pending) {
		NSArray<NSString *> *previous = own_identifiers(pending, NO);
		if (previous.count > 0) {
			[center removePendingNotificationRequestsWithIdentifiers:previous];
		}
		NSArray *items = document[@"notifications"];
		if (document == nil || !flag(document, @"actives") || ![items isKindOfClass:[NSArray class]] || items.count == 0) {
			finish();
			return;
		}
		[center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
			if (authorized(settings)) {
				NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
				NSUInteger added = 0;
				for (id item in items) {
					if (added >= kMaximum) {
						break;
					}
					UNNotificationRequest *request = make_request(item, now);
					if (request != nil) {
						[center addNotificationRequest:request withCompletionHandler:nil];
						added++;
					}
				}
			}
			finish();
		}];
	}];
}

// Premier plan : retirer les notifications passées, demander l’autorisation si le jeu l’a posée.
static void return_to_foreground(void) {
	UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
	[center getDeliveredNotificationsWithCompletionHandler:^(NSArray<UNNotification *> *delivered) {
		NSArray<NSString *> *past = own_identifiers(delivered, NO);
		if (past.count > 0) {
			[center removeDeliveredNotificationsWithIdentifiers:past];
		}
	}];
	[center getPendingNotificationRequestsWithCompletionHandler:^(NSArray<UNNotificationRequest *> *pending) {
		NSArray<NSString *> *past = own_identifiers(pending, YES);
		if (past.count > 0) {
			[center removePendingNotificationRequestsWithIdentifiers:past];
		}
	}];
	NSDictionary *document = read_document();
	if (!flag(document, @"actives") || !flag(document, @"demander_autorisation")) {
		return;
	}
	[center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
		if (settings.authorizationStatus != UNAuthorizationStatusNotDetermined) {
			return;
		}
		dispatch_async(dispatch_get_main_queue(), ^{
			[center requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound)
								  completionHandler:^(BOOL granted, NSError *error) {
				NSLog(@"Pandagart · notifications %@.", granted ? @"autorisées" : @"refusées");
			}];
		});
	}];
}

void pandagart_notifications_init() {
	if (observers != nil) {
		return;
	}
	observers = [NSMutableArray array];
	NSNotificationCenter *notifications = [NSNotificationCenter defaultCenter];
	NSOperationQueue *main = [NSOperationQueue mainQueue];
	[observers addObject:[notifications addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil
													 queue:main usingBlock:^(NSNotification *note) {
		// Laisser Godot écrire le fichier (NOTIFICATION_APPLICATION_PAUSED) avant de le lire.
		dispatch_async(dispatch_get_main_queue(), ^{
			schedule_from_file();
		});
	}]];
	[observers addObject:[notifications addObserverForName:UIApplicationWillEnterForegroundNotification object:nil
													 queue:main usingBlock:^(NSNotification *note) {
		return_to_foreground();
	}]];
	// Lancement à froid : pas de WillEnterForeground ; le premier passage à l’état actif en tient lieu.
	[observers addObject:[notifications addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
													 queue:main usingBlock:^(NSNotification *note) {
		if (!launch_handled) {
			launch_handled = YES;
			return_to_foreground();
		}
	}]];
}

void pandagart_notifications_deinit() {
	if (observers == nil) {
		return;
	}
	for (id observer in observers) {
		[[NSNotificationCenter defaultCenter] removeObserver:observer];
	}
	observers = nil;
}
