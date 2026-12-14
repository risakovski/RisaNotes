# Risa Notes

**A simple notebook inside World of Warcraft.** Keep your boss mechanics, lust
and battle-res assignments, consumable checklists and reminders in one window
that looks and works like the game's own macro editor.

Type **`/risanotes`** or **`/notes`** to open it. Type it again to close it.

## Features

- **Categories** to sort your notes (for example Raiding, Mythic+, Professions)
- **Multiple notes** per category, with plain multiline text, copy and paste
- **Shared across your characters** on the same account
- **No lost edits:** you're asked before unsaved changes are thrown away
- **Fits your screen:** drag it, resize it, and scale it from 60% to 150%
- **Lightweight:** no other addons required, and nothing runs while it's closed

## Getting started

1. Type `/risanotes`.
2. Click **New Note**.
3. Give it a title, write your text, and click **Save**.

To add a category, click **+** next to the category list. To rename or delete
the current category, click the **gear** button.

## Commands

| Command | What it does |
|---|---|
| `/risanotes` or `/notes` | Open or close the window |
| `/risanotes scale 0.8` | Set the window size to 80% (60% to 150%) |
| `/risanotes reset` | Put the window back to its default size and place. Your notes are kept. |
| `/risanotes help` | Show this list in chat |

You can also change the scale with the **-** and **+** buttons at the top of the
window. Click the percentage to go back to 100%.

## Installing

**CurseForge app:** search for *Risa Notes* and click **Install**.

**By hand:**

1. Download the addon and unzip it.
2. Copy the `RisaNotes` folder into
   `World of Warcraft\_retail_\Interface\AddOns\`
3. Restart the game.

For World of Warcraft Retail (Midnight, 12.1.7).

## Questions

**Where are my notes stored?**
On your computer, in your WoW `WTF` folder, in a file called `RisaNotes.lua`
under `SavedVariables`. Nothing is sent anywhere.

**When are they written to disk?**
World of Warcraft saves addon data when you log out, exit the game or type
`/reload`. If the game crashes, changes made since the last of those are lost.
After writing something important, `/reload` makes sure it's stored.

**What if I log out without pressing Save?**
Your unfinished text is kept and shown again next time, still unsaved.

**What if another addon uses `/notes`?**
With Details!, `/notes` opens Risa Notes, while `/note` and `/notepad` still open
the Details! note editor. Another notes addon that uses `/notes` keeps it;
`/risanotes` always works.

**Can I send notes to other players?**
No. Risa Notes is a personal notebook.

**Does it work with ElvUI or EllesmereUI?**
It picks up their look automatically. ElvUI styling is new and less tested, so
please report anything that looks wrong. In EllesmereUI you can turn it off
under *Blizzard Skins+ > Window Skins > Third-Party Addons*.

## Feedback and bugs

Please [open an issue](https://github.com/risakovski/RisaNotes/issues) and
include what you were doing and any error message.
