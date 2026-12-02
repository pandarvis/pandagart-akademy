// Pandagart Akademy · point d’entrée natif iOS du mode économie d’énergie (Ville v2, lot 5).

#import <Foundation/Foundation.h>

#include "pandagart_energie.h"

#include "core/config/engine.h"

static PandagartEnergie *energie = nullptr;

void PandagartEnergie::_bind_methods() {
	ClassDB::bind_method(D_METHOD("is_low_power_mode_enabled"), &PandagartEnergie::is_low_power_mode_enabled);
}

// Lu à chaque image par la cité : la propriété est mise à jour par iOS, sans notification à suivre.
bool PandagartEnergie::is_low_power_mode_enabled() const {
	return [[NSProcessInfo processInfo] isLowPowerModeEnabled];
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
