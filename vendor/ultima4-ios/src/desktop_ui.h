#ifndef ZU4_DESKTOP_UI_H
#define ZU4_DESKTOP_UI_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum Zu4DesktopUiMode {
    ZU4_UI_MODE_LOADING = 0,
    ZU4_UI_MODE_TITLE_ANIM,
    ZU4_UI_MODE_TITLE_MENU,
    ZU4_UI_MODE_CONFIG_MENU,
    ZU4_UI_MODE_CHOICE_ANY,
    ZU4_UI_MODE_CHOICE_AB,
    ZU4_UI_MODE_CHOICE_MF,
    ZU4_UI_MODE_CHOICE_YN,
    ZU4_UI_MODE_PROMPT_TEXT,
    ZU4_UI_MODE_PROMPT_DIR,
    ZU4_UI_MODE_PROMPT_PLAYER,
    ZU4_UI_MODE_OVERWORLD,
    ZU4_UI_MODE_TOWN,
    ZU4_UI_MODE_DUNGEON,
    ZU4_UI_MODE_COMBAT
} Zu4DesktopUiMode;

typedef struct Zu4DesktopUiSnapshot {
    int mode;
    int hoverClickable;
    int canSave;
    char contextKey;
    char contextLabel[64];
    char choiceALabel[32];
    char choiceBLabel[32];
    char promptHint[160];
    char hoverText[160];
} Zu4DesktopUiSnapshot;

typedef struct Zu4DesktopPartyMember {
    char name[32];
    char className[24];
    char weaponName[32];
    char armorName[32];
    char statusChar;
    int hp;
    int hpMax;
    int mp;
    int xp;
    int level;
    int str;
    int dex;
    int intel;
    int active;
} Zu4DesktopPartyMember;

typedef struct Zu4DesktopGameState {
    int hasGame;
    char locationName[64];
    uint32_t moves;
    int gold;
    int food;
    int torches;
    int gems;
    int keys;
    int sextants;
    int trammelPhase;
    int feluccaPhase;
    char windDirName[16];
    int shipHull;
    int inShip;
    uint8_t runesMask;
    uint8_t stonesMask;
    uint16_t itemsMask;
    uint8_t avatarhoodMask;
    int memberCount;
    Zu4DesktopPartyMember members[8];
    int reagents[8];
    int mixtures[26];
} Zu4DesktopGameState;

/* Mouse handlers in 320x200 game pixel coordinates (-1, -1 when outside canvas). */
void zu4_desktop_handle_mouse_motion(int gx, int gy);
void zu4_desktop_handle_mouse_click(int gx, int gy, int rightButton);

/* Send a keystroke or single-letter command from native UI buttons. */
void zu4_desktop_send_key(int sdlKeycode);
void zu4_desktop_send_char(char ch);

/* Poll/query live UI mode, hover hint, context action, and game state. */
void zu4_desktop_ui_tick(void);
void zu4_desktop_get_ui_snapshot(Zu4DesktopUiSnapshot *out);
void zu4_desktop_get_game_state(Zu4DesktopGameState *out);

typedef struct Zu4DesktopLandmark {
    char name[32];
    char subtitle[32];
    int kind; /* 0 = Castle/Keep, 1 = Virtue Town, 2 = Village, 3 = Dungeon */
    int x;
    int y;
} Zu4DesktopLandmark;

typedef struct Zu4DesktopAtlasState {
    int hasWorld;
    int hasSextant;
    int positionKnown;
    int mapWidth;
    int mapHeight;
    int playerX;
    int playerY;
    int inSubmap;
    int trammelPhase;
    int feluccaPhase;
    int moongateX[8];
    int moongateY[8];
    char nearestLandmark[64];
    char nearestSummary[96];
    int landmarkCount;
    Zu4DesktopLandmark landmarks[24];
} Zu4DesktopAtlasState;

typedef struct Zu4DesktopSpellInfo {
    int index;
    char letter;
    char name[24];
    int mp;
    uint8_t reagentsMask;
    char contextLabel[24];
    char summary[96];
    int mixedCount;
    int canMixNow;
    int maxMixCount;
    int slotCount;
} Zu4DesktopSpellInfo;

/* Returns non-zero when the 11x11 world/dungeon/combat/gem viewport (176x176)
 * can be cropped cleanly without hiding menus, intro screens, or stats pickers. */
int zu4_desktop_should_crop_world(void);

/* Render the 256x256 cloth-map world terrain into RGBA8888 (256*256*4 bytes). */
int zu4_desktop_world_map_rgba(uint8_t *rgbaOut, int maxBytes);
void zu4_desktop_get_atlas_state(Zu4DesktopAtlasState *out);
int zu4_desktop_get_spell_info(int index, Zu4DesktopSpellInfo *out);
int zu4_desktop_can_mix_now(void);
int zu4_desktop_mix_spell(int spellIndex, int count);
/* Returns 1 on success (unlocks recipe), 0 on fizzle (consumes reagents & notes failure), -1 if unavailable. */
int zu4_desktop_experiment_spell(int spellIndex, uint8_t reagentMask);

const char *zu4_desktop_reagent_name(int index);
const char *zu4_desktop_spell_name(int index);
const char *zu4_desktop_virtue_name(int index);
const char *zu4_desktop_stone_name(int index);

#ifdef __cplusplus
}
#endif

#endif /* ZU4_DESKTOP_UI_H */
