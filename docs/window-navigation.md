# Navigating windows without the mouse

Keys: `⌃` Control, `⌥` Option, `⌘` Command.

**Rectangle** moves and resizes the current window. **macOS** switches between windows.
For the rest of macOS and browsers, see [keyboard-handbook.md](keyboard-handbook.md).

## Move and resize (Rectangle)

| Window goes to | Keys |
|---|---|
| Left half | `⌃⌥H` |
| Bottom half | `⌃⌥J` |
| Top half | `⌃⌥K` |
| Right half | `⌃⌥L` |
| Top left corner | `⌃⌥U` |
| Top right corner | `⌃⌥I` |
| Bottom left corner | `⌃⌥N` |
| Bottom right corner | `⌃⌥M` |
| Left, centre, right third | `⌃⌥D`, `⌃⌥F`, `⌃⌥G` |
| Left two thirds | `⌃⌥E` |
| Right two thirds | `⌃⌥T` |
| Maximise | `⌃⌥Return` |
| Centre | `⌃⌥C` |
| Back to where it was | `⌃⌥Delete` |
| Next screen | `⌃⌥⌘L` |
| Previous screen | `⌃⌥⌘H` |

Corners sit like this:

```
┌─────────┬─────────┐
│    U    │    I    │
├─────────┼─────────┤
│    N    │    M    │
└─────────┴─────────┘
```

## Switch focus (macOS)

| To | Keys |
|---|---|
| Switch app | `⌘Tab` (hold `⌘`, tap `Tab`) |
| Go back through apps | `⌘⇧Tab` |
| Next window of the same app | `⌘` + `` ` `` (see below for a Czech layout) |
| Open or jump to an app by name | `⌘Space`, type the name, `Return` |
| See all windows | `⌃↑` (Mission Control). Picking one is awkward by keyboard |
| Hide the current app | `⌘H` |
| Minimise the current window | `⌘M` |
| Close the current window | `⌘W` |
| Quit the current app | `⌘Q` |

While holding `⌘` in the `⌘Tab` switcher, `Q` quits the highlighted app and `H` hides it.

**Czech layout:** the "same app" key may differ. Check or change it in System Settings →
Keyboard → Keyboard Shortcuts → Keyboard → **Move focus to next window**.

There is no "focus the window to the left" shortcut in this setup.

## Common layouts

**Two apps side by side**

1. Go to the first app, press `⌃⌥H`.
2. `⌘Tab` to the second, press `⌃⌥L`.

**One large, one narrow**

1. First app: `⌃⌥E` (left two thirds).
2. Second app: `⌃⌥G` (right third).

**One on top of two**

1. First app: `⌃⌥K`.
2. Second: `⌃⌥N`. Third: `⌃⌥M`.

## Inside the terminal (tmux and Neovim)

These move between panes and splits, not macOS windows.

| To | Keys |
|---|---|
| Move to the pane or split next door | left `⌥` + `h` `j` `k` `l` |
| Split a tmux pane side by side | `Ctrl+a`, then `\|` |
| Split a tmux pane top and bottom | `Ctrl+a`, then `-` |
| Resize a tmux pane | `Ctrl+a`, then `H` `J` `K` `L` |
| Jump to another project | `Ctrl+a`, then `f` |

## If something doesn't work

| Problem | Try |
|---|---|
| No window moves | Allow Rectangle in System Settings → Privacy & Security → Accessibility |
| Shortcuts differ from this page | Run `./setup/rectangle-config.sh` |
| One app ignores a shortcut or does something else | The app may use the same keys. Change it in `config/rectangle.conf`, then run the script |
| Windows move aside when you switch apps | Check that Stage Manager is off in Control Centre |

To change a shortcut, edit `config/rectangle.conf`, run the script and update this page.
