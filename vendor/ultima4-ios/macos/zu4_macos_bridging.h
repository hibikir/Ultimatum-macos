#ifndef ZU4_MACOS_BRIDGING_H
#define ZU4_MACOS_BRIDGING_H

#include "desktop_journal.h"
#include "desktop_ui.h"
#include "u4_codex.h"

void zu4_macos_return_focus_to_game(void);
void zu4_macos_toggle_sidebar(void);
void zu4_macos_toggle_atlas(void);
void zu4_macos_open_tome(void);
void zu4_macos_toggle_tome(void);
void zu4_macos_open_spellbook(void);
void zu4_macos_toggle_spellbook(void);
int zu4_macos_is_classic_layout(void);
void zu4_macos_toggle_classic_layout(void);

#endif /* ZU4_MACOS_BRIDGING_H */
