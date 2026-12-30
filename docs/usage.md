# Using GridSnap

GridSnap moves and resizes one window at a time. Unless you change it in [Settings](#settings), this is the focused window.

## Snap a window with the mouse

Press ⌃⌥D (Control-Option-D). A grid panel appears on every display. The panel on the window's display outlines the cells that the window covers now.

Click a cell, or drag across the cells you want. The window follows your drag and snaps when you release. Wider gaps between the cells mark the halves, thirds and quarters of the display.

If you want the window to stay still until you release, turn off **Move the window while you select** in [Settings](#settings). The grid then shows your selection, and the window moves once, when you release the mouse or press Return.

If your drag leaves the cells but stays on the panel, the nearest cells stay selected.

If your drag leaves the panel, the nearest cells stay selected for one second. A fast drag that overshoots the panel therefore still snaps the window when you release. After one second off the panel, the window returns to where it was, and releasing there cancels the snap. Drag back onto the panel to select cells again.

To change the one second, run `defaults write com.zerodivisionerror.gridsnap grace -float 0.5` in Terminal, with the time you want in seconds. With `0`, the snap is cancelled as soon as the drag leaves the panel.

## Snap a window with the keyboard

With the grid open, you can use these keys:

| Key | What it does |
|---|---|
| Arrow keys | Move the selection |
| Shift+→ or Shift+↑ | Make the selection larger |
| Shift+← or Shift+↓ | Make the selection smaller |
| Return | Snap the window to the selection |
| Tab | Move the selection to the next display |
| 1 to 9 | Apply a [preset](#presets) |
| Esc | Cancel |

The selection starts on the cells that the window covers now. If you press Return without changing the selection, the window aligns to the grid.

## Cancel

To cancel, press Esc or click anywhere outside the panel. During a drag, you can also drag off the panel, wait one second until the window returns to where it was, and release. However you cancel, the window returns to where it was.

## Use more than one display

Each display has its own grid panel. When you select cells on a panel, the window snaps to that panel's display. To move a window to another display, drag on that display's panel.

The keyboard starts on the panel of the display that holds the window. Press Tab to move the selection, and the window with it, to the next display.

A preset's shortcut snaps the window on the display that already holds it.

## Presets

A preset is a saved area, such as the left half of the display. A Full screen preset on ⌃⌥F is built in.

To save a preset, select an area on the grid and hold Shift while you release the mouse or press Return. You can also click **+** in Settings.

You can apply a preset in three ways:

- Press its shortcut, if it has one.
- Choose it from the Presets menu in the GridSnap menu.
- Open the grid and press a number key from 1 to 9. If the preset list is shown under the cells, you can also click the preset there.

## Undo a snap

Press ⌃⌥Z to put the window back where it was before the last snap. Press ⌃⌥Z again to redo the snap.

## Settings

To open Settings, click the GridSnap icon in the menu bar and choose **Settings…**.

Settings has four panes.

| Pane | Setting | What it controls |
|---|---|---|
| General | Show grid | The shortcut that opens the grid |
| General | Undo snap | The shortcut that undoes the last snap |
| General | Target | Whether GridSnap moves the focused window or the window under the cursor |
| General | Move the window while you select | Whether the window moves while you select cells, or only when you release the mouse or press Return |
| General | Launch at login | Whether GridSnap starts when you log in |
| Grid | Columns and Rows | The size of the grid |
| Grid | Gap | The space, in points, between snapped windows |
| Grid | Edge margin | The space, in points, between snapped windows and the edges of the screen, on every display. It can be the same as the gap, one value for all edges, or a separate value for each edge. |
| Appearance | Appearance | Whether the panel is light, dark, or matches macOS |
| Appearance | Theme | The colours and shapes of the panel. [Themes](themes.md) explains how to make your own. |
| Appearance | Show | Whether the panel shows the app's icon and name above the cells, the preset list under them, and the wider gaps that mark the halves, thirds and quarters |
| Presets | The list | Your presets. You can change a preset's name and shortcut in the list, and drag presets to change their order. To remove a preset, select it and click **−**. |
