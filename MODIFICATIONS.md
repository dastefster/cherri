# Changes from the original Cherri

This is a modified build of [Cherri](https://github.com/electrikmilk/cherri), used in the iOS app Cherri Shortcuts. Cherri is made by the Cherri developers ([electrikmilk](https://github.com/electrikmilk) and contributors), who don't make or maintain this build.

The changes were made by Stefan Hottel. They started from Cherri commit `a66db15` (September 30, 2026) and are under the same license, the GNU General Public License, version 2. See [LICENSE](LICENSE). The Git history has every change with its date.

Every changed file also says so at the top.

## Changed files

| File | First changed | Last changed |
|---|---|---|
| `action.go` | 2026-10-11 | 2027-01-01 |
| `actions/a11y.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/basic.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/calendar.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/contacts.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/device.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/documents.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/images.cherri` | 2026-10-15 | 2027-01-01 |
| `actions/intelligence.cherri` | 2026-10-15 | 2026-12-15 |
| `actions/location.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/mac.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/media.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/music.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/photos.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/settings.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/sharing.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/shortcuts.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/text.cherri` | 2026-10-15 | 2026-12-25 |
| `actions/web.cherri` | 2026-10-15 | 2026-12-25 |
| `actions_std.go` | 2026-10-15 | 2027-01-01 |
| `automations.go` | 2026-10-15 | 2027-01-01 |
| `cherri_test.go` | 2026-10-15 | 2026-12-06 |
| `copy_paste.go` | 2026-10-15 | 2027-01-01 |
| `decompile.go` | 2026-10-14 | 2027-01-01 |
| `functions.go` | 2026-10-15 | 2027-01-01 |
| `includes.go` | 2026-10-15 | 2027-01-01 |
| `output.go` | 2026-10-15 | 2027-01-01 |
| `parser.go` | 2026-10-12 | 2027-01-01 |
| `raw_actions.go` | 2026-10-15 | 2026-12-25 |
| `shortcut.go` | 2026-10-15 | 2026-12-25 |
| `shortcutgen.go` | 2026-10-11 | 2026-12-25 |
| `signing.go` | 2026-10-15 | 2027-01-01 |
| `tests/ai.cherri` | 2026-10-15 | 2026-12-15 |
| `tests/arrays.cherri` | 2026-10-15 | 2026-10-17 |
| `tests/conditionals.cherri` | 2026-10-15 | 2026-12-16 |
| `tests/standard.cherri` | 2026-10-15 | 2026-10-17 |
| `tests/text.cherri` | 2026-10-15 | 2026-10-21 |
| `tests/toggle-set.cherri` | 2026-10-15 | 2026-12-16 |
| `tests/web.cherri` | 2026-10-15 | 2026-10-21 |
| `token.go` | 2026-10-15 | 2026-12-16 |
| `toolkit.go` | 2026-10-15 | 2027-01-01 |
| `variables.go` | 2026-10-15 | 2026-12-20 |

## New files

| File | Added |
|---|---|
| `actions_cherriapp.go` | 2026-12-02 |
| `actions_claude.go` | 2027-01-01 |
| `actions_craft.go` | 2026-10-16 |
| `actions_menubox.go` | 2026-10-13 |
| `actions_messages.go` | 2026-10-15 |
| `actions_photos.go` | 2026-10-16 |
| `actions_pythonista.go` | 2026-10-15 |
| `actions_reminders.go` | 2026-10-16 |
| `actions_scriptable.go` | 2026-10-15 |
| `actions_sindresorhus.go` | 2026-10-11 |
| `alarmtrigger.go` | 2026-12-25 |
| `apptrigger.go` | 2026-12-25 |
| `conditiontrigger.go` | 2026-12-25 |
| `contactcard.go` | 2026-12-25 |
| `contentfilter.go` | 2026-12-25 |
| `focus.go` | 2026-12-25 |
| `locationtrigger.go` | 2026-12-25 |
| `notificationtrigger.go` | 2026-12-25 |
| `soundtrigger.go` | 2026-12-25 |
| `tests/actions-app.cherri` | 2026-10-21 |
| `tests/books.cherri` | 2026-10-21 |
| `tests/cherri-app.cherri` | 2026-12-02 |
| `tests/claude.cherri` | 2027-01-01 |
| `tests/craft.cherri` | 2026-10-16 |
| `tests/device.cherri` | 2026-11-07 |
| `tests/mac-windows.cherri` | 2026-10-21 |
| `tests/menu-box-sets.cherri` | 2026-10-14 |
| `tests/menu-box.cherri` | 2026-10-13 |
| `tests/messages.cherri` | 2026-10-15 |
| `tests/photos.cherri` | 2026-10-16 |
| `tests/pythonista.cherri` | 2026-10-15 |
| `tests/reminders.cherri` | 2026-10-16 |
| `tests/scriptable.cherri` | 2026-10-15 |
| `tests/stress-test-2.cherri` | 2026-10-11 |
| `timetrigger.go` | 2026-12-25 |
| `timezone_darwin.go` | 2026-12-25 |
| `timezone_other.go` | 2026-12-25 |
| `wallettrigger.go` | 2026-12-25 |
