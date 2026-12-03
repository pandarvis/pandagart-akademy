// Pandagart Akademy · point d’entrée natif iOS du mode économie d’énergie (Ville v2, lot 5).

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#include "pandagart_energie.h"

#include "core/config/engine.h"

static PandagartEnergie *energie = nullptr;

void PandagartEnergie::_bind_methods() {
	ClassDB::bind_method(D_METHOD("is_low_power_mode_enabled"), &PandagartEnergie::is_low_power_mode_enabled);
	ClassDB::bind_method(D_METHOD("is_reduce_motion_enabled"), &PandagartEnergie::is_reduce_motion_enabled);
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
