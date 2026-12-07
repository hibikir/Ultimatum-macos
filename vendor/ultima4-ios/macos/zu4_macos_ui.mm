/*
 * zu4_macos_ui.mm
 * Native AppKit + SwiftUI host chrome for Ultimatum Ultima IV on macOS.
 */

#import <Cocoa/Cocoa.h>
#include <SDL.h>
#include <SDL_syswm.h>

#include "macos_host.h"
#include "desktop_journal.h"
#include "desktop_ui.h"

extern "C" {
void *zu4_swift_create_journal_hosting_view(void);
void *zu4_swift_create_bottom_bar_hosting_view(void);
void zu4_swift_journal_refresh(void);
void zu4_swift_journal_new_note(void);
void zu4_swift_journal_focus_search(void);
void zu4_swift_ui_refresh(void);
void zu4_macos_return_focus_to_game(void);
void zu4_macos_toggle_sidebar(void);
}

static const CGFloat kSidebarWidthPoints = 380.0;
static const CGFloat kBottomBarHeightPoints = 76.0;

static SDL_Window *g_sdlWindow = NULL;
static NSWindow *g_nsWindow = nil;
static NSView *g_sidebarContainer = nil;
static NSView *g_sidebarDivider = nil;
static NSView *g_bottomBarContainer = nil;
static id g_eventMonitor = nil;
static id g_menuTarget = nil;
static BOOL g_sidebarVisible = YES;
static BOOL g_journalRefreshScheduled = NO;
static BOOL g_uiRefreshScheduled = NO;
static NSRect g_gameRectPoints = NSZeroRect;

static CGFloat currentSidebarWidth(CGFloat totalWidth) {
    if (!g_sidebarVisible) return 0.0;
    return MIN(kSidebarWidthPoints, MAX(280.0, totalWidth * 0.40));
}

static void layoutChromeViews(void) {
    if (!g_nsWindow) return;
    NSView *content = g_nsWindow.contentView;
    if (!content) return;
    NSRect bounds = content.bounds;
    CGFloat sideW = currentSidebarWidth(bounds.size.width);
    CGFloat leftW = MAX(200.0, bounds.size.width - sideW);

    if (g_sidebarContainer) {
        g_sidebarContainer.frame = NSMakeRect(bounds.size.width - sideW, 0, sideW, bounds.size.height);
        g_sidebarContainer.hidden = !g_sidebarVisible;
    }
    if (g_sidebarDivider) {
        g_sidebarDivider.frame = NSMakeRect(bounds.size.width - sideW - 1.0, 0, 1.0, bounds.size.height);
        g_sidebarDivider.hidden = !g_sidebarVisible;
    }
    if (g_bottomBarContainer) {
        g_bottomBarContainer.frame = NSMakeRect(0, 0, leftW, kBottomBarHeightPoints);
    }

    // Recompute game viewport rectangle in AppKit bottom-left points.
    CGFloat availW = leftW;
    CGFloat availH = MAX(64.0, bounds.size.height - kBottomBarHeightPoints);
    const CGFloat targetAspect = 320.0 / 200.0;
    CGFloat destW = availW;
    CGFloat destH = destW / targetAspect;
    if (destH > availH) {
        destH = availH;
        destW = destH * targetAspect;
    }
    CGFloat originX = (availW - destW) * 0.5;
    CGFloat originY = kBottomBarHeightPoints + (availH - destH) * 0.5;
    g_gameRectPoints = NSMakeRect(originX, originY, destW, destH);
}

static BOOL pointToGameCoords(NSPoint pt, int *outGx, int *outGy) {
    if (g_gameRectPoints.size.width <= 1.0 || g_gameRectPoints.size.height <= 1.0) return NO;
    if (!NSPointInRect(pt, g_gameRectPoints)) return NO;
    double u = (pt.x - g_gameRectPoints.origin.x) / g_gameRectPoints.size.width;
    double v = 1.0 - (pt.y - g_gameRectPoints.origin.y) / g_gameRectPoints.size.height;
    int gx = (int)(u * 320.0);
    int gy = (int)(v * 200.0);
    if (gx < 0) gx = 0;
    if (gx > 319) gx = 319;
    if (gy < 0) gy = 0;
    if (gy > 199) gy = 199;
    *outGx = gx;
    *outGy = gy;
    return YES;
}

@interface Zu4MacMenuTarget : NSObject
- (void)toggleJournal:(id)sender;
- (void)newNote:(id)sender;
- (void)searchJournal:(id)sender;
- (void)focusGame:(id)sender;
- (void)windowDidResize:(NSNotification *)note;
@end

@implementation Zu4MacMenuTarget
- (void)toggleJournal:(id)sender {
    (void)sender;
    zu4_macos_toggle_sidebar();
}

- (void)newNote:(id)sender {
    (void)sender;
    if (!g_sidebarVisible) zu4_macos_toggle_sidebar();
    zu4_swift_journal_new_note();
}

- (void)searchJournal:(id)sender {
    (void)sender;
    if (!g_sidebarVisible) zu4_macos_toggle_sidebar();
    zu4_swift_journal_focus_search();
}

- (void)focusGame:(id)sender {
    (void)sender;
    zu4_macos_return_focus_to_game();
}

- (void)windowDidResize:(NSNotification *)note {
    (void)note;
    layoutChromeViews();
}
@end

static void installMacMenuBar(void) {
    NSMenu *mainMenu = [NSApp mainMenu];
    if (!mainMenu) {
        mainMenu = [[NSMenu alloc] init];
        [NSApp setMainMenu:mainMenu];
    }

    BOOL hasEditMenu = NO;
    BOOL hasJournalMenu = NO;
    for (NSMenuItem *item in mainMenu.itemArray) {
        if ([item.title isEqualToString:@"Edit"]) hasEditMenu = YES;
        if ([item.title isEqualToString:@"Journal"]) hasJournalMenu = YES;
    }

    if (!hasEditMenu) {
        NSMenuItem *editItem = [[NSMenuItem alloc] initWithTitle:@"Edit" action:nil keyEquivalent:@""];
        NSMenu *editMenu = [[NSMenu alloc] initWithTitle:@"Edit"];
        [editMenu addItemWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@"z"];
        [editMenu addItemWithTitle:@"Redo" action:@selector(redo:) keyEquivalent:@"Z"];
        [editMenu addItem:[NSMenuItem separatorItem]];
        [editMenu addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
        [editMenu addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
        [editMenu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
        [editMenu addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
        editItem.submenu = editMenu;
        [mainMenu addItem:editItem];
    }

    if (!hasJournalMenu && g_menuTarget) {
        NSMenuItem *journalItem = [[NSMenuItem alloc] initWithTitle:@"Journal" action:nil keyEquivalent:@""];
        NSMenu *journalMenu = [[NSMenu alloc] initWithTitle:@"Journal"];

        NSMenuItem *toggleItem = [[NSMenuItem alloc] initWithTitle:@"Toggle Journal Sidebar"
                                                            action:@selector(toggleJournal:)
                                                     keyEquivalent:@"j"];
        toggleItem.target = g_menuTarget;
        [journalMenu addItem:toggleItem];

        NSMenuItem *newNoteItem = [[NSMenuItem alloc] initWithTitle:@"New Note"
                                                             action:@selector(newNote:)
                                                      keyEquivalent:@"n"];
        newNoteItem.target = g_menuTarget;
        [journalMenu addItem:newNoteItem];

        NSMenuItem *searchItem = [[NSMenuItem alloc] initWithTitle:@"Find in Journal"
                                                            action:@selector(searchJournal:)
                                                     keyEquivalent:@"f"];
        searchItem.target = g_menuTarget;
        [journalMenu addItem:searchItem];

        [journalMenu addItem:[NSMenuItem separatorItem]];

        NSMenuItem *focusItem = [[NSMenuItem alloc] initWithTitle:@"Return Focus to Game"
                                                           action:@selector(focusGame:)
                                                    keyEquivalent:@"g"];
        focusItem.target = g_menuTarget;
        [journalMenu addItem:focusItem];

        journalItem.submenu = journalMenu;
        [mainMenu addItem:journalItem];
    }
}

extern "C" {

void zu4_macos_return_focus_to_game(void) {
    if (!g_nsWindow) return;
    [g_nsWindow makeFirstResponder:g_nsWindow.contentView];
}

void zu4_macos_toggle_sidebar(void) {
    g_sidebarVisible = !g_sidebarVisible;
    layoutChromeViews();
    if (!g_sidebarVisible) {
        zu4_macos_return_focus_to_game();
    }
}

void zu4_macos_setup_ui(SDL_Window *window) {
    if (!window) return;
    g_sdlWindow = window;

    SDL_SysWMinfo wmInfo;
    SDL_VERSION(&wmInfo.version);
    if (!SDL_GetWindowWMInfo(window, &wmInfo) || wmInfo.subsystem != SDL_SYSWM_COCOA) {
        return;
    }

    g_nsWindow = wmInfo.info.cocoa.window;
    if (!g_nsWindow || !g_nsWindow.contentView) return;

    g_nsWindow.minSize = NSMakeSize(760.0, 500.0);
    g_nsWindow.acceptsMouseMovedEvents = YES;

    if (!g_menuTarget) {
        g_menuTarget = [[Zu4MacMenuTarget alloc] init];
    }

    NSView *content = g_nsWindow.contentView;
    content.autoresizesSubviews = YES;

    if (!g_sidebarContainer) {
        NSView *hostingView = (__bridge_transfer NSView *)zu4_swift_create_journal_hosting_view();
        hostingView.autoresizingMask = NSViewMinXMargin | NSViewHeightSizable;
        g_sidebarContainer = hostingView;
        [content addSubview:g_sidebarContainer positioned:NSWindowAbove relativeTo:nil];
    }

    if (!g_bottomBarContainer) {
        NSView *bottomView = (__bridge_transfer NSView *)zu4_swift_create_bottom_bar_hosting_view();
        bottomView.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
        g_bottomBarContainer = bottomView;
        [content addSubview:g_bottomBarContainer positioned:NSWindowAbove relativeTo:nil];
    }

    if (!g_sidebarDivider) {
        NSView *divider = [[NSView alloc] initWithFrame:NSZeroRect];
        divider.wantsLayer = YES;
        divider.layer.backgroundColor = [[NSColor separatorColor] CGColor];
        divider.autoresizingMask = NSViewMinXMargin | NSViewHeightSizable;
        g_sidebarDivider = divider;
        [content addSubview:g_sidebarDivider positioned:NSWindowAbove relativeTo:g_sidebarContainer];
    }

    layoutChromeViews();
    installMacMenuBar();

    [[NSNotificationCenter defaultCenter] addObserver:g_menuTarget
                                             selector:@selector(windowDidResize:)
                                                 name:NSWindowDidResizeNotification
                                               object:g_nsWindow];

    if (!g_eventMonitor) {
        NSEventMask mask = NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskMouseMoved;
        g_eventMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:mask
                                                               handler:^NSEvent *(NSEvent *event) {
            if (event.window != g_nsWindow || !g_nsWindow.contentView) return event;
            NSPoint pt = [g_nsWindow.contentView convertPoint:event.locationInWindow fromView:nil];

            BOOL inSidebar = g_sidebarVisible && g_sidebarContainer &&
                             NSPointInRect(pt, g_sidebarContainer.frame);
            BOOL inBottomBar = g_bottomBarContainer &&
                               NSPointInRect(pt, g_bottomBarContainer.frame);

            if (event.type == NSEventTypeMouseMoved) {
                int gx = -1, gy = -1;
                if (!inSidebar && !inBottomBar && pointToGameCoords(pt, &gx, &gy)) {
                    zu4_desktop_handle_mouse_motion(gx, gy);
                } else {
                    zu4_desktop_handle_mouse_motion(-1, -1);
                }
                return event;
            }

            if (inSidebar || inBottomBar) {
                return event;
            }

            // Click in game region returns focus to SDL and dispatches canvas click.
            [g_nsWindow makeFirstResponder:g_nsWindow.contentView];
            int gx = -1, gy = -1;
            if (pointToGameCoords(pt, &gx, &gy)) {
                int isRight = (event.type == NSEventTypeRightMouseDown) ? 1 : 0;
                zu4_desktop_handle_mouse_click(gx, gy, isRight);
            }
            return event;
        }];
    }

    zu4_macos_journal_notify_changed();
    zu4_macos_ui_notify_changed();
}

void zu4_macos_teardown_ui(void) {
    if (g_eventMonitor) {
        [NSEvent removeMonitor:g_eventMonitor];
        g_eventMonitor = nil;
    }
    if (g_menuTarget && g_nsWindow) {
        [[NSNotificationCenter defaultCenter] removeObserver:g_menuTarget
                                                        name:NSWindowDidResizeNotification
                                                      object:g_nsWindow];
    }
    g_sidebarDivider = nil;
    g_bottomBarContainer = nil;
    g_sidebarContainer = nil;
    g_nsWindow = nil;
    g_sdlWindow = NULL;
}

int zu4_macos_game_rect(SDL_Rect *rect, int pixelWidth, int pixelHeight) {
    if (!rect || pixelWidth <= 0 || pixelHeight <= 0) return 0;

    double scaleX = 1.0;
    double scaleY = 1.0;
    int winW = 0, winH = 0;
    if (g_sdlWindow) {
        SDL_GetWindowSize(g_sdlWindow, &winW, &winH);
        if (winW > 0 && winH > 0) {
            scaleX = (double)pixelWidth / (double)winW;
            scaleY = (double)pixelHeight / (double)winH;
        }
    }

    if (g_gameRectPoints.size.width > 1.0 && g_gameRectPoints.size.height > 1.0 && winH > 0) {
        double topPoints = (double)winH - (g_gameRectPoints.origin.y + g_gameRectPoints.size.height);
        rect->x = (int)(g_gameRectPoints.origin.x * scaleX + 0.5);
        rect->y = (int)(topPoints * scaleY + 0.5);
        rect->w = (int)(g_gameRectPoints.size.width * scaleX + 0.5);
        rect->h = (int)(g_gameRectPoints.size.height * scaleY + 0.5);
        return 1;
    }

    rect->x = 0;
    rect->y = 0;
    rect->w = pixelWidth;
    rect->h = pixelHeight;
    return 1;
}

int zu4_macos_text_input_active(void) {
    if (!g_nsWindow) return 0;
    NSResponder *fr = g_nsWindow.firstResponder;
    if (!fr) return 0;
    if ([fr isKindOfClass:[NSText class]]) return 1;
    if ([fr isKindOfClass:[NSView class]]) {
        NSView *view = (NSView *)fr;
        if (g_sidebarContainer && [view isDescendantOf:g_sidebarContainer]) {
            return 1;
        }
    }
    return 0;
}

void zu4_macos_journal_notify_changed(void) {
    if (g_journalRefreshScheduled) return;
    g_journalRefreshScheduled = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        g_journalRefreshScheduled = NO;
        zu4_swift_journal_refresh();
    });
}

void zu4_macos_ui_notify_changed(void) {
    if (g_uiRefreshScheduled) return;
    g_uiRefreshScheduled = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        g_uiRefreshScheduled = NO;
        zu4_swift_ui_refresh();
    });
}

} // extern "C"
