# SlashikCombatUtils

Retail combat trackers with independent module switches. Version 1.10 targets
interface 120105. Releases use two-part versions (1.6, 1.7, and so on). This metadata target does not establish in-game compatibility testing.

## Bone Shield

For living Blood Death Knights (specialization 250), tracks the player Bone Shield
buff (195181). Two tapered arcs surround a central stack number; remaining whole
seconds appear to the left. Green is **5 or more**, dark yellow is **1–4**, red is
**0**. Only the red arcs bounce; the numbers stay still.

By default the tracker appears both in and out of combat, below screen center.
It is anchored to the screen, not the moving 3D character. Use the draggable
preview to place it above or below your character like your old WeakAura.

## Settings and installation

Place this folder as `Interface/AddOns/SlashikCombatUtils` in Retail, then restart
the client or reload if it already recognizes the addon. Open **/scu** or
**/slashikcombatutils**, or use Settings > AddOns > Slashik Combat Utils.

The movable, Escape-closeable Blizzard-style window follows SlashikRaidBreakTime's
BasicFrameTemplateWithInset / UICheckButtonTemplate / UIPanelButtonTemplate pattern.
The module switch stops all event handlers, polling, previews and animation while
preserving preferences. Changes are blocked during combat. Options include combat
only visibility, timer, red bounce, 50–300% size and saved position.

Use **Green / Move**, **Yellow**, and **Red / Bounce** to inspect the three states
while in Blood specialization. Drag the outlined preview to save its position. Closing settings,
entering combat, leaving Blood specialization or disabling the module ends the preview.

## Midnight restrictions

The tracker uses ordinary aura values when readable. If the stack count is secret,
it passes the value directly to FontString:SetText without inspecting it. For
restricted spell queries it obtains display text with GetAuraApplicationDisplayCount
from a current Bone Shield entry in Blizzard's Buff Icon / Buff Bar Cooldown Viewer,
or an aura instance identified before combat. If the instance API rejects the query,
it mirrors Blizzard's current stack FontString, with an aura-cache fallback for
single stacks (which Blizzard normally leaves unlabeled). Viewer entries are matched by public
spell metadata and checked afresh to avoid displaying a recycled frame's other buff.

For buffs first applied during combat, enable Blizzard's Cooldown Manager and add
Bone Shield to its tracked buffs. Without an identifiable aura source the tracker
still shows ?. Secret counts use neutral gray lines with no threshold colors or
bounce. During combat the timer mirrors Blizzard's buff-icon countdown or buff-bar duration
text directly, including secret text. Enable countdown text on the Blizzard source.
If no countdown text is supplied, the timer is blank rather than a guessed value.
The addon's Show remaining seconds option also controls the mirrored timer.

Actual display and aura access still require an in-game check. The mocked tests
verify unchanged forwarding of opaque counts, combat-applied viewer instances,
removed instances, recycled frames and no secret comparisons or arithmetic.

API references:
- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua
- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/SecretPredicateAPIDocumentation.lua

## Code layout

All helpers use the addon's private namespace to avoid collisions with the other
Slashik addons' global helpers. Saved settings live in SlashikCombatUtilsDB.

- SettingsHelper.lua: defaults, validation, shared messages.
- ModuleSettingsHelper.lua: registry and independent enable/disable lifecycle.
- TrackerFrameHelper.lua: textured arc graphics, animation, position and preview.
- Modules/BoneShield.lua: specialization, events, aura state and rendering.
- AddonSettingsFrameHelper.lua: settings window and Retail settings entry.
- SlashikCombatUtils.lua: startup and slash commands.

New trackers register a unique key with `addon:RegisterModule(key, module)` and
implement `Enable` and `Disable`. Add their file to the TOC before settings/startup.
The settings window lists registered modules in its left sidebar. Register a
right-hand settings page with `addon:RegisterModuleSettings(key, builder)` before
the window is first opened; the builder receives its page frame. Pages are built
once and reused when selected. Selecting a module does not enable it.

## Verification

Run `lua Tests/run.lua` from this folder (Lua 5.1+). Tests use mocked WoW APIs;
they cannot verify the game renderer, taint or actual aura visibility.

In-game checks still required:
1. Preview all three states, drag, resize, close with Escape and reopen.
2. On Blood DK, acquire Bone Shield and cross 4/5 stacks; consume all stacks.
3. Verify timer refresh, expiration and red-only bounce during combat.
4. Track Bone Shield in Blizzard Cooldown Manager; enter combat without the buff,
   acquire it, and check the live count on neutral gray lines when restricted.
5. Switch specialization, die/resurrect, toggle combat-only, and disable/re-enable.
6. Reload and confirm settings, position and size persist alongside RaidBreakTime.

Use `/scu debug` to print the current Bone Shield display source. This reports
the selected stack and timer sources, never the contents of secret values.

## Death and Decay companion timer

The right-hand number shows the remaining player buff duration (188290), with its
own checkbox in the Blood DK/Bone Shield settings. Add Death and Decay to
Blizzard's tracked buffs and enable its countdown for combat mirroring. This is
the player buff timer, not the spell cooldown or an estimated ground duration.
Absent or unavailable buff timers leave the right side blank. Preview shows 8.
The helper lives in Modules/DeathAndDecay.lua and follows the Blood-only module
switch, positioning and visibility settings. `/scu debug` reports its source.

## Module settings layout

The left sidebar lists modules with separate enable/disable checkboxes. Select a
module name to display its settings on the right. Disabled modules remain
selectable, with their controls dimmed until enabled. Switching pages ends the
previous module's preview; closing the window ends all previews. The window keeps
the Blizzard-style background, movable frame and Escape-to-close behavior.

## Check Consumables

Available to every class; disabled by default. Open `/scu`, enable **Check Consumables**
with its sidebar checkbox, select its name,
and tick the consumables you accept in each category. No items are selected by
default. Categories without selections are skipped; any selected item meeting its minimum in bags
satisfies its category. Banks do not count, and this checks stock, not active buffs.

- **Flasks:** Thalassian Resistance, Blood Knights, Magisters, Shattered Sun.
- **Health Potions:** Silvermoon Health Potion.
- **Battle Potions:** Light's Potential, Potion of Recklessness.
- **Enchanting:** Thalassian Phoenix Oil, Smuggler's Enchanted Edge.
- **Food:** Royal Roast, Impossibly Royal Roast.

The catalog uses item IDs 241321, 241324, 241322, 241326, 241304, 241308, 241288,
243734, 243738, 242275 and 255847.
A compact, movable, dismissible window names missing categories and their selected
items. Its height adjusts to the missing list, including wrapped text.
Checks run after login/zone changes, bag updates, selection changes, and enabling
the module. Ready checks, combat ending, and key completion/reset do not trigger checks.
**Check now** also runs a check. Combat immediately hides the reminder; checks and
reminders stay paused throughout an active Mythic+ run, including between pulls
and after reloading inside a key.

Dismissing a reminder silences that same missing list until the next zone
change, selection change, or stock change. Disable the module with its sidebar
checkbox to stop its events and timers while keeping selections.

Run `lua Tests/run.lua` for bag selection and suppression checks. In game,
verify selection persistence after reload, purchasing/using selected items,
dismissing the window, entering combat, and starting/completing/resetting a key.

Known quality variants also count under the same selection: Magisters 241323,
Light's Potential 241309, and Thalassian Phoenix Oil 243733.

Every flask, potion and Enchanting selection accepts both crafting qualities
(small and big diamond) under the same checkbox. Food remains individually selectable.

Each item has a **Minimum** quantity (default 1, whole numbers 1–9999).
Press Enter or leave the field to save. Counts from both crafting qualities add
together. A category is satisfied when any selected item meets its own minimum;
different selected items do not combine their counts. The reminder lists the
required minimum beside each acceptable item.

Use the up/down arrows beside module names to reorder the sidebar. The order is
saved across reloads; moving a module does not enable it or change the selected page.

Consumable names in settings and the missing-items window are clickable item links. Hover for the item tooltip; left-click
to fill the open Blizzard Auction House Buy search field, then start the search.
Outside the Buy view, clicking opens the item tooltip. Modified clicks retain normal
WoW item-link behavior. Custom Auction House addons may handle links differently.

Left-click the Slashik Combat Utils minimap icon to open settings. Left-drag it
around the minimap to reposition it; its position is saved across reloads.

## Beacon Reminder

For Holy Paladins with Beacon of Faith talented, checks your own Beacon of Light
and Beacon of Faith on living party/raid members. Missing spells display separate
bouncing icons at screen center. Solo and dead players are not warned. The module
is enabled by default but only runs live detection for the eligible specialization.
Use its settings page to toggle bouncing, preview icons, and set X/Y position or
scale (press Enter to save). Zero X/Y means screen center.

Combat detection is experimental pending in-game testing: readable aura results
can produce warnings. Offline/out-of-view members are skipped, so missing means
no beacon was found on observable living members; a beacon on a distant player
may still exist. Restricted queries, secret results, or no observable living
members yield **unknown**, not a missing warning. It never infers
combat aura state from a cached pre-combat result. `/scu beacons` reports each
spell as present, missing, unknown, inactive or disabled without exposing secret
data. Test both beacons, a recipient dying, and reapplication during a real fight.

Beacon detection enumerates helpful auras and matches readable spell IDs/names plus
your player caster identity. A potentially secret spell flag alone does not block
the scan. `/scu beacons` also reports the reason when detection is unknown.

## Auto Health Pot

Enable this optional module in `/scu` to create the character macro **SCU Health Pot**.
Drag it from `/macro` onto your action bar once. Each press uses the next item in
its sequence, resetting when leaving combat or after 60 seconds without pressing
the macro (including during combat). Every press restarts that timer; this does
not reset item cooldowns. `/stopcasting` interrupts your current
cast when you press it.

Five selectable entries have up/down priority arrows: Demonic Healthstone (224464),
Healthstone (5512),
Concentrated Silvermoon Health Potion (271884/271883), Silvermoon Health Potion
(241304/241305), and Potent Healing Potion (258138). Both potion qualities are
supported, preferring the higher quality in bags. The sequence includes Healthstone
and at most one potion because the healing potions share a cooldown; their relative
order follows your list. No racial or class spells, mana items or food are included.

Bag changes and settings changes update the macro outside combat. Updates during
combat wait until it ends. A castsequence cannot skip an unavailable/cooling-down
step. Empty bags produce a tooltip-only macro. Existing same-name or manually
edited macros are not overwritten; rename them and click **Update macro**. A free
character macro slot is required. Disabling the module keeps the macro but stops
updates. This module is disabled by default, with all five item choices selected. Demonic Healthstone starts first, including
for existing saved lists; it can then be moved or unchecked.

## Character settings

All module switches and options are saved separately for each character, including
item selections, minimum quantities, priorities, tracker positions, module order,
and minimap button position. On first login after this update, each character
receives a copy of the previous shared settings. Later edits affect only that
character. Existing character settings are preserved on reload.

## Demon Spikes (Vengeance Demon Hunter)

Disabled by default. Enable Demon Spikes in `/scu` separately on each character.
New modules are opt-in; existing saved module choices are preserved.

Uses the curved-line tracker layout: Fury on the left, active Demon Spikes buff
seconds in the middle, and Soul Fragments on the right. Green lines mean active;
red lines bounce when the buff is missing. It runs only for living Vengeance
Demon Hunters and has per-character enable, bounce, combat-only, position, and
scale options. Green/red previews can be dragged with coordinates displayed.

Restricted combat data is displayed without calculations where supported. Gray
lines mean buff presence cannot be confirmed, so no missing-buff bounce is shown.
Add Demon Spikes to Blizzard's buff icon/bar viewer for its countdown fallback.
Soul Fragments use Soul Cleave's display count; unavailable resource values show ?.

## Focus Alert Interrupt

Disabled by default and configured per character in `/scu`. Defaults to the
Auction Window Close sound with Speak a phrase unchecked. Existing saved choices
are preserved. The selected sound is highlighted and marked in the list.
Alerts with a spoken phrase (default text: Interrupt) or a selected sound when an enemy focus begins a cast
or channel and the module considers your interrupt ready. Also checks when focus
changes to an already-casting enemy or your interrupt becomes ready mid-cast.
Includes a Test Alert button, built-in sounds, and LibSharedMedia sounds when that
library is already loaded. Disable the separate FocusAlertInterrupt addon to avoid
duplicate alerts.

Adapted from the installed FocusAlertInterrupt addon. It uses class/spec interrupt
lists, talent adjustments, and cooldown estimates based on observed interrupt
casts when combat cooldown data is restricted. Readiness is not a guarantee of
range or usability; restricted interruptibility may allow alerts for immune casts.
Readable uninterruptible casts and friendly focus units are skipped.

## Battle Ress and Lust

Disabled by default, with warband-wide settings in `/scu`. The enable switch,
visibility, position and scale are shared across characters for this module only.
The first character loaded after upgrading supplies the initial shared settings;
other modules and sidebar ordering remain per-character. Show battle resurrection,
lust, or both. Choose Compact (default) for text inside the icons, or Normal
for the original text beside the icons. This choice is shared across characters.
The compact display stacks two icons vertically: battle-res charges
are inside the upper icon with its recharge timer along the bottom; the lust
countdown is centered inside the lower icon. Uses Rebirth's shared battle-resurrection charge data (including the
next recharge timer) and your own Sated / Exhaustion aura, like BResLustTracker.
The lust icon shows no text when your character has no detected lockout; it does
not promise a group member can cast lust. Outside content with shared charges, only the battle-res icon is shown. Restricted timers show ? rather than guessing readiness.

Includes dungeon, raid, other-zone and combat-only visibility, scale and X/Y
position settings, and a draggable preview with center-relative coordinates.
Closing settings or entering combat ends the preview. No standalone addon is
required; disable BResLustTracker if you do not want duplicate displays.

### Module settings scope

`ModuleConfig.lua` lists each module's `scope` (`character` or `warband`) and
`enabledByDefault`. Settings migration and enable/disable use this metadata;
Battle Ress and Lust is currently the only warband module. Adding another
warband module requires a config entry, not a special case in `SetModuleEnabled`.
Existing shared values are preserved; newly shared modules initialize from the
first character loaded. Unlisted modules remain character-specific and opt-in.

## Ironfur

Guardian Druid only, disabled by default with per-character settings in `/scu`.
Uses the same curved tracker as Demon Spikes: left is Ironfur remaining seconds,
center is Ironfur stacks (0 red, 1 yellow, 2+ green), and right is Rage.
Missing Ironfur bounces the red lines; bouncing can be disabled. Includes scale,
center-relative position, combat-only visibility, and green/yellow/red previews.

Restricted combat stack and timer values are displayed without inspecting them;
colors become gray when the stack threshold cannot be read safely. Track Ironfur
in Blizzard's buff viewer for restricted countdown/stack display. The center
number is white in combat, matching the other tracker numbers. A countdown
reflects Blizzard's Ironfur aura display, not individual stack expiration times.

## Paladin Holy Cursor

Holy Paladin only, disabled by default with per-character settings. Shows a
non-clickable Holy Shock icon with its available charge count beside the cursor when a charge is ready and the
spell is usable. Includes horizontal/vertical cursor offsets, icon size and a
preview that ends on entering combat or closing settings. It does not test a
specific target's range or line of sight.

During combat, restricted charge counts use the spell cooldown duration (ignoring
the global cooldown) and native boolean alpha display; usability has a separate
boolean alpha display. The addon never compares
restricted values or guesses readiness. If the required display API is unavailable
or a query fails, the icon stays hidden. Actual combat behavior needs client testing.

Infusion of Light appears as a separate icon to the left of the cursor while its
native spell-activation overlay is active, with an outlined stack count. Restricted
combat stacks can be mirrored from Blizzard's buff viewer; add Infusion of Light
to that viewer if the count is blank. Unavailable counts stay blank. Both icons share the configured size
and Y offset. Procs stay left and abilities stay right, using the magnitude of the
horizontal offset as distance. Separate Show procs and Show abilities checkboxes
control each category, including previews; both default on when the module is
enabled. These choices are saved per character.
The proc follows Blizzard's screen-overlay events in combat and synchronizes a
readable player aura outside combat. If enabled/reloaded mid-combat with an
already-active proc, it may wait for the next overlay event to appear. No combat
proc state is inferred from restricted aura values.

The Holy cursor ability row prioritizes Holy Shock, then learned Beacon of Virtue, then Divine Toll (375576)
when ready and usable. Beacon occupies the first slot while Holy Shock has no
available charge, and returns to the second slot when Holy Shock is ready. This
selection follows cooldown availability independently of mana usability. Native
opacity gates select fixed icon placements even when combat readiness is opaque.
The Show abilities switch controls both spells; preview shows both in order.
Icon padding controls the gap between ability icons (0–100 pixels, default 8),
independently of the cursor offset and icon size.

The Holy cursor procs row also includes Hand of Divinity and Divine Purpose,
packing toward the cursor in priority order: Infusion, Hand of Divinity, then
Divine Purpose. Inactive buffs leave no gaps; the configured icon padding is
preserved. Fixed alternate placements selected by native alpha also handle
restricted combat activity without inspecting it in Lua. Divine
Purpose follows native proc-overlay events; Hand of Divinity uses permitted
player-aura data or a freshly matched Blizzard buff-viewer item's native active
flag. Add Hand of Divinity to Blizzard's buff viewer for combat tracking if its
direct aura data is restricted. No icon is guessed active without a supported
source. Stack text uses native display counts when available; missing counts
stay blank. Show procs and preview include all three buffs.

Divine Toll closes gaps based on the earlier abilities' cooldown readiness; an unlearned Beacon does not reserve a position. All three are controlled by Show abilities.

Paladin Holy Cursor follows Divine Toll spell replacements: Lightsmith Holy Armaments uses the same last ability slot, with its current icon and cooldown.

## Cursor Tracking

An opt-in, per-character module for every class. Open `/scu`, enable Cursor Tracking,
and select its page. The icon catalogue comes from Blizzard's Cooldown Manager.
Search and drag tiles into the right-of-cursor row, or click to add. Drag onto an
existing tile to insert before it; right-click to remove. Up to six entries are
supported, nearest first, with native combat-safe gap closing. Abilities display
when cooldown/charges permit casting (ignoring the GCD); buffs display while active.
This mode does not test target range, line of sight, or resources. Combat buffs
must be available in Blizzard's buff viewer. Unknown sources hide instead of
assuming readiness. Item/equipment entries without spell IDs are excluded.
Selections remain saved across spec changes, with unavailable entries suppressed.
Size, padding, offsets, counts and previews are configurable. Preview stops on
combat or when settings close. Catalogue discovery never changes Blizzard's layout.

## Healing Spheres

Brewmaster-only and opt-in per character. Shows Gift of the Ox's Healing Sphere
count in the center of the curved tracker, only while Expel Harm (322101) is ready
and usable. The green curves remain visible while it recharges. The right side shows Expel Harm's cooldown while recharging; the left stays empty. There is no bouncing. The count uses Expel Harm's native action display; keep the
spell on an action bar. If unavailable, the spell cast count is tried; unknown data
stays blank. Restricted counts and readiness are forwarded to native display APIs.
Includes scale, center-relative position, draggable preview and combat-only visibility.
In-game verification is needed for the sphere count in your current client.

## Resource Overcap

Paladins warn at 5 Holy Power; Warriors and Druids at 100 Rage, Demon Hunters
at 100 Fury, and Death Knights at 100 Runic Power. Druid Rage is checked only
while Rage is the active resource (Bear Form), and Demon Hunters only while Fury
is active. Disabled by default, with per-character settings. Choose text, sound,
or both. Text defaults to red “Overcapping resources”, with editable wording,
font size, color and center-relative position. Optional smooth bouncing (off by
default) moves only the text, preserving its saved position. Preview allows dragging the text.
The default sound is Alarm. The sound plays once on reaching the class threshold and rearms when power falls below it. Selecting
a sound previews it immediately; the picker includes the same built-in and loaded
LibSharedMedia sounds as Focus Alert Interrupt, independently of that module.
Restricted power uses a native threshold curve to control text visibility without inspecting the value. Automatic sounds require readable power; unavailable power or maximum values suppress warnings.
Preview stops on combat entry, death, closing settings or disabling the module.

## Protection Warrior

Protection Warrior only, disabled by default with per-character settings. Brown
curves, Ignore Pain's native displayed count in the middle, buff duration on the
right, and Shield Block buff duration on the left. This count can represent shield strength rather than casts;
the module never estimates cast stacks or absorb amounts. Add Ignore Pain to
Blizzard's buff viewer for restricted combat count/timer data. Unknown values show
? or a blank timer. Includes scale, position, combat-only visibility and movable preview.

Protection Warrior also displays Shield Block buff seconds on the left. Add Shield Block to Blizzard's buff viewer for restricted combat timers. Existing Ignore Pain settings are preserved.

Protection Warrior shows a small Impending Victory icon below the center count when learned, ready and usable (ignoring the global cooldown). Its per-character checkbox defaults on; preview also shows the icon. Native alpha gates handle restricted combat cooldown/usability values.

Impending Victory plays Alarm once when readable readiness/usability becomes available, rearming when unavailable. Preview is silent. Restricted combat states remain visual only.
