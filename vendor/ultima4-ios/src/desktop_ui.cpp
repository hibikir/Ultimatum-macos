/*
 * desktop_ui.cpp
 * Portable desktop mouse interaction, hover inspection, contextual command
 * detection, and live game-state snapshots for native desktop UI hosts.
 */

#include "desktop_ui.h"

#include <SDL.h>
#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

#include "armor.h"
#include "city.h"
#include "combat.h"
#include "context.h"
#include "creature.h"
#include "direction.h"
#include "dungeon.h"
#include "event.h"
#include "game.h"
#include "intro.h"
#include "location.h"
#include "map.h"
#include "mapmgr.h"
#include "menu.h"
#include "menuitem.h"
#include "names.h"
#include "object.h"
#include "person.h"
#include "player.h"
#include "portal.h"
#include "savegame.h"
#include "spell.h"
#include "stats.h"
#include "textview.h"
#include "tile.h"
#include "weapon.h"

#ifdef ZU4_MACOS
#include "macos_host.h"
#endif

namespace {

struct IntroMenuRow {
    int yMin;
    int yMax;
    char key;
    const char *hover;
};

static const IntroMenuRow kIntroMenuRows[] = {
    { 144, 152, 'r', "Return to the animated view (R)" },
    { 152, 160, 'j', "Journey Onward — continue saved game (J)" },
    { 160, 168, 'i', "Initiate New Game (I)" },
    { 168, 176, 'c', "Configure video, audio & enhancements (C)" },
    { 176, 184, 'a', "About Ultimatum / zu4 (A)" }
};

// Exact pixel bounds of the Gypsy virtue cards from conf/graphics.xml:
// Card A: (12, 12, 90x124), Card B: (218, 12, 90x124)
static bool inGypsyCardA(int gx, int gy) {
    return gx >= 12 && gx < 102 && gy >= 12 && gy < 136;
}

static bool inGypsyCardB(int gx, int gy) {
    return gx >= 218 && gx < 308 && gy >= 12 && gy < 136;
}

static std::string gypsyVirtueLabel(bool isCardB) {
    if (!intro) return isCardB ? "Card B" : "Card A";
    int v = isCardB ? intro->getQuestionVirtueB() : intro->getQuestionVirtueA();
    if (v >= 0 && v < VIRT_MAX) {
        const char *name = getVirtueName((Virtue)v);
        if (name && name[0]) return name;
    }
    return isCardB ? "Card B" : "Card A";
}

std::string g_hoverText;
int g_hoverClickable = 0;
uint64_t g_lastStateHash = 0;
int g_lastGx = -1;
int g_lastGy = -1;

void pushSdlKey(SDL_Keycode sym) {
    SDL_Event ev;
    SDL_zero(ev);
    ev.type = SDL_KEYDOWN;
    ev.key.state = SDL_PRESSED;
    ev.key.keysym.sym = sym;
    ev.key.keysym.scancode = SDL_GetScancodeFromKey(sym);
    SDL_PushEvent(&ev);

    ev.type = SDL_KEYUP;
    ev.key.state = SDL_RELEASED;
    SDL_PushEvent(&ev);
}

void pushDirKey(int dx, int dy) {
    if (std::abs(dx) >= std::abs(dy)) {
        pushSdlKey(dx < 0 ? SDLK_LEFT : SDLK_RIGHT);
    } else {
        pushSdlKey(dy < 0 ? SDLK_UP : SDLK_DOWN);
    }
}

std::string prettifyTileName(const std::string &raw) {
    if (raw.empty()) return "";
    std::string out;
    bool capNext = true;
    for (unsigned char ch : raw) {
        if (ch == '_' || ch == '-') {
            out += ' ';
            capNext = true;
        } else if (capNext) {
            out += (char)std::toupper(ch);
            capNext = false;
        } else {
            out += (char)ch;
        }
    }
    return out;
}

std::string stripControlChars(const std::string &raw) {
    std::string out;
    for (unsigned char ch : raw) {
        if (ch >= 32 && ch < 127) out += (char)ch;
    }
    while (!out.empty() && out.front() == ' ') out.erase(out.begin());
    while (!out.empty() && out.back() == ' ') out.pop_back();
    return out;
}

void notifyUiChanged() {
#ifdef ZU4_MACOS
    zu4_macos_ui_notify_changed();
#endif
}

MenuItem *hitTestMenuController(MenuController *mc, int gx, int gy) {
    if (!mc || !mc->getMenu() || !mc->getView()) return nullptr;
    Menu *menu = mc->getMenu();
    TextView *view = mc->getView();
    const int baseX = view->getX();
    const int baseY = view->getY();
    for (auto it = menu->begin(); it != menu->end(); ++it) {
        MenuItem *item = *it;
        if (!item || !item->isVisible()) continue;
        int iy = baseY + item->getY() * CHAR_HEIGHT;
        int ix = baseX + item->getX() * CHAR_WIDTH;
        if (gy >= iy && gy < iy + CHAR_HEIGHT && gx >= ix - 16 && gx < baseX + view->getWidth() * CHAR_WIDTH) {
            return item;
        }
    }
    return nullptr;
}

bool computeContextAction(char *outKey, char *outLabel, size_t cap) {
    outKey[0] = '\0';
    outLabel[0] = '\0';
    if (!c || !c->location || !c->location->map) return false;
    Map *map = c->location->map;
    const Coords &pos = c->location->coords;

    if (const Portal *p = map->portalAt(pos, ACTION_ENTER)) {
        Map *dest = mapMgr ? mapMgr->get(p->destid) : nullptr;
        *outKey = 'e';
        if (dest && !dest->getName().empty()) {
            snprintf(outLabel, cap, "Enter %s", dest->getName().c_str());
        } else {
            snprintf(outLabel, cap, "Enter");
        }
        return true;
    }
    if (map->portalAt(pos, ACTION_KLIMB)) {
        *outKey = 'k';
        snprintf(outLabel, cap, "Climb Up");
        return true;
    }
    if (map->portalAt(pos, ACTION_DESCEND)) {
        *outKey = 'd';
        snprintf(outLabel, cap, "Descend");
        return true;
    }

    if (c->location->context & CTX_DUNGEON) {
        Dungeon *dng = dynamic_cast<Dungeon *>(map);
        if (dng) {
            DungeonToken tok = dng->currentToken();
            if (tok == DUNGEON_LADDER_UP) {
                *outKey = 'k';
                snprintf(outLabel, cap, "Climb Up");
                return true;
            }
            if (tok == DUNGEON_LADDER_DOWN) {
                *outKey = 'd';
                snprintf(outLabel, cap, "Descend");
                return true;
            }
            if (tok == DUNGEON_LADDER_UPDOWN) {
                *outKey = 'k';
                snprintf(outLabel, cap, "Climb / Descend");
                return true;
            }
        }
    }

    const Tile *tile = map->tileTypeAt(pos, WITH_GROUND_OBJECTS);
    if (tile) {
        if (tile->isChest()) {
            *outKey = 'g';
            snprintf(outLabel, cap, "Get Chest");
            return true;
        }
        if (c->transportContext == TRANSPORT_FOOT) {
            if (tile->isShip()) {
                *outKey = 'b';
                snprintf(outLabel, cap, "Board Ship");
                return true;
            }
            if (tile->isHorse()) {
                *outKey = 'b';
                snprintf(outLabel, cap, "Board Horse");
                return true;
            }
            if (tile->isBalloon()) {
                *outKey = 'b';
                snprintf(outLabel, cap, "Board Balloon");
                return true;
            }
        }
    }

    if (c->transportContext != TRANSPORT_FOOT) {
        *outKey = 'x';
        snprintf(outLabel, cap, "X-it Transport");
        return true;
    }
    return false;
}

int detectUiMode(std::string *promptHintOut) {
    if (!eventHandler) return ZU4_UI_MODE_LOADING;
    Controller *ctrl = eventHandler->getController();
    if (!ctrl) return ZU4_UI_MODE_LOADING;

    if (auto *ic = dynamic_cast<IntroController *>(ctrl)) {
        int m = ic->getIntroMode();
        if (m == 2) {
            if (promptHintOut) *promptHintOut = "Click an option or press its highlighted letter (J, I, C, R, A)";
            return ZU4_UI_MODE_TITLE_MENU;
        }
        if (promptHintOut) *promptHintOut = "Click anywhere or press Space to open the Main Menu";
        return ZU4_UI_MODE_TITLE_ANIM;
    }
    if (dynamic_cast<MenuController *>(ctrl)) {
        if (promptHintOut) *promptHintOut = "Click any option to toggle, or use Arrow Keys + Enter · Space/Esc to go back";
        return ZU4_UI_MODE_CONFIG_MENU;
    }
    if (auto *rc = dynamic_cast<ReadChoiceController *>(ctrl)) {
        const std::string &choices = rc->getChoices();
        if (choices == "ab" || choices == "AB") {
            if (promptHintOut) {
                *promptHintOut = "Choose " + gypsyVirtueLabel(false) + " (A) or " + gypsyVirtueLabel(true) + " (B)";
            }
            return ZU4_UI_MODE_CHOICE_AB;
        }
        if (choices == "mf" || choices == "MF") {
            if (promptHintOut) *promptHintOut = "Choose Male (M) or Female (F)";
            return ZU4_UI_MODE_CHOICE_MF;
        }
        if (choices == "yn" || choices == "YN") {
            if (promptHintOut) *promptHintOut = "Answer Yes (Y) or No (N)";
            return ZU4_UI_MODE_CHOICE_YN;
        }
        if (promptHintOut) *promptHintOut = "Click anywhere or press Space to continue";
        return ZU4_UI_MODE_CHOICE_ANY;
    }
    if (dynamic_cast<ReadDirController *>(ctrl)) {
        if (promptHintOut) *promptHintOut = "Choose a direction: click a tile or press an Arrow Key (Esc to cancel)";
        return ZU4_UI_MODE_PROMPT_DIR;
    }
    if (dynamic_cast<ReadPlayerController *>(ctrl)) {
        if (promptHintOut) *promptHintOut = "Choose a party member: click their name or press 1–8 (Esc to cancel)";
        return ZU4_UI_MODE_PROMPT_PLAYER;
    }
    if (dynamic_cast<ReadStringController *>(ctrl) || dynamic_cast<ReadIntController *>(ctrl)) {
        if (promptHintOut) *promptHintOut = "Type your response and press Enter (or click a known topic in the Journal)";
        return ZU4_UI_MODE_PROMPT_TEXT;
    }
    if (ctrl->isCombatController()) {
        if (promptHintOut) *promptHintOut = "Combat: click an adjacent foe to attack, click to move, or use the command bar";
        return ZU4_UI_MODE_COMBAT;
    }
    if (c && c->location) {
        if (c->location->context & CTX_DUNGEON) {
            if (promptHintOut) *promptHintOut = "Dungeon: Arrow keys or click to move · I Ignite Torch · S Search · K/D Ladders";
            return ZU4_UI_MODE_DUNGEON;
        }
        if (c->location->context & (CTX_CITY | CTX_SHRINE)) {
            if (promptHintOut) *promptHintOut = "Click adjacent townsfolk to talk, doors to open, or tiles to walk";
            return ZU4_UI_MODE_TOWN;
        }
        if (promptHintOut) *promptHintOut = "Britannia: Arrow keys or click to travel · E Enter · Q Save & Quit";
        return ZU4_UI_MODE_OVERWORLD;
    }
    return ZU4_UI_MODE_LOADING;
}

bool resolveViewportTile(int gx, int gy, int *outDx, int *outDy, Coords *outCoords) {
    if (gx < 8 || gx >= 184 || gy < 8 || gy >= 184) return false;
    if (!c || !c->location || !c->location->map) return false;
    int tx = (gx - 8) / 16;
    int ty = (gy - 8) / 16;
    int dx = tx - 5;
    int dy = ty - 5;
    Coords target = c->location->coords;
    Map *map = c->location->map;
    if (map->border_behavior == Map::BORDER_WRAP) {
        movexy(&target, dx, dy, map);
    } else {
        target.x += dx;
        target.y += dy;
        if (MAP_IS_OOB(map, target)) return false;
    }
    if (outDx) *outDx = dx;
    if (outDy) *outDy = dy;
    if (outCoords) *outCoords = target;
    return true;
}

void describeGameplayHover(int gx, int gy, std::string &textOut, int &clickableOut) {
    textOut.clear();
    clickableOut = 0;
    if (!c || !c->location || !c->location->map) return;

    // Top-right Party box -> click for Ztats
    if (gx >= 192 && gx < 312 && gy >= 8 && gy < 72) {
        textOut = "Party Status — Click to cycle Ztats (Z)";
        clickableOut = 1;
        return;
    }

    // 3D dungeon view has simple left/center/right movement zones
    if ((c->location->context & CTX_DUNGEON) && c->location->viewMode == VIEW_DUNGEON) {
        if (gx >= 8 && gx < 184 && gy >= 8 && gy < 184) {
            if (gx < 64) {
                textOut = "Turn Left (←)";
            } else if (gx >= 128) {
                textOut = "Turn Right (→)";
            } else if (gy > 140) {
                textOut = "Step Backward (↓)";
            } else {
                textOut = "Step Forward (↑)";
            }
            clickableOut = 1;
        }
        return;
    }

    int dx = 0, dy = 0;
    Coords target;
    if (!resolveViewportTile(gx, gy, &dx, &dy, &target)) return;

    Map *map = c->location->map;
    const bool adjacent = (std::abs(dx) + std::abs(dy) == 1);
    const bool center = (dx == 0 && dy == 0);

    if (center) {
        char key = 0;
        char label[64];
        if (computeContextAction(&key, label, sizeof(label))) {
            textOut = std::string(label) + " — Click or press " + (char)std::toupper((unsigned char)key);
            clickableOut = 1;
        } else {
            textOut = "Avatar — Click to Pass Turn (Space)";
            clickableOut = 1;
        }
        return;
    }

    if (City *city = dynamic_cast<City *>(map)) {
        if (Person *person = city->personAt(target)) {
            std::string name = person->getName();
            if (name.empty() || name == "(unnamed person)") name = "Townsperson";
            textOut = adjacent ? (name + " — Click to Talk (T)") : (name + " — Click to walk closer");
            clickableOut = 1;
            return;
        }
    }

    if (Object *obj = map->objectAt(target)) {
        if (Creature *cr = dynamic_cast<Creature *>(obj)) {
            std::string name = cr->getName();
            if (name.empty()) name = "Creature";
            if (cr->getType() == Object::PERSON) {
                textOut = adjacent ? (name + " — Click to Talk (T)") : (name + " — Click to walk closer");
            } else {
                textOut = adjacent ? (name + " (Hostile) — Click to Attack (A)") : (name + " (Hostile)");
            }
            clickableOut = 1;
            return;
        }
    }

    if (const Portal *p = map->portalAt(target, ACTION_ENTER)) {
        Map *dest = mapMgr ? mapMgr->get(p->destid) : nullptr;
        std::string destName = (dest && !dest->getName().empty()) ? dest->getName() : "Location";
        textOut = destName + " — Click to travel toward";
        clickableOut = 1;
        return;
    }

    if (const Tile *tile = map->tileTypeAt(target, WITH_OBJECTS)) {
        if (tile->isDoor()) {
            textOut = adjacent ? "Door — Click to Open (O)" : "Door — Click to walk closer";
            clickableOut = 1;
            return;
        }
        if (tile->isLockedDoor()) {
            textOut = adjacent ? "Locked Door — Click to Jimmy (J)" : "Locked Door";
            clickableOut = 1;
            return;
        }
        if (tile->isChest()) {
            textOut = "Treasure Chest — Click to move & Get (G)";
            clickableOut = 1;
            return;
        }
        if (tile->isShip()) {
            textOut = "Ship — Move onto tile & Board (B)";
            clickableOut = 1;
            return;
        }
        if (tile->isHorse()) {
            textOut = "Horse — Move onto tile & Board (B)";
            clickableOut = 1;
            return;
        }
        std::string name = prettifyTileName(tile->getName());
        if (tile->getEffect() == EFFECT_POISON) name += " (Poisonous)";
        else if (tile->getEffect() == EFFECT_FIRE || tile->getEffect() == EFFECT_LAVA) name += " (Damaging)";
        else if (!tile->isWalkable() && !tile->isWater()) name += " (Impassable)";
        textOut = name;
        clickableOut = tile->isWalkable() || tile->isSailable() ? 1 : 0;
    }
}

void describeCombatHover(CombatController *combat, int gx, int gy, std::string &textOut, int &clickableOut) {
    textOut.clear();
    clickableOut = 0;
    if (!combat || !combat->getMap()) return;
    if (gx < 8 || gx >= 184 || gy < 8 || gy >= 184) return;
    int tx = (gx - 8) / 16;
    int ty = (gy - 8) / 16;
    Coords target = { tx, ty, 0 };
    Map *map = combat->getMap();
    if (Object *obj = map->objectAt(target)) {
        if (Creature *cr = dynamic_cast<Creature *>(obj)) {
            if (cr->getType() == Object::CREATURE) {
                textOut = cr->getName() + " — Click to Attack (A)";
                clickableOut = 1;
                return;
            } else if (PartyMember *pm = dynamic_cast<PartyMember *>(cr)) {
                textOut = pm->getName() + " (" + std::to_string(pm->getHp()) + "/" + std::to_string(pm->getMaxHp()) + " HP)";
                clickableOut = 0;
                return;
            }
        }
    }
    if (const Tile *tile = map->tileTypeAt(target, WITH_OBJECTS)) {
        textOut = prettifyTileName(tile->getName()) + " — Click to move";
        clickableOut = tile->isWalkable() ? 1 : 0;
    }
}

uint64_t computeQuickStateHash() {
    uint64_t h = 1469598103934665603ULL;
    auto mix = [&](uint64_t v) {
        h ^= v;
        h *= 1099511628211ULL;
    };
    int mode = detectUiMode(nullptr);
    mix((uint64_t)mode);
    if (mode == ZU4_UI_MODE_CHOICE_AB && intro) {
        mix((uint64_t)(intro->getQuestionVirtueA() + 10));
        mix((uint64_t)(intro->getQuestionVirtueB() + 10));
    }
    mix((uint64_t)g_hoverClickable);
    for (unsigned char ch : g_hoverText) mix(ch);
    if (c && c->saveGame) {
        const SaveGame *sg = c->saveGame;
        mix(sg->moves);
        mix((uint64_t)sg->gold);
        mix((uint64_t)sg->food);
        mix((uint64_t)sg->torches);
        mix((uint64_t)sg->gems);
        mix((uint64_t)sg->keys);
        mix((uint64_t)sg->sextants);
        mix((uint64_t)sg->trammelphase);
        mix((uint64_t)sg->feluccaphase);
        mix((uint64_t)sg->runes);
        mix((uint64_t)sg->stones);
        mix((uint64_t)sg->items);
        mix((uint64_t)sg->members);
        mix((uint64_t)sg->transport);
        mix((uint64_t)sg->shiphull);
        for (int i = 0; i < (int)sg->members && i < 8; ++i) {
            mix((uint64_t)sg->players[i].hp);
            mix((uint64_t)sg->players[i].mp);
            mix((uint64_t)sg->players[i].xp);
            mix((uint64_t)sg->players[i].status);
            mix((uint64_t)sg->players[i].weapon);
            mix((uint64_t)sg->players[i].armor);
        }
        for (int i = 0; i < 8; ++i) mix((uint64_t)sg->reagents[i]);
        for (int i = 0; i < 8; ++i) mix(sg->karma[i] == 0 ? 1ULL : 0ULL);
        for (int i = 0; i < 26; ++i) mix((uint64_t)sg->mixtures[i]);
    }
    if (c && c->location) {
        mix((uint64_t)c->location->coords.x);
        mix((uint64_t)c->location->coords.y);
        mix((uint64_t)c->location->coords.z);
        mix((uint64_t)c->location->context);
        mix((uint64_t)c->windDirection);
    }
    if (c && c->party) {
        mix((uint64_t)(c->party->getActivePlayer() + 2));
    }
    return h;
}

} // namespace

extern "C" {

void zu4_desktop_handle_mouse_motion(int gx, int gy) {
    g_lastGx = gx;
    g_lastGy = gy;
    std::string nextHover;
    int nextClickable = 0;

    if (gx >= 0 && gy >= 0 && gx < 320 && gy < 200 && eventHandler) {
        Controller *ctrl = eventHandler->getController();
        if (auto *ic = dynamic_cast<IntroController *>(ctrl)) {
            int m = ic->getIntroMode();
            if (m == 2) {
                if (gx >= 64 && gx <= 256) {
                    for (const auto &row : kIntroMenuRows) {
                        if (gy >= row.yMin && gy < row.yMax) {
                            nextHover = row.hover;
                            nextClickable = 1;
                            break;
                        }
                    }
                }
            } else {
                nextHover = "Click anywhere to open the Main Menu";
                nextClickable = 1;
            }
        } else if (auto *mc = dynamic_cast<MenuController *>(ctrl)) {
            if (MenuItem *item = hitTestMenuController(mc, gx, gy)) {
                nextHover = stripControlChars(item->getText()) + " — Click to activate";
                nextClickable = 1;
            }
        } else if (auto *rc = dynamic_cast<ReadChoiceController *>(ctrl)) {
            const std::string &choices = rc->getChoices();
            if (choices == "ab" || choices == "AB") {
                if (inGypsyCardA(gx, gy)) {
                    nextHover = "Choose " + gypsyVirtueLabel(false) + " (A)";
                    nextClickable = 1;
                } else if (inGypsyCardB(gx, gy)) {
                    nextHover = "Choose " + gypsyVirtueLabel(true) + " (B)";
                    nextClickable = 1;
                }
            } else if (choices.empty()) {
                nextHover = "Click anywhere to continue";
                nextClickable = 1;
            }
        } else if (dynamic_cast<ReadDirController *>(ctrl)) {
            if (gx >= 8 && gx < 184 && gy >= 8 && gy < 184) {
                int dx = (gx - 8) / 16 - 5;
                int dy = (gy - 8) / 16 - 5;
                if (dx != 0 || dy != 0) {
                    const char *dir = (std::abs(dx) >= std::abs(dy))
                        ? (dx < 0 ? "West (←)" : "East (→)")
                        : (dy < 0 ? "North (↑)" : "South (↓)");
                    nextHover = std::string("Direction: ") + dir + " — Click to select";
                    nextClickable = 1;
                }
            }
        } else if (dynamic_cast<ReadPlayerController *>(ctrl)) {
            if (gx >= 192 && gx < 312 && gy >= 8 && gy < 72 && c && c->party) {
                int idx = (gy - 8) / 8;
                if (idx >= 0 && idx < c->party->size()) {
                    nextHover = "Select " + c->party->member(idx)->getName() + " (" + std::to_string(idx + 1) + ")";
                    nextClickable = 1;
                }
            }
        } else if (auto *combat = dynamic_cast<CombatController *>(ctrl)) {
            describeCombatHover(combat, gx, gy, nextHover, nextClickable);
        } else if (dynamic_cast<GameController *>(ctrl)) {
            describeGameplayHover(gx, gy, nextHover, nextClickable);
        }
    }

    if (nextHover != g_hoverText || nextClickable != g_hoverClickable) {
        g_hoverText = nextHover;
        g_hoverClickable = nextClickable;
        zu4_desktop_ui_tick();
    }
}

void zu4_desktop_handle_mouse_click(int gx, int gy, int rightButton) {
    if (gx < 0 || gy < 0 || gx >= 320 || gy >= 200 || !eventHandler) return;
    Controller *ctrl = eventHandler->getController();
    if (!ctrl) return;

    if (auto *ic = dynamic_cast<IntroController *>(ctrl)) {
        int m = ic->getIntroMode();
        if (m == 2) {
            if (gx >= 64 && gx <= 256) {
                for (const auto &row : kIntroMenuRows) {
                    if (gy >= row.yMin && gy < row.yMax) {
                        pushSdlKey((SDL_Keycode)row.key);
                        return;
                    }
                }
            }
        } else {
            pushSdlKey(SDLK_SPACE);
        }
        return;
    }

    if (auto *mc = dynamic_cast<MenuController *>(ctrl)) {
        if (MenuItem *item = hitTestMenuController(mc, gx, gy)) {
            Menu *menu = mc->getMenu();
            menu->setCurrent(item->getId());
            pushSdlKey(rightButton ? SDLK_LEFT : SDLK_RETURN);
            zu4_desktop_ui_tick();
        }
        return;
    }

    if (auto *rc = dynamic_cast<ReadChoiceController *>(ctrl)) {
        const std::string &choices = rc->getChoices();
        if (choices == "ab" || choices == "AB") {
            if (inGypsyCardA(gx, gy)) {
                pushSdlKey(SDLK_a);
            } else if (inGypsyCardB(gx, gy)) {
                pushSdlKey(SDLK_b);
            }
        } else if (choices.empty()) {
            pushSdlKey(SDLK_SPACE);
        }
        return;
    }

    if (dynamic_cast<ReadDirController *>(ctrl)) {
        if (rightButton) {
            pushSdlKey(SDLK_ESCAPE);
            return;
        }
        if (gx >= 8 && gx < 184 && gy >= 8 && gy < 184) {
            int dx = (gx - 8) / 16 - 5;
            int dy = (gy - 8) / 16 - 5;
            if (dx != 0 || dy != 0) {
                pushDirKey(dx, dy);
            }
        }
        return;
    }

    if (dynamic_cast<ReadPlayerController *>(ctrl)) {
        if (rightButton) {
            pushSdlKey(SDLK_ESCAPE);
            return;
        }
        if (gx >= 192 && gx < 312 && gy >= 8 && gy < 72 && c && c->party) {
            int idx = (gy - 8) / 8;
            if (idx >= 0 && idx < c->party->size()) {
                pushSdlKey((SDL_Keycode)('1' + idx));
            }
        }
        return;
    }

    if (auto *combat = dynamic_cast<CombatController *>(ctrl)) {
        if (gx < 8 || gx >= 184 || gy < 8 || gy >= 184) return;
        PartyMember *attacker = combat->getCurrentPlayer();
        if (!attacker || !combat->getMap()) return;
        int tx = (gx - 8) / 16;
        int ty = (gy - 8) / 16;
        Coords target = { tx, ty, 0 };
        int dx = tx - attacker->getCoords().x;
        int dy = ty - attacker->getCoords().y;
        if (dx == 0 && dy == 0) {
            pushSdlKey(SDLK_SPACE);
            return;
        }
        Object *obj = combat->getMap()->objectAt(target);
        Creature *cr = dynamic_cast<Creature *>(obj);
        if (cr && cr->getType() == Object::CREATURE && (dx == 0 || dy == 0)) {
            pushSdlKey(SDLK_a);
            pushDirKey(dx, dy);
        } else {
            pushDirKey(dx, dy);
        }
        return;
    }

    if (dynamic_cast<GameController *>(ctrl) && c && c->location && c->location->map) {
        if (gx >= 192 && gx < 312 && gy >= 8 && gy < 72) {
            pushSdlKey(SDLK_z);
            return;
        }

        if ((c->location->context & CTX_DUNGEON) && c->location->viewMode == VIEW_DUNGEON) {
            if (gx >= 8 && gx < 184 && gy >= 8 && gy < 184) {
                if (gx < 64) pushSdlKey(SDLK_LEFT);
                else if (gx >= 128) pushSdlKey(SDLK_RIGHT);
                else if (gy > 140) pushSdlKey(SDLK_DOWN);
                else pushSdlKey(SDLK_UP);
            }
            return;
        }

        int dx = 0, dy = 0;
        Coords target;
        if (!resolveViewportTile(gx, gy, &dx, &dy, &target)) return;

        if (rightButton) {
            if (dx != 0 || dy != 0) {
                pushSdlKey(SDLK_l);
                pushDirKey(dx, dy);
            }
            return;
        }

        if (dx == 0 && dy == 0) {
            char key = 0;
            char label[64];
            if (computeContextAction(&key, label, sizeof(label)) && key) {
                pushSdlKey((SDL_Keycode)key);
            } else {
                pushSdlKey(SDLK_SPACE);
            }
            return;
        }

        Map *map = c->location->map;
        const bool adjacent = (std::abs(dx) + std::abs(dy) == 1);
        if (adjacent) {
            if (City *city = dynamic_cast<City *>(map)) {
                if (city->personAt(target)) {
                    pushSdlKey(SDLK_t);
                    pushDirKey(dx, dy);
                    return;
                }
            }
            if (Object *obj = map->objectAt(target)) {
                if (Creature *cr = dynamic_cast<Creature *>(obj)) {
                    if (cr->getType() == Object::PERSON) {
                        pushSdlKey(SDLK_t);
                        pushDirKey(dx, dy);
                        return;
                    } else if (cr->getType() == Object::CREATURE) {
                        pushSdlKey(SDLK_a);
                        pushDirKey(dx, dy);
                        return;
                    }
                }
            }
            if (const Tile *tile = map->tileTypeAt(target, WITH_OBJECTS)) {
                if (tile->isDoor()) {
                    pushSdlKey(SDLK_o);
                    pushDirKey(dx, dy);
                    return;
                }
                if (tile->isLockedDoor()) {
                    pushSdlKey(SDLK_j);
                    pushDirKey(dx, dy);
                    return;
                }
            }
        }

        pushDirKey(dx, dy);
    }
}

void zu4_desktop_send_key(int sdlKeycode) {
    pushSdlKey((SDL_Keycode)sdlKeycode);
}

void zu4_desktop_send_char(char ch) {
    if (ch == ' ') {
        pushSdlKey(SDLK_SPACE);
    } else if (ch == 27) {
        pushSdlKey(SDLK_ESCAPE);
    } else if (ch == '\r' || ch == '\n') {
        pushSdlKey(SDLK_RETURN);
    } else {
        pushSdlKey((SDL_Keycode)std::tolower((unsigned char)ch));
    }
}

void zu4_desktop_ui_tick(void) {
    uint64_t hash = computeQuickStateHash();
    if (hash != g_lastStateHash) {
        g_lastStateHash = hash;
        notifyUiChanged();
    }
}

void zu4_desktop_get_ui_snapshot(Zu4DesktopUiSnapshot *out) {
    if (!out) return;
    std::memset(out, 0, sizeof(*out));
    std::string hint;
    out->mode = detectUiMode(&hint);
    out->hoverClickable = g_hoverClickable;
    snprintf(out->promptHint, sizeof(out->promptHint), "%s", hint.c_str());
    snprintf(out->hoverText, sizeof(out->hoverText), "%s", g_hoverText.c_str());

    if (out->mode == ZU4_UI_MODE_CHOICE_AB) {
        snprintf(out->choiceALabel, sizeof(out->choiceALabel), "%s", gypsyVirtueLabel(false).c_str());
        snprintf(out->choiceBLabel, sizeof(out->choiceBLabel), "%s", gypsyVirtueLabel(true).c_str());
    }

    if (out->mode == ZU4_UI_MODE_OVERWORLD || out->mode == ZU4_UI_MODE_TOWN ||
        out->mode == ZU4_UI_MODE_DUNGEON) {
        computeContextAction(&out->contextKey, out->contextLabel, sizeof(out->contextLabel));
        if (c && c->location) {
            out->canSave = (c->location->context == CTX_WORLDMAP ||
                            c->location->context == CTX_DUNGEON) ? 1 : 0;
        }
    }
}

void zu4_desktop_get_game_state(Zu4DesktopGameState *out) {
    if (!out) return;
    std::memset(out, 0, sizeof(*out));
    if (!c || !c->saveGame || !c->party) return;

    const SaveGame *sg = c->saveGame;
    out->hasGame = 1;
    if (c->location && c->location->map) {
        snprintf(out->locationName, sizeof(out->locationName), "%s",
                 c->location->map->getName().c_str());
    }
    out->moves = sg->moves;
    out->gold = sg->gold;
    out->food = sg->food / 100;
    out->torches = sg->torches;
    out->gems = sg->gems;
    out->keys = sg->keys;
    out->sextants = sg->sextants;
    out->trammelPhase = sg->trammelphase;
    out->feluccaPhase = sg->feluccaphase;
    snprintf(out->windDirName, sizeof(out->windDirName), "%s",
             getDirectionName((Direction)c->windDirection));
    out->shipHull = sg->shiphull;
    out->inShip = (c->transportContext == TRANSPORT_SHIP) ? 1 : 0;
    out->runesMask = sg->runes;
    out->stonesMask = sg->stones;
    out->itemsMask = sg->items;

    uint8_t avMask = 0;
    for (int v = 0; v < VIRT_MAX; ++v) {
        if (sg->karma[v] == 0) avMask |= (uint8_t)(1u << v);
    }
    out->avatarhoodMask = avMask;

    int count = std::min((int)c->party->size(), 8);
    out->memberCount = count;
    int activeIdx = c->party->getActivePlayer();
    for (int i = 0; i < count; ++i) {
        PartyMember *pm = c->party->member(i);
        if (!pm) continue;
        Zu4DesktopPartyMember &dst = out->members[i];
        snprintf(dst.name, sizeof(dst.name), "%s", pm->getName().c_str());
        snprintf(dst.className, sizeof(dst.className), "%s", getClassName(pm->getClass()));
        const weapon_t *w = pm->getWeapon();
        const armor_t *a = pm->getArmor();
        snprintf(dst.weaponName, sizeof(dst.weaponName), "%s", w && w->name ? w->name : "Hands");
        snprintf(dst.armorName, sizeof(dst.armorName), "%s", a && a->name ? a->name : "None");
        dst.statusChar = (char)sg->players[i].status;
        dst.hp = pm->getHp();
        dst.hpMax = pm->getMaxHp();
        dst.mp = pm->getMp();
        dst.xp = pm->getExp();
        dst.level = pm->getRealLevel();
        dst.str = pm->getStr();
        dst.dex = pm->getDex();
        dst.intel = pm->getInt();
        dst.active = (i == activeIdx) ? 1 : 0;
    }

    for (int r = 0; r < REAG_MAX; ++r) out->reagents[r] = sg->reagents[r];
    for (int s = 0; s < SPELL_MAX; ++s) out->mixtures[s] = sg->mixtures[s];
}

int zu4_desktop_should_crop_world(void) {
    if (!game || !c || !c->location || !c->party) return 0;
    Controller *ctrl = eventHandler ? eventHandler->getController() : NULL;
    if (intro && ctrl == intro) return 0;
    if (dynamic_cast<MenuController *>(ctrl) != NULL) return 0;

    int vm = c->location->viewMode;
    bool worldView = (vm == VIEW_NORMAL || vm == VIEW_DUNGEON ||
                      vm == VIEW_GEM || vm == VIEW_RUNE || vm == VIEW_DEAD);
    if (!worldView) return 0;

    if (c->stats && c->stats->getView() != STATS_PARTY_OVERVIEW) {
        return 0;
    }
    return 1;
}

const char *zu4_desktop_reagent_name(int index) {
    if (index < 0 || index >= REAG_MAX) return "";
    return getReagentName((Reagent)index);
}

const char *zu4_desktop_spell_name(int index) {
    if (index < 0 || index >= SPELL_MAX) return "";
    const char *n = spellGetName((unsigned int)index);
    return n ? n : "";
}

const char *zu4_desktop_virtue_name(int index) {
    if (index < 0 || index >= VIRT_MAX) return "";
    return getVirtueName((Virtue)index);
}

const char *zu4_desktop_stone_name(int index) {
    if (index < 0 || index >= VIRT_MAX) return "";
    return getStoneName((Virtue)index);
}

} // extern "C"
