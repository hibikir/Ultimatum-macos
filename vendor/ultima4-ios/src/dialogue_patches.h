#ifndef ZU4_DIALOGUE_PATCHES_H
#define ZU4_DIALOGUE_PATCHES_H

#include <string>

struct Dialogue;

/**
 * Non-destructive, in-memory dialogue overlay applied after loading vanilla
 * Ultima IV .TLK records. Preserves all original quest clues, triggers, and
 * humility checks while lifting the 1985 two-keyword floppy-disk constraint.
 */
void zu4_apply_city_dialogue_patches(const std::string &cityName, Dialogue *dlg);

bool zu4_dialogue_patches_enabled(void);
void zu4_set_dialogue_patches_enabled(bool enabled);

#endif /* ZU4_DIALOGUE_PATCHES_H */
