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
void *zu4_swift_create_atlas_hosting_view(void);
void *zu4_swift_create_spellbook_hosting_view(void);
void zu4_swift_journal_refresh(void);
void zu4_swift_journal_new_note(void);
void zu4_swift_journal_focus_search(void);
void zu4_swift_ui_refresh(void);
void zu4_swift_reference_refresh(void);
void zu4_macos_return_focus_to_game(void);
void zu4_macos_toggle_sidebar(void);
void zu4_macos_toggle_atlas(void);
void zu4_macos_toggle_spellbook(void);
int zu4_macos_is_classic_layout(void);
void zu4_macos_toggle_classic_layout(void);
}

static const CGFloat kSidebarWidthPoints = 400.0;
static const CGFloat kBottomBarHeightPoints = 76.0;

static SDL_Window *g_sdlWindow = NULL;
static NSWindow *g_nsWindow = nil;
static NSWindow *g_atlasWindow = nil;
static NSWindow *g_spellbookWindow = nil;
static NSView *g_sidebarContainer = nil;
static NSView *g_sidebarDivider = nil;
static NSView *g_bottomBarContainer = nil;
static NSMenuItem *g_classicLayoutMenuItem = nil;
static NSMenuItem *g_globalHintsMenuItem = nil;
static NSMenuItem *g_conscienceMenuItem = nil;
static id g_eventMonitor = nil;
static id g_menuTarget = nil;
static BOOL g_sidebarVisible = YES;
static BOOL g_classicLayout = NO;
static BOOL g_viewportCropped = NO;
static BOOL g_journalRefreshScheduled = NO;
static BOOL g_uiRefreshScheduled = NO;
static NSRect g_gameRectPoints = NSZeroRect;

static CGFloat currentSidebarWidth(CGFloat totalWidth) {
    if (!g_sidebarVisible) return 0.0;
    return MIN(kSidebarWidthPoints, MAX(280.0, totalWidth * 0.40));
}

static void recomputeGameRect(void) {
    if (!g_nsWindow) return;
    NSView *content = g_nsWindow.contentView;
    if (!content) return;
    NSRect bounds = content.bounds;
    CGFloat sideW = currentSidebarWidth(bounds.size.width);
    CGFloat leftW = MAX(200.0, bounds.size.width - sideW);

    CGFloat pad = g_viewportCropped ? 12.0 : 0.0;
    CGFloat availW = MAX(64.0, leftW - pad * 2.0);
    CGFloat availH = MAX(64.0, bounds.size.height - kBottomBarHeightPoints - pad * 2.0);
    const CGFloat targetAspect = g_viewportCropped ? 1.0 : (320.0 / 200.0);
    CGFloat destW = availW;
    CGFloat destH = destW / targetAspect;
    if (destH > availH) {
        destH = availH;
        destW = destH * targetAspect;
    }
    CGFloat originX = (leftW - destW) * 0.5;
    CGFloat originY = kBottomBarHeightPoints + (bounds.size.height - kBottomBarHeightPoints - destH) * 0.5;
    g_gameRectPoints = NSMakeRect(originX, originY, destW, destH);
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

    recomputeGameRect();
}

static BOOL pointToGameCoords(NSPoint pt, int *outGx, int *outGy) {
    if (g_gameRectPoints.size.width <= 1.0 || g_gameRectPoints.size.height <= 1.0) return NO;
    if (!NSPointInRect(pt, g_gameRectPoints)) return NO;
    double u = (pt.x - g_gameRectPoints.origin.x) / g_gameRectPoints.size.width;
    double v = 1.0 - (pt.y - g_gameRectPoints.origin.y) / g_gameRectPoints.size.height;
    int gx, gy;
    if (g_viewportCropped) {
        gx = 8 + (int)(u * 176.0);
        gy = 8 + (int)(v * 176.0);
        if (gx < 8) gx = 8;
        if (gx > 183) gx = 183;
        if (gy < 8) gy = 8;
        if (gy > 183) gy = 183;
    } else {
        gx = (int)(u * 320.0);
        gy = (int)(v * 200.0);
        if (gx < 0) gx = 0;
        if (gx > 319) gx = 319;
        if (gy < 0) gy = 0;
        if (gy > 199) gy = 199;
    }
    *outGx = gx;
    *outGy = gy;
    return YES;
}

@interface Zu4MacMenuTarget : NSObject
- (void)toggleJournal:(id)sender;
- (void)toggleClassicLayout:(id)sender;
- (void)toggleAtlas:(id)sender;
- (void)toggleSpellbook:(id)sender;
- (void)toggleGlobalTopicHints:(id)sender;
- (void)toggleConscienceNotes:(id)sender;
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

- (void)toggleClassicLayout:(id)sender {
    (void)sender;
    zu4_macos_toggle_classic_layout();
}

- (void)toggleAtlas:(id)sender {
    (void)sender;
    zu4_macos_toggle_atlas();
}

- (void)toggleSpellbook:(id)sender {
    (void)sender;
    zu4_macos_toggle_spellbook();
}

- (void)toggleGlobalTopicHints:(id)sender {
    (void)sender;
    int next = zu4_desktop_global_topic_hints_enabled() ? 0 : 1;
    zu4_desktop_set_global_topic_hints(next);
    if (g_globalHintsMenuItem) {
        g_globalHintsMenuItem.state = next ? NSControlStateValueOn : NSControlStateValueOff;
    }
}

- (void)toggleConscienceNotes:(id)sender {
    (void)sender;
    int next = zu4_desktop_conscience_notes_enabled() ? 0 : 1;
    zu4_desktop_set_conscience_notes(next);
    if (g_conscienceMenuItem) {
        g_conscienceMenuItem.state = next ? NSControlStateValueOn : NSControlStateValueOff;
    }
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
    BOOL hasViewMenu = NO;
    BOOL hasJournalMenu = NO;
    for (NSMenuItem *item in mainMenu.itemArray) {
        if ([item.title isEqualToString:@"Edit"]) hasEditMenu = YES;
        if ([item.title isEqualToString:@"View"]) hasViewMenu = YES;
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

    if (!hasViewMenu && g_menuTarget) {
        NSMenuItem *viewItem = [[NSMenuItem alloc] initWithTitle:@"View" action:nil keyEquivalent:@""];
        NSMenu *viewMenu = [[NSMenu alloc] initWithTitle:@"View"];

        NSMenuItem *classicItem = [[NSMenuItem alloc] initWithTitle:@"Classic 320×200 Layout"
                                                             action:@selector(toggleClassicLayout:)
                                                      keyEquivalent:@"l"];
        classicItem.target = g_menuTarget;
        classicItem.state = g_classicLayout ? NSControlStateValueOn : NSControlStateValueOff;
        g_classicLayoutMenuItem = classicItem;
        [viewMenu addItem:classicItem];

        NSMenuItem *sidebarItem = [[NSMenuItem alloc] initWithTitle:@"Toggle Side Panel"
                                                             action:@selector(toggleJournal:)
                                                      keyEquivalent:@"j"];
        sidebarItem.target = g_menuTarget;
        [viewMenu addItem:sidebarItem];

        [viewMenu addItem:[NSMenuItem separatorItem]];

        NSMenuItem *atlasItem = [[NSMenuItem alloc] initWithTitle:@"Atlas of Britannia & Moongates"
                                                           action:@selector(toggleAtlas:)
                                                    keyEquivalent:@"m"];
        atlasItem.target = g_menuTarget;
        [viewMenu addItem:atlasItem];

        NSMenuItem *spellItem = [[NSMenuItem alloc] initWithTitle:@"Book of Mystic Wisdom (Spellbook)"
                                                           action:@selector(toggleSpellbook:)
                                                    keyEquivalent:@"b"];
        spellItem.target = g_menuTarget;
        [viewMenu addItem:spellItem];

        [viewMenu addItem:[NSMenuItem separatorItem]];

        NSMenuItem *globalHintsItem = [[NSMenuItem alloc] initWithTitle:@"Match All Discovered Words in Dialogue"
                                                                 action:@selector(toggleGlobalTopicHints:)
                                                          keyEquivalent:@""];
        globalHintsItem.target = g_menuTarget;
        globalHintsItem.state = zu4_desktop_global_topic_hints_enabled() ? NSControlStateValueOn : NSControlStateValueOff;
        g_globalHintsMenuItem = globalHintsItem;
        [viewMenu addItem:globalHintsItem];

        NSMenuItem *conscienceItem = [[NSMenuItem alloc] initWithTitle:@"Virtue Conscience Notes"
                                                                action:@selector(toggleConscienceNotes:)
                                                         keyEquivalent:@""];
        conscienceItem.target = g_menuTarget;
        conscienceItem.state = zu4_desktop_conscience_notes_enabled() ? NSControlStateValueOn : NSControlStateValueOff;
        g_conscienceMenuItem = conscienceItem;
        [viewMenu addItem:conscienceItem];

        viewItem.submenu = viewMenu;
        [mainMenu addItem:viewItem];
    }

    if (!hasJournalMenu && g_menuTarget) {
        NSMenuItem *journalItem = [[NSMenuItem alloc] initWithTitle:@"Journal" action:nil keyEquivalent:@""];
        NSMenu *journalMenu = [[NSMenu alloc] initWithTitle:@"Journal"];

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
    [g_nsWindow makeKeyAndOrderFront:nil];
    [g_nsWindow makeFirstResponder:g_nsWindow.contentView];
}

void zu4_macos_toggle_atlas(void) {
    if (g_atlasWindow && g_atlasWindow.isVisible) {
        [g_atlasWindow orderOut:nil];
        zu4_macos_return_focus_to_game();
        return;
    }
    if (!g_atlasWindow) {
        NSRect rect = NSMakeRect(120, 120, 820, 590);
        NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                  NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable;
        NSWindow *win = [[NSWindow alloc] initWithContentRect:rect
                                                    styleMask:style
                                                      backing:NSBackingStoreBuffered
                                                        defer:NO];
        win.title = @"Atlas of Britannia & Moongates";
        win.releasedWhenClosed = NO;
        win.minSize = NSMakeSize(720, 520);
        NSView *hosting = (__bridge_transfer NSView *)zu4_swift_create_atlas_hosting_view();
        win.contentView = hosting;
        g_atlasWindow = win;
    }
    zu4_swift_reference_refresh();
    [g_atlasWindow makeKeyAndOrderFront:nil];
}

void zu4_macos_open_spellbook(void) {
    if (!g_spellbookWindow) {
        NSRect rect = NSMakeRect(150, 120, 780, 610);
        NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                  NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable;
        NSWindow *win = [[NSWindow alloc] initWithContentRect:rect
                                                    styleMask:style
                                                      backing:NSBackingStoreBuffered
                                                        defer:NO];
        win.title = @"The Book of Mystic Wisdom";
        win.releasedWhenClosed = NO;
        win.minSize = NSMakeSize(680, 520);
        NSView *hosting = (__bridge_transfer NSView *)zu4_swift_create_spellbook_hosting_view();
        win.contentView = hosting;
        g_spellbookWindow = win;
    }
    zu4_swift_reference_refresh();
    [g_spellbookWindow makeKeyAndOrderFront:nil];
}

void zu4_macos_toggle_spellbook(void) {
    if (g_spellbookWindow && g_spellbookWindow.isVisible) {
        [g_spellbookWindow orderOut:nil];
        zu4_macos_return_focus_to_game();
        return;
    }
    zu4_macos_open_spellbook();
}

void zu4_macos_toggle_sidebar(void) {
    g_sidebarVisible = !g_sidebarVisible;
    layoutChromeViews();
    if (!g_sidebarVisible) {
        zu4_macos_return_focus_to_game();
    }
}

int zu4_macos_is_classic_layout(void) {
    return g_classicLayout ? 1 : 0;
}

void zu4_macos_toggle_classic_layout(void) {
    g_classicLayout = !g_classicLayout;
    if (g_classicLayoutMenuItem) {
        g_classicLayoutMenuItem.state = g_classicLayout ? NSControlStateValueOn : NSControlStateValueOff;
    }
    g_viewportCropped = (!g_classicLayout && zu4_desktop_should_crop_world() != 0);
    recomputeGameRect();
    zu4_macos_journal_notify_changed();
}

void zu4_macos_setup_ui(SDL_Window *window) {
    if (!window) return;
    g_sdlWindow = window;
    SDL_StopTextInput();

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
    if (g_atlasWindow) {
        [g_atlasWindow close];
        g_atlasWindow = nil;
    }
    if (g_spellbookWindow) {
        [g_spellbookWindow close];
        g_spellbookWindow = nil;
    }
    g_classicLayoutMenuItem = nil;
    g_globalHintsMenuItem = nil;
    g_conscienceMenuItem = nil;
    g_sidebarDivider = nil;
    g_bottomBarContainer = nil;
    g_sidebarContainer = nil;
    g_nsWindow = nil;
    g_sdlWindow = NULL;
}

int zu4_macos_render_rects(SDL_Rect *srcRect, SDL_Rect *dstRect, int pixelWidth, int pixelHeight) {
    if (!srcRect || !dstRect || pixelWidth <= 0 || pixelHeight <= 0) return 0;

    BOOL shouldCrop = (!g_classicLayout && zu4_desktop_should_crop_world() != 0);
    if (shouldCrop != g_viewportCropped) {
        g_viewportCropped = shouldCrop;
        recomputeGameRect();
    }

    if (g_viewportCropped) {
        srcRect->x = 8;
        srcRect->y = 8;
        srcRect->w = 176;
        srcRect->h = 176;
    } else {
        srcRect->x = 0;
        srcRect->y = 0;
        srcRect->w = 320;
        srcRect->h = 200;
    }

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
        dstRect->x = (int)(g_gameRectPoints.origin.x * scaleX + 0.5);
        dstRect->y = (int)(topPoints * scaleY + 0.5);
        dstRect->w = (int)(g_gameRectPoints.size.width * scaleX + 0.5);
        dstRect->h = (int)(g_gameRectPoints.size.height * scaleY + 0.5);
        return 1;
    }

    dstRect->x = 0;
    dstRect->y = 0;
    dstRect->w = pixelWidth;
    dstRect->h = pixelHeight;
    return 1;
}

int zu4_macos_text_input_active(void) {
    if (SDL_IsTextInputActive()) {
        SDL_StopTextInput();
    }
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
        if ((g_atlasWindow && g_atlasWindow.isVisible) ||
            (g_spellbookWindow && g_spellbookWindow.isVisible)) {
            zu4_swift_reference_refresh();
        }
    });
}

} // extern "C"
