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

/* Compute the destination rectangle (in renderer backing pixels) for the
 * 320x200 game framebuffer, reserving space for the native sidebar when open. */
int zu4_macos_game_rect(SDL_Rect *rect, int pixelWidth, int pixelHeight);

/* Returns non-zero when a native AppKit/SwiftUI text field or editor owns
 * keyboard focus so SDL does not intercept keystrokes as game commands. */
int zu4_macos_text_input_active(void);

/* Notify the native SwiftUI Journal/Sidebar model that journal data,
 * active conversation topics, or player location changed. */
void zu4_macos_journal_notify_changed(void);

/* Notify the native SwiftUI Command Bar & Live Game State model that UI mode,
 * hover hint, or live party/inventory/quest state changed. */
void zu4_macos_ui_notify_changed(void);

#ifdef __cplusplus
}
#endif

#endif /* ZU4_MACOS_HOST_H */
