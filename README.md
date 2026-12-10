# Menubar

A configurable menu bar for **World of Warcraft: Forever**, inspired by Macintosh desktops and Warcraft's own interface.

Put a bar at the top, bottom, or both edges of the screen. Arrange widgets on the left, centre or right, and choose a Mac OS 7.6 (Harmony), Mac OS 8.1 (Platinum), Mac OS X (Aqua), macOS 27 (Liquid Glass) or Warcraft appearance. Adjust the height, fonts and colours to suit your interface. Each theme in an appearance profile remembers its own bar and popup fonts, text colours and background opacity. Use **Menus and tooltips** to adjust the widget popups.

The bundle includes fifteen optional widget addons: **Ammo, Classic Buttons, Currency, Durability, Eyes, Location, Mail, Network, Performance, Professions, Reputation, Social, Time, Volume and XP**. Enable the widget addons you want, then configure their displays in Menubar's settings. Layouts and widget preferences are saved per character; appearance profiles are shared across your characters.

## Getting started

1. Extract the provided Menubar ZIP into your Forever client's `Interface/AddOns` folder. The `Menubar` and `Menubar_*` folders should sit directly inside it.
2. Restart the client and enable **Menubar** and your chosen widgets.
3. Type `/menubar` or `/mbar`, or select **Menubar** under **Options → AddOns**.

Use the widget list to add, remove, arrange and configure your displays. When updating, replace the addon folders; your saved settings are retained.

## Controls

- Hover over a widget for information.
- Right-click a widget to open its settings.
- Shift-left-click a widget for its contextual menu.
- Hold Ctrl and left-drag a visible widget to rearrange it. An insertion marker and caption show the destination; release beside another widget or in a bar's left, centre or right area. You can move between visible bars. Escape or dropping outside the bars cancels. Rearranging is available out of combat; Ctrl-click without dragging performs no widget action.

## Game menu

Left-click the core Menubar icon to open Character, Spellbook, Professions, Talents, Legacy, Quest Log, Guild & Communities, Group Finder, Account Collections, Shop, Help or the Game Menu. Menubar's settings, Add widget and bar placement controls are in the **Menubar** submenu. Right-click the core icon for settings directly. Game entries open with a mouse click; use the original game keybindings for keyboard access.

Each theme has its own icon artwork. Under **Game menu**, **Use colour icons** enables familiar icon colours in Warcraft themes; it defaults off and is disabled for Mac themes. Each theme remembers its choice. The Group Finder entry uses Blizzard's eye and follows its queue animation state. The independent Group Finder widget has its own setting for the minimap queue icon.

**Hide Blizzard micro menu** is optional and defaults off. Turning it off restores the original controls without a reload. Bags and action bars keep their layout. Visibility changes wait until combat ends; game-window entries in the core dropdown are unavailable during combat. A notification mark on the core icon indicates a native menu notification or unspent talent points.

## Individual game buttons

**Mail** and the **Group Finder button** each have a **Hide minimap icon** checkbox, enabled by default. Uncheck it in that widget’s settings to restore its native minimap icon. Disabling or removing the last widget that requests hiding also restores the icon. Changes wait until combat ends.

Independent icons remain usable in combat when Blizzard enables the corresponding control. The Game Menu icon remains unavailable during combat; Escape still opens the native menu. While combat icons are active, widget positions stay fixed and layout changes apply after combat.

Enable **Menubar: Classic Buttons** to add independent icons for each game-menu destination. In **Add widget → Classic Buttons**, choose **Character**, **Spellbook**, **Quest Log** or another destination. Each is its own widget, with independent bar, alignment and ordering; there is no destination selector. Nothing is added automatically.

**Add all missing buttons** adds the destinations you do not already have, together at the right of the chosen bar in WoW menu order. Existing buttons, including disabled ones, count as present. It keeps existing button placements and skips opening individual settings pages. **Arrange buttons together** gathers your existing Classic Buttons at the right of that bar in WoW order, preserving each instance and its settings. Open the Add widget menu from the desired bar; from settings, these actions use the active bar, or the top bar when both are shown. Crowded bars still use **More widgets** for overflow.

Left-click opens that window, Shift-left-click opens the widget menu, and right-click opens its settings. Icons follow the current theme and Warcraft colour-icon preference. Group Finder retains its native animated eye; notification marks appear on the relevant buttons. Settings remain accessible during combat. Tooltips show each destination's original keybinding.

Restart the client after installing the new Classic Buttons addon so it appears in the addon list.

## Professions

Left-click to choose a learned profession with nonzero skill, or choose it under **Watched profession** in the widget settings. With no selection, the widget shows the game's Professions menu icon.

Choose **Icon and text** or a **Gauge**, then independently show the profession name, percentage and trained rank name (Apprentice, Journeyman, Expert or Artisan). Percentage measures current skill against the current trained cap. Gauges use a colour for each profession, with theme-default, square or Warcraft styling and adjustable width. Turn off all three text options for an icon alone or an unlabelled gauge.

## Reporting issues

Please report issues with your addon version, other installed addons and their versions, client build, affected widget and settings, steps to reproduce and any error text.

For Currency issues involving bags or the bank, also include whether combined bags were enabled.

By **bosch-synonymous** · [MIT License](LICENSE).
