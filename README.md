<img src="assets/logo.png" alt="Friends List Forever logo" width="128" align="right">

# Friends List Forever

A World of Warcraft addon that shows your online friends in a small panel you can move anywhere on screen. It's built for WoW Forever and also loads on Retail and Classic Era.

## Features

- **Online friends at a glance.** Lists your online character friends and Battle.net friends, with class colors and AFK/DND tags. The panel can grow and shrink to fit your friends list, or you can drag its corner to a fixed size and scroll. The background and the text each have their own opacity setting, and the panel remembers where you put it.
- **Text colors.** Make names and group headings brighter or darker, choose the second line's color (grey, light grey, white or a dimmer version of the name's color) and brightness, and color group headings gold (or your EllesmereUI accent), white or your own class color.
- **FriendGroups support.** If you use the FriendGroups addon, friends are shown under the same groups, in the same order, with each group's friends indented under its heading beside a thin line. Click a group heading to collapse it, or right-click it to hide that group. A friend in a hidden group still shows under their other groups. You can also cap how many members each group lists, with a "Show N more" line to see the rest.
- **Guild group.** Optionally list your online guild members under a group named after your guild, after your friends, with or without FriendGroups.
- **Two-line names.** Choose what each friend's two lines show: character name, real name, FriendGroups nickname or BattleTag on top, with up to two fallbacks for friends who don't have your first choice (for example real name, then nickname, then BattleTag). The character name is always the last fallback. The second line can also show their location, their level, race and class (all together, level and class, or just the level or class), or their other FriendGroups groups, plus one more of these as additional info, shown as "second line - additional info". The name line can also end with the friend's level, as "Name [60]".
- **Icons.** Optional icons at the end of each name show the game a friend is playing (WoW Forever, Retail, Classic or another Blizzard game), their WoW Forever ruleset (PvP, RP or RP-PvP), their faction and their class. Each one has its own setting, and all are off to start with.
- **Filters.** Narrow the list by friend type (character or Battle.net friends), game (everything except mobile, any WoW, or the same version as you), WoW Forever ruleset, faction, level (max level only) and status (hide AFK and/or DND friends). Each filter shows everyone until you change it.
- **Configurable clicks.** Left-click inspects a friend by default. Right-click opens a menu to whisper, invite or inspect. Either click can be set to any of these.
- **EllesmereUI support.** With [EllesmereUI](https://www.curseforge.com/wow/addons/ellesmereui) installed, the panel uses your EllesmereUI theme and the settings also appear in the EllesmereUI options window.

## Installing

The easiest way is the CurseForge app: search for Friends List Forever and install it. To install it by hand instead:

1. Open the [latest release](https://github.com/craig-day/friends-list-forever/releases/latest) and download the `FriendsListForever-<version>.zip` file under **Assets**. (Not "Source code": that's the project's files, not the packaged addon.)
2. Open the ZIP. It contains one folder, **`FriendsListForever`**.
3. Copy the `FriendsListForever` folder into your AddOns folder for the version of WoW you play:

   | Game version | AddOns folder |
   |---|---|
   | WoW Forever | `World of Warcraft\_forever_\Interface\AddOns` |
   | Retail | `World of Warcraft\_retail_\Interface\AddOns` |
   | Classic Era | `World of Warcraft\_classic_era_\Interface\AddOns` |

   The `World of Warcraft` folder is wherever Battle.net installed the game, for example `C:\Program Files (x86)\World of Warcraft`. In the Battle.net app you can find it with the gear icon next to the Play button, then **Show in Explorer**.

   When you're done, the addon's files should be at `...\Interface\AddOns\FriendsListForever\FriendsListForever.toc`. If you end up with `FriendsListForever\FriendsListForever\...`, WoW won't find it: move the inner `FriendsListForever` folder up so it sits directly in `AddOns`.

4. Start WoW, or type `/reload` if you're already in game. If the addon list on the character screen says it's out of date, tick **Load out of date AddOns**.

To update, delete the old `FriendsListForever` folder and repeat these steps.

## Using it

Type `/flf` to show or hide the panel. Drag it by its title or any row to move it. By default the panel fits the list in both directions, so there's nothing to drag and the grip is hidden. In the settings, **Fit height to friends list** and **Fit width to longest line** control which sizes follow the list; turn either off to set that size yourself with the grip in the panel's bottom-right corner, and a list taller than the panel scrolls with the mouse wheel.

| Command | What it does |
|---|---|
| `/flf` | Show or hide the panel |
| `/flf options` | Open the settings |
| `/flf lock` / `/flf unlock` | Stop or allow moving and resizing the panel |
| `/flf bnet` | Show or hide Battle.net friends (switches the Friend type filter) |
| `/flf groups` | Turn FriendGroups grouping on or off |
| `/flf unhide` | Show all hidden groups again (or `/flf unhide <group>` for one) |
| `/flf reset` | Move the panel back to the middle of the screen at its original size |

All settings are in **Game Menu → Options → AddOns → Friends List Forever**, with the filters on its **Filters** sub-page, and in the EllesmereUI options window if you use EllesmereUI. To bring back hidden groups, use **Show hidden groups** in the game's Options, untick them on the EllesmereUI Groups page, or type `/flf unhide`.

**About inspecting:** WoW only lets addons inspect players who are nearby and in your group, or who you have targeted or focused. For anyone else, the panel tells you in chat why it can't inspect them.

## Releasing (for maintainers)

Pushing a version tag builds the addon ZIP and publishes it to CurseForge and to GitHub Releases, using the [BigWigs packager](https://github.com/BigWigsMods/packager). The changelog is made from the commits since the previous tag.

```
git tag -a v1.1.0 -m "v1.1.0"
git push origin v1.1.0
```

The CurseForge upload needs a `CF_API_KEY` repository secret holding a CurseForge API token. The project's ID is set in `FriendsListForever.toc` as `## X-Curse-Project-ID`.

## Reporting problems

Open an issue on this repository. To see Lua errors in game, type `/console scriptErrors 1` and include the error text in your report.

## License

[MIT](LICENSE), except the WoW Forever icon (`Textures/Forever.tga`, from `assets/forever.png`), which isn't this project's own artwork and isn't covered by that license. The ruleset icons are this project's own, drawn in `assets/icons` and built with `scripts/make-textures.ps1`.
