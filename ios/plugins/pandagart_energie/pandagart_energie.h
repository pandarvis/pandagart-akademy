// Pandagart Akademy · point d’entrée natif iOS du mode économie d’énergie (Ville v2, lot 5).
// Expose à GDScript le singleton « PandagartEnergie » : is_low_power_mode_enabled() lit
// NSProcessInfo.lowPowerModeEnabled. scripts/ui_motion.gd (power_saving()) l’interroge et la cité
// met alors son ambiance au repos.

#pragma once

#include "core/object/class_db.h"
#include "core/object/object.h"

class PandagartEnergie : public Object {
	GDCLASS(PandagartEnergie, Object);

protected:
	static void _bind_methods();

public:
	bool is_low_power_mode_enabled() const;
	bool is_reduce_motion_enabled() const;
	bool share_photo(const PackedByteArray &p_png) const;
};

void pandagart_energie_init();
void pandagart_energie_deinit();
