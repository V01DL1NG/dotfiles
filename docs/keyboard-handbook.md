# macOS by keyboard only

Keys: `⌘` Command, `⌥` Option, `⌃` Control, `⇧` Shift. `fn` is also the Globe key.

These are the usual default shortcuts. They have not all been tried on this Mac, and they
can differ between macOS versions, apps and keyboard layouts.

## Five things to learn first

| To | Keys |
|---|---|
| Open an app, file or setting by name | `⌘Space`, type, `Return` |
| Run any menu command by name | `⌘⇧/` (Help menu), type, pick with arrows, `Return` |
| Switch app | `⌘Tab` |
| Move between buttons and fields | `Tab`, `⇧Tab`; `Space` presses the highlighted one |
| Get out of a menu, dialog or search | `Esc` |

An app's menus show the shortcut next to each command, as it works on your layout.

**Czech layout:** shortcuts that use `/` `[` `]` `\` `` ` `` or number keys may differ. If
one does nothing, look it up in the app's menu, or change it in System Settings →
Keyboard → Keyboard Shortcuts.

## Settings that make this work

| Setting | Where | What it gives |
|---|---|---|
| **Keyboard navigation** | System Settings → Keyboard | `Tab` reaches buttons and other controls, not only text fields |
| **Full Keyboard Access** | System Settings → Accessibility → Keyboard | Reaches much more of the screen. `Tab` then `H` lists its commands. It adds its own shortcuts, so check yours still work |
| **Mouse Keys** | System Settings → Accessibility → Pointer Control | Last resort: the keyboard moves the pointer |

On many keyboards the `F` keys below need `fn` as well.

## Menu bar, Dock and system

| To | Keys |
|---|---|
| Focus the menu bar | `⌃F2`, then arrows and `Return` |
| Focus the Dock | `⌃F3`, then arrows and `Return` |
| Focus a window's toolbar | `⌃F5` |
| Focus the status icons at the top right | `⌃F8` |
| Control Centre | `fn C` |
| Notification Centre | `fn N` |
| Mission Control | `⌃↑` |
| This app's windows | `⌃↓` |
| Previous or next desktop | `⌃←`, `⌃→` |
| Open this app's settings | `⌘,` |
| Lock the screen | `⌃⌘Q` |
| Force quit an app | `⌘⌥Esc` |
| Emoji and symbols | `⌃⌘Space` |
| Screenshot of the whole screen | `⌘⇧3` |
| Screenshot and recording panel | `⌘⇧5` |

## Windows and apps

Moving, resizing and switching windows has its own page:
[window-navigation.md](window-navigation.md).

## Dialogs

| To | Keys |
|---|---|
| Press the default (highlighted) button | `Return` |
| Cancel | `Esc` or `⌘.` |
| Move between controls | `Tab`, `⇧Tab` |
| Press the focused control | `Space` |
| Don't save, in many save dialogs | `⌘D` or `⌘Delete` |
| Type a folder path in an open or save dialog | `⌘⇧G` or `/` |

Read the dialog before pressing `Return`: the default button may not be the safe one.

## Finder

| To | Keys |
|---|---|
| New window | `⌘N` |
| Select a file | arrows, or type the start of its name |
| Open | `⌘↓` or `⌘O` |
| Go to the parent folder | `⌘↑` |
| Back, forward | `⌘[`, `⌘]` |
| Preview without opening | `Space` |
| Rename | `Return` |
| Go to a path | `⌘⇧G` |
| Home, Desktop, Applications | `⌘⇧H`, `⌘⇧D`, `⌘⇧A` |
| Downloads | `⌥⌘L` |
| Show hidden files | `⌘⇧.` |
| Icon, list, column, gallery view | `⌘1` to `⌘4` |
| Search | `⌘F` |
| Copy, then paste a copy | `⌘C`, `⌘V` |
| Copy, then **move** here | `⌘C`, `⌥⌘V` |
| New folder | `⌘⇧N` |
| Move to the Bin | `⌘Delete` |

## Typing and editing text

In most macOS apps. Terminals work differently.

| To | Keys |
|---|---|
| Move by word | `⌥←`, `⌥→` |
| Start or end of line | `⌘←`, `⌘→` |
| Start or end of document | `⌘↑`, `⌘↓` |
| Select while moving | add `⇧` |
| Delete a word, or to the line start | `⌥Delete`, `⌘Delete` |
| Delete forward | `fn Delete` |
| Undo, redo | `⌘Z`, `⌘⇧Z` |
| Paste without formatting, in many apps | `⌥⇧⌘V` |

## Browsers

### Tabs and windows

| To | Brave, Chrome | Safari | Firefox |
|---|---|---|---|
| New tab, close tab | `⌘T`, `⌘W` | same | same |
| Reopen a closed tab | `⌘⇧T` | same | same |
| Next, previous tab | `⌃Tab`, `⌃⇧Tab` | same | same |
| Go to tab 1–8 | `⌘1`–`⌘8` | same, if enabled in Safari's Tabs settings | same |
| Search open tabs | `⌘⇧A` | `⌘⇧\` shows the overview | type `%` and a space in the address bar |
| New window | `⌘N` | same | same |
| Private window | `⌘⇧N` | `⌘⇧N` | `⌘⇧P` |

### Pages

| To | Keys |
|---|---|
| Address and search bar | `⌘L` |
| Reload | `⌘R` |
| Stop loading | `Esc` |
| Back, forward | `⌘[`, `⌘]` (or `⌘←`, `⌘→` outside a text field) |
| Find on the page, next, previous | `⌘F`, `⌘G`, `⌘⇧G` |
| Scroll a screen down, up | `Space`, `⇧Space` |
| Top, bottom | `⌘↑`, `⌘↓` |
| Zoom in, out, reset | `⌘+`, `⌘-`, `⌘0` |
| Bookmark this page | `⌘D` |

### Clicking links and buttons

- `Tab` and `⇧Tab` move through the page. `Return` opens a link; `⌘Return` usually opens
  it in a new tab. `Space` presses buttons and ticks boxes.
- **Safari:** use `⌥Tab` to include links, or turn on **Press Tab to highlight each item
  on a webpage** in Settings → Advanced.
- **Brave and Chrome shortcut:** `⌘F`, type some of the link's text, press `Esc`, then
  `Return`. This works for many text links.
- If focus is stuck in the address bar, press `Tab` until it reaches the page. `⌘L` goes
  back to the bar.

An extension such as Vimium puts a letter on every link. It is not installed by these
dotfiles. Such an extension needs access to the pages you visit, including signed-in ones,
so decide whether you trust it first.

## Media

| To | Keys |
|---|---|
| Play/pause, next, previous | the media keys on the keyboard |
| Controls for Spotify and Apple Music in tmux | `Ctrl+a`, then `P` |

## Terminal, tmux and Neovim

Panes and splits are covered in [window-navigation.md](window-navigation.md), and the
tools themselves in [HANDBOOK.md](HANDBOOK.md). In the iTerm2 profiles from these
dotfiles, left `⌥` acts as Alt and right `⌥` types characters as usual.

## When you are stuck

1. `Esc`, to close whatever is open.
2. `⌘⇧/`, to search the app's menus.
3. `⌘Tab` or `⌘Space`, to get to another app.
4. `⌘⌥Esc`, if the app has stopped responding.
