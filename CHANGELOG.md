# Changelog

## 0.12.29

- Fixed a jump when combat ends. Windows such as Character and Talents now open at their saved positions during combat when WoW allows it. If WoW blocks the move, Menubar waits until you reopen the window.

## 0.12.28

- New characters start with 20 active widgets and seven disabled when the full bundle is loaded. Game shortcuts sit on the left, Eyes in the centre and status widgets on the right. B opens all bags when bound to the backpack.

- Fresh installations with Classic Buttons use colour icons and hide the Blizzard micro menu. Existing layouts and appearance profiles stay as configured.

## 0.12.27

- Talents stays dimmed until your first talent point, including early unlocks from Legacy.
- Adds title dragging for Friends and Settings, and moves open bags and the keyring together. Menubar yields to existing drag controls and For the Hoard bag placement.

## 0.12.26

- Adds the **Bags** widget. Click the sack to open or close your bags, or Alt-click for the keyring. The counter shows free general slots, with reagent and specialty space listed separately in the tooltip.
- Turn on **Open all bags with B** in Bags settings to include the reagent bag when B is bound to your backpack. This option defaults off and preserves saved keybindings.
- The sack uses Blizzard’s bag buttons to avoid interference with item use and recipe learning. When the original bag bar is hidden, picking up a bag or quiver outside combat reveals it for swapping.
- Alt-click **Location** to insert a map pin into your chat draft. You can also choose **Insert map pin into chat** from the Shift-click menu.
- Drag supported game windows by their title bars outside combat. Menubar remembers positions per character. Use **Reset game window positions** in settings to restore the default layout.
- Choose a **Shop symbol** under **Game menu** or let Menubar select one from your system locale.
- Hides micro-menu callouts when the original strip is hidden or a Menubar Talents button is visible. Notification marks remain visible.

Restart WoW after updating so it can load the new **Menubar: Bags** addon. Existing settings are preserved.

## 0.12.17

- Adds themed game-window shortcuts to the core dropdown, including keybinding hints, notifications and Blizzard’s animated Group Finder eye.
- Adds **Classic Buttons**: twelve independent game-menu icon widgets. Add individual buttons or use **Add all missing buttons** and **Arrange buttons together** to place them as a group.
- Adds **Ctrl-left-drag** rearrangement between bars and alignment areas, with an insertion preview and Escape/outside-drop cancellation. Rearranging is available outside combat.
- Independent Classic Buttons remain usable during combat when their native controls are enabled. The Game Menu icon and core dropdown launchers remain unavailable during combat; layout changes apply after combat.
- Adds optional Warcraft colour icons, remembered per theme, and reversible hiding of Blizzard’s micro menu. Both options default off.
- Adds **Hide minimap icon** settings to Mail and the Group Finder button, enabled by default. Native icons return when opted out or the last hiding widget is disabled or removed.
- Adds **Professions**: choose a learned profession and show its icon or a themed gauge, with optional skill, percentage and trained rank. Gauge controls are disabled in text mode for Professions, XP and Reputation.
- Expands Location’s fallback to named subareas and local territory rules, including Dalaran and The Eventide, and adds Zephras Isle.
- Tightens Mail notification spacing, improves menu checkmarks and shortcut sizing, and keeps the bars beneath normal HUD controls.
- Uses green LED notification indicators in Harmony, Platinum and Aqua. Liquid Glass and Warcraft themes retain their amber marks.

Restart WoW after updating to load the new core modules and enable any newly installed widget addons.

## 0.12.16

- All Location territory colours adapt to light and dark bars, including brighter gold for Contested on dark backgrounds.
- Adds a colour picker for each territory status under Location settings; custom colours are saved independently for each widget.

- Location recognises Duskwood and other contested outdoor zones when the game omits their live PvP classification.

## 0.12.15 — Preview

- Location shows Stranglethorn Vale as contested when the game omits its live territory classification.

## 0.12.14 — Preview

- Location keeps the zone name and neighbouring widgets in place as coordinates change, including with proportional fonts.

## 0.12.13 — Preview

- Warcraft Brown now starts with 90% bar opacity and 14-point text in widget menus and tooltips.

## 0.12.12 — Preview

- Each theme remembers its bar and popup typography and opacity within an appearance profile.
- Panel font size now supports the mouse wheel, arrow buttons and typed values. Step below 8 or clear the field to return to the theme default.

## 0.12.11 — Preview

- Location shows the instance type when territory is unavailable inside a dungeon or raid. Coordinates appear when the client reports a position on the instance map.

## 0.12.10 — Preview

- Adds independent font, size and text colour settings for widget menus and tooltips. Each starts with the theme’s original appearance.
- The Volume panel adjusts its layout to fit the chosen font.

## 0.12.9 — Preview

- Adds separate opacity sliders for the bar and for widget menus and tooltips. Existing profiles keep their previous popup opacity.

## 0.12.8 — Preview

- Removes the embossed text effect from Mac widget menus and tooltips. Liquid Glass uses near-black labels, dark hints and grey disabled choices.

## 0.12.7 — Preview

- Adds a contrasting text shadow to translucent widget menus and tooltips to keep lettering legible over the game interface.
- Adds **Use full opacity for widget popups** to give menus and tooltips their own full-strength background while keeping the bar translucent.

## 0.12.6 — Preview

- Gives Liquid Glass widget tooltips and menus the same rounded corners and brighter white fill at the selected background opacity.
- Removes the outlines from the Network and Performance icons on Mac OS 8.1 (Platinum).

## 0.12.5 — Preview

- Refines all four Mac widget menu styles, from Harmony's black selection and Platinum's silver face to Aqua pinstripes and rounded Liquid Glass menus.
- Applies the profile’s background opacity to widget dropdowns, context menus and tooltips. Borders, text, checkmarks and highlighted choices keep their contrast.
- Gives the Platinum bar a flatter silver finish and keeps classic Mac menu buttons highlighted while open.
- Network uses a Wi-Fi symbol on Aqua and Liquid Glass and an original TCP/IP-inspired icon on Harmony.
- Refines Durability warning text on light Mac bars and gives Aqua and Liquid Glass a monochrome repair hammer.
- Gives Aqua a hollow Social bell and removes the white outline around its Performance icon.

## 0.12.4 — Preview

- Durability uses a repair hammer and outlined text. Warnings show each affected slot by name and percentage.

## 0.12.3 — Preview

- Removes the decorative tiles behind the Volume, Social and Mail icons.

## 0.12.2 — Preview

- Sets Liquid Glass to 45% background opacity with no border.
- Makes Friendly territory easier to read on dark bars.

## 0.12.1 — Preview

- Gives Harmony and Platinum coloured pixel artwork and bevelled Control Strip tiles for Volume, Mail and Social.
- Refines the classic Mac menus and the Mac OS 8.1 Platinum bar.

## 0.12.0 — Preview

- Adds the macOS 27 (Liquid Glass) theme.
- Gives Volume, Mail and Social original icons for each Mac theme.
- Styles menus and tooltips opened from Menubar to match the active theme.

## 0.11.31 — Preview

- Fixes territory classification in outdoor caves when the game reports only a continent map.

## 0.11.30 — Preview

- Prevents repeated native UI hook registration after a registration error.
- Corrects asset and territory-data provenance references.

## 0.11.29 — Preview

- Names the classic theme Mac OS 7.6 (Harmony).

## 0.11.28 — Preview

- Refines the classic Mac theme for Mac OS 7.6 with a white bar and a single black lower edge.

## 0.11.27 — Preview

- Adds a Mac OS X (Aqua) bar style with soft shading and subtle pinstripes.

## 0.11.26 — Preview

- Aligns widget text, icons and gauges within each theme’s bar framing.
- Matches the project icon’s gaze to the Eyes widget.

## 0.11.25 — Preview

- Removes the Core menu icon's background and button border in every theme.

## 0.11.24 — Preview

- Makes XP and Reputation gauges follow the selected bar theme by default.
- Uses Friz Quadrata in the System 7 and Mac OS 8 theme presets.

## 0.11.23 — Preview

- Adds a “Hide Blizzard reputation bar” option to Reputation settings, independent of the XP bar option.

## 0.11.22 — Preview

- Updates the project and AddOns icon with brown and gold framing around blue eyes.
- Fixes bank framing restoration when disabling Currency's money hiding.

## 0.11.21 — Preview

Menubar preview for World of Warcraft: Forever.

- Customizable top and bottom bars with classic Macintosh and Warcraft appearances.
- Thirteen optional widgets, including XP and reputation gauges, game-volume controls and cursor-following eyes.
- WoW-style menus, tooltips and settings, with per-character widget layouts and shared appearance profiles.
