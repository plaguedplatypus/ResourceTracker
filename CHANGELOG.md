# Changelog

## 1.2.2

### Changes

- Moved Resource Tracker’s resource rows, count formatting, and panel window setup outside the shared UI component library so the library can be reused independently.
- Aligned the shared windows, tooltips, controls, and scrolling with the other plugins while retaining tracker layouts and input field styling.
- Count, goal, and CSV export fields now use RSUI's standard input style by default.
- Tracked items use RuneScape’s object config names so the catalog can follow numeric ID changes when those names stay the same.
- Changed background sprites for the modal windows.
- The Settings cog in the Plugin Hub footer now uses RuneScape’s button frame.
- Removed the log message printed when Resource Tracker starts.
- Overlay controls now have their own **Overlay** section below **Display** in Settings.

### Additions

- Shared modals support titleless legacy and stone frames and an optional close button.
- The shared modal lets callers mount an input layer behind a child dialog and bring its parent forward when the dialog is raised.

### Fixes

- **Hide Plugin Hub ribbon** reclaims space from the top, left, or right edge where the ribbon is placed.
- The tracker keeps your place in the resource list when moving the ribbon resizes the panel.
- Daily History now keeps active gathering time from the final tracked gain through logout or plugin shutdown, up to the one-minute idle limit.
- Daily History keeps valid totals and resource counts when individual saved entries are unreadable.

## 1.2.1

### Changes

- Settings and Session History use RuneScape’s stone modal frame.
- Session History displays the full parchment below the title bar and keeps its corner resize grip.

### Additions

- The shared tooltip component supports custom layouts and explicit anchors for controls inside scrolling lists.

### Fixes

- Fixed drag capture staying active when a window or scrollbar grip becomes hidden.

## 1.2.0

### Changes

- Open the full tracker from its Plugin Hub tab. The standalone tracker panel and Modern docking are retired. In Settings, turn on **Show items overlay** to see tracker items while the Hub is closed. The Shift+drag instruction is directly below the toggle.
- Resource Tracker no longer requires PrettyUI. The Plugin Hub tracker, Settings, and Session History use RuneScape UI components.
- Documented what each Lua function does, including the callbacks that handle game events and UI input.
- Reorganized the plugin’s source so resource counting, saved profiles, session reports, and interface code can be maintained independently. Existing profiles and settings carry over automatically.
- Settings, Session History, and hover tooltips have matching beveled borders. Settings and Session History also share bronze title-bar trim and RuneScape's legacy close icon, which highlights on hover. Settings uses RuneScape's tiled background texture.
- Skill tabs in the Plugin Hub are more compact, use horizontal bank tab artwork, and sit 3 pixels below the visible ribbon. Button labels throughout Resource Tracker use Noto Sans 15 with neutral white text. Settings checkboxes, profile names, slider values, and notes use the same font. Session History opens from the separate Notepad icon.
- The tracker, Settings, and Session History use RuneScape artwork for the scrollbar thumb, track, and arrows. The thumb scales with the visible portion of the list, and only its middle section stretches. Mouse-wheel movement eases into place in the tracker, windows, and dropdowns.
- The expanded row uses built-in RuneScape icons for **Edit count**, **Set goal**, **Clear goal**, **Reset**, and **Remove**. Press **Enter** in the count or goal field to apply the value.
- Session History opens on parchment with the dark bottom edge cropped. Drag its title bar to move it, or use the close button to dismiss it. Drag the bottom-right grip to resize it. The **This session** and **Daily history** buttons sit inside the parchment edges. CSV export is available from either report.

### Additions

- In **Settings → Display**, choose **Recent Items** or **Pinned Items** under **Overlay items**. The choice is saved per character. Recent Items is the default, and Pinned Items shows only resources you’ve pinned in the tracker.

### Fixes

- Resource groups, Saved profiles, and Daily History share flat dropdown lists with the same tiled background as Settings and highlights for hovered and selected rows. Saved profiles opens below the field when there’s room and shows up to eight choices before scrolling.
- Fixed the **Saved profiles** picker in Settings selecting a neighboring profile. The displayed name and profile actions use the account you clicked.
- Fixed **Daily history** switching to a neighboring date after you picked a day. The picker, summary, and CSV export use the date you clicked.
- Fixed **All groups** failing to restore the unfiltered list after picking a group such as **Bird's Nests**. Each skill tab remembers its own group filter for the current character.
- The group picker expands to show every option when there’s room below it in the Plugin Hub. A scrollbar appears when the list needs more space.
- The **Backdrop opacity** scale uses light text for contrast against the Settings background.
- Fixed clicks reaching the game or tracker rows underneath popups while choosing options or dragging a window.
- Fixed item and tab tooltips staying visible after the pointer left.
- Fixed **Edit count** collapsing an expanded resource row. The icon opens or closes the count field while keeping the row expanded.
- Fixed an error opening or refreshing Session History after the switch to native UI. The report's help icons and the overlay opacity slider in Settings now use native controls.

## 1.1.0

Resource Tracker 1.1.0 requires PrettyUI 1.4.0

### Changes

- Ports stock refreshes when you enter your port and continues updating during the visit. The first valid balance sets **Owned**, and later increases count as gains.
- Expanded resource and Ports rows now share their layout and scrolling code.
- Settings and Session now share their floating-window setup and scrollbar cleanup.
- Changed default height of settings window to 510, this will allow all options to be visible.
- Fishing will now track Boosts and Maps caught while fishing at DSF.

### Additions

- Turn on **Use PrettyUI Panel** in Settings, then select the panel button on Resource Tracker's Plugin Hub page to show or hide the tracker. It floats in Classic layout. In Modern layout, unlock the interface and drag the tracker onto a compatible window header or tab strip to dock it. PrettyUI remembers its placement.
- Open Settings from the Tools icon on Resource Tracker's Hub page or next to Session in the PrettyUI panel. **Hide Plugin Hub ribbon** reclaims space while the tracker is displayed in the Hub and is unavailable in PrettyUI panel mode.

### Fixes

- Fixed **Owned** staying blank for players whose Ports area shows valid stock while the game’s ownership flag is unset.

## 1.0.0

Resetting Un-Reviewed submitted plugin to 1.0.0, 1.1.0 will include PrettyUI 1.4.0 features. (See ya on plugin batch 342 and thanks for all the fish)

## 0.7.0

### Changes

- The count-edit pencil appears beside the count when you expand a resource row. Select it to open a separate **Count** field, then press **Enter** or select **Set** to save the correction. The **Goal** field still sets collection targets.
- Press **Enter** in the **Goal** field to set a goal on a resource or Ports row. The **Star** button also applies the goal.
- Pinned resources display the pinned-state icon beside the resource name.
- Changing row display options such as item icons and goal bars refreshes the tracker list in place and keeps its scroll position.
- Session and Daily History update active time and gathering rates without rebuilding item lists when only the clock changes. Tracker settings and goal edits no longer rebuild either report.
- Reduced repeated work while reading Ports stock, processing inventory changes and chat timestamps, and drawing resource rows.
- Removed an outdated note that listed goal progress bars as planned.

### Additions

- In **Settings → Display**, enable **Show goal progress bars** to add a thin bar beneath resources with a goal. Enable **Hide goal progress text** to show only the bar. Bars turn gold when you reach the target. The tracker, including Ports, and the recent items overlay use the same display settings. Text-only is the default.

### Fixes

- Text sits vertically centered in the Count and Goal fields when you expand a resource row.
- Expanding a resource row or gaining resources while its editor is open no longer triggers a client error when the count pencil is drawn.
- The mouse wheel keeps scrolling the Settings list when the pointer is over a toggle, button, or slider.
- Dragging the scrollbar thumb in Settings or Session keeps scrolling when the pointer leaves the window, until you release the mouse button.
- Settings keeps its scroll position when you change an option, so controls near the bottom stay in view.
- Resource Tracker tooltips stay above the PrettyUI sidebar in Classic layout, even when the resource list fits without a scrollbar.

## 0.6.2

### Changes

- Resource Tracker requires PrettyUI 1.4.0 or later and opens in the native Plugin Hub by default.
- Open Settings with the tools icon next to Session in the PrettyUI panel or in the bottom-right corner of the Plugin Hub.
- **Hide Plugin Hub ribbon** gives the tracker more room while its Hub page is open. The option is off by default, is saved per character, and is disabled in PrettyUI mode.

### Additions

- Turn on **Use PrettyUI Side Bar** to use the PrettyUI floating panel. The view you choose is saved per character.
- Open the panel from the sidebar in Classic layout or the ribbon in Modern layout. You can also select **Open docked tracker** on the tracker’s Plugin Hub page while PrettyUI sidebar mode is active.
- The Resource Tracker icon appears on the docked tab, PrettyUI ribbon, and Classic sidebar.
- To dock the tracker in Modern layout, unlock the game interface and drag the panel by its title bar onto a compatible window header or tab strip. PrettyUI remembers its placement.

### Fixes

- Fixed a logout error that could occur if Resource Tracker tried to refresh its windows after the game interface closed.

## 0.6.1

Tracker panel and settings
- Updated to use PrettyUI 1.3.3+ automatic components.
- Added a ribbon icon to the resources folder.
- Added Setting: Under Plugin Hub, enable "Hide Plugin Hub ribbon" to give the tracker more room while its page is open. The option is off by default, is saved per character.
- The tracker, Session window, Settings window, and item editor now use PrettyUI’s automatic component IDs. This resolves the legacy allocation warning when opening tracker controls.
- Compact tooltips build on first hover and retain their styling on repeat hovers.
- The Session and Settings windows can be moved in Classic layout and while the game interface is locked.
- Category tabs remember their scroll position when the tracker is resized. If you widen the panel enough to show every tab, narrowing it again restores your previous position.
- If you hide every skill tab, a reminder appears to re-enable a tab in Settings.

Recent items overlay
- Overlay rows now supports 1–10 rows, with 7 by default.
- With Show goals enabled, overlay items with a goal show their progress toward the target.
- The Backdrop opacity slider ranges from 0% to 100%, with 25% as the default. Turn on Show overlay backdrop to use it.

Saved Profiles
- Saved Profiles opens on Current, which now displays the active character.
- The recovery action is now called Copy Profile. Selecting another profile lets you copy its counts, goals, settings, and history into your active save. The button is disabled when Current is selected.
- Delete Profile removes the selected profile after confirmation. Deleting Current resets the tracker data for the active character.
- The profile controls use a more compact layout. Confirmation buttons highlight in red so you can see which action is armed.

Session and daily history
- Export Session, below New session, exports the current session as CSV.
- Export Day, below Clear history, exports the date selected in the Daily History dropdown.
- Both exports include resource counts, active gathering time in seconds, and items per hour. Click the CSV field, then press Ctrl+A and Ctrl+C to copy it.

## 0.6.0

- Added Player Owned Ports tracking. 
- The ANCHOR tab groups Ports Resources, Trade Goods, and Ship Rewards.
- 'Ports Resource' and 'Trade Good' stock updates without opening the Ports panel. 
- Added tracked PoP items: Gemstone kaseki and Tengu tsuba 
- Added Current Balances: Opening a Ports resource or trade good shows its Owned amount below the controls, with (MAX) at its cap. 
- Invention materials also show their current Owned amount.
- Unified row controls: A shared item editor provides goals and reset controls across tabs. 
- Ports rows omit manual count, pin, and remove actions.
- Added an optional gain sign. Positive gains show a green + beside count in rows. 
- Show green + on gains is enabled by default and can be turned off in Settings.
- Polished the tracker UI: Updated tab and toolbar icons, spacing, tooltips, and expanded row borders.
- Bank presets: Preset withdrawals are now excluded from resource gains. This covers presets loaded from the bank window and through Load Last Preset.
- Added an optional transparent overlay for recent tracker items. Choose 4–10 rows (default 7) and Shift+drag to save its position for your character.
- Added a 25% dark backdrop option for the overlay, off by default.

## 0.5.1

- Replaced the ALL text tab with a backpack icon.
- Its hover text now reads "All Items", the Spirits tab now reads "Seren Spirits".
- Enlarged the All and skill tab icons slightly.
- Replaced the custom Reset Count and Remove Resource images with PrettyUI refresh and bin icons. Both retain their two-click confirmation and red highlight.
- Updated the ribbon toggle to show a gold eye when the ribbon is visible and a gray eye when hidden. 
- Known limitation: Ribbon visibility still resets when the Plugin Hub rebuilds during resizing.

## 0.5.0

- Made trackingAccess optional. chatAccess remains required. Saves prefer the tracking ID and use a linked character name when tracking permission is unavailable.
- Added 'Saved Profiles' recovery. Players can find local saves and copy it to their current character’s profile.
- Added 'Delete all data' for Resource Tracker’s records and characters.
- Fixed a UI component ID limit.

## 0.4.0

- Added a settings button to Resource Tracker’s footer
- Added a standalone Resource Tracker settings window, replacing the plugin’s settings entry in Plugin Hub’s Manage page
- Updated tooltips for the footer buttons, tabs, long item names, and item controls with smaller text and cleaner positioning

## 0.3.0

- Fixed issue on rebuilding the plugin panel on resize.
- Added a toggle button to the Button_Layer of the plugin hub to [hide/show] the plugin ribbon icons.

## 0.2.0

- Long resource names now show in a hover tooltip instead of scrolling.
- Fixed a UI ID limit error that could prevent the tracker panel from opening.
- Removed some unused fields.

## 0.1.6

- Added Splintering arrow tips to Woodcutting tracking.
- Added Deathspore arrow tips to Mining tracking.
- Added sedimentary, igneous, and metamorphic geodes to Mining tracking.
- Added Pylon battery and Rex skeleton fragments to Archaeology tracking.
- Added Show Artefacts to hide artefact rows without deleting counts.
- Added two-click clearing for individual skill tabs while retaining session and daily history.

## 0.1.5

- Added 'New session' button to start a new session any time from the 'This Session' window.
- Added clearer rate information on the session window.
- Improved window resizing and goal row spacing
- Updated the pin icon.
- Replaced cycling group filters with a dropdown, ordered Archaeology sites by level, and moved “Other” and “Rare finds” to the end.
- Added Tetracompass pieces and Complete tomes to the Archaeology catalog.

## 0.1.4

- Added background to session window.
- Added missing items from the Seren Spirit gifts catalog
- Changed filters for woodcutting

## 0.1.3

- Fixed a row render error when closing the plugin hub window
- Added a 'Pin to top' option for item rows
- Added information icons on the sessions window

## 0.1.2

- Moved session and daily history into a window opened from a new tab.
- Tab tooltips were improved.
- 'All' tab disappears when only one skill tab is enabled.

### Fixes

- Saved Profiles shows the current character’s name in a read-only field when there are no other profiles to choose from. The field shows **Loading profile…** while character data loads.

## 0.1.1

- Fixed Boon of Crondis and metal-bank reward counting.
- Added wood-box gains without double-counting transfers.
- Updated resource IDs and item icons.
- Fixed daily history selection and improved panel layout.

## 0.1.0

- initial release
