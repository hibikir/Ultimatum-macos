#ifndef ZU4_MACOS_HOST_H
#define ZU4_MACOS_HOST_H

#include <SDL.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Install native AppKit/SwiftUI chrome and Journal sidebar into the SDL window. */
void zu4_macos_setup_ui(SDL_Window *window);

/* Tear down native UI observers before SDL destroys the window. */
void zu4_macos_teardown_ui(void);

/* Compute the source and destination rectangles (in renderer backing pixels)
 * for the game framebuffer, cropping to the 176x176 world viewport during
 * active play (unless Classic 320x200 Layout is enabled) and reserving space
 * for the native sidebar and bottom bar. */
int zu4_macos_render_rects(SDL_Rect *srcRect, SDL_Rect *dstRect, int pixelWidth, int pixelHeight);

/* Returns non-zero when a native AppKit/SwiftUI text field or editor owns
 * keyboard focus so SDL does not intercept keystrokes as game commands. */
int zu4_macos_text_input_active(void);

/* Notify the native SwiftUI Journal/Sidebar model that journal data,
 * active conversation topics, or player location changed. */
void zu4_macos_journal_notify_changed(void);

/* Notify the native SwiftUI Command Bar & Live Game State model that UI mode,
 * hover hint, or live party/inventory/quest state changed. */
void zu4_macos_ui_notify_changed(void);

/* Query Classic 320x200 Layout mode and open the native Book of Mystic Wisdom. */
int zu4_macos_is_classic_layout(void);
void zu4_macos_open_spellbook(void);

#ifdef __cplusplus
}
#endif

#endif /* ZU4_MACOS_HOST_H */
