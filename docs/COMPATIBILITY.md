# App compatibility

Nogrammerly works in another app only as well as that app describes its text to the operating system (macOS Accessibility, Windows UI Automation). This list says what has actually been checked, and by whom. If an app isn't listed, nobody has reported on it yet.

**Tried it in an app?** [Send a compatibility report](https://github.com/gaurabh-pei/nogrammerly/issues/new?template=app_compatibility.yml). Reports that say "it works" are as useful as bug reports.

Legend: ✅ works · ⚠️ works with a workaround or partly · ❌ doesn't work yet · ❓ not tested yet

## 🍎 Mac

| App | Underlines | Replace | Rewrite | Notes | Source |
|---|---|---|---|---|---|
| TextEdit | ✅ | ✅ | ✅ | The reference app for end-to-end testing. | Maintainer |
| Slack (4.53) | ✅ | ✅ | ✅ | From 1.5.2, underlines in the right place, including across paragraphs and wrapped lines. Slack reports an empty rectangle for the message box as a whole, so Nogrammerly asks each paragraph for its own position ([#25](https://github.com/gaurabh-pei/nogrammerly/issues/25)). The field button, fixes (⌘Z works) and rewrites already worked. | Maintainer, 12 Dec 2026 |
| Terminal | n/a | n/a | n/a | Read-only scrollback is skipped on purpose. | Maintainer |
| Microsoft Teams | ❓ | ❓ | ❓ | Help wanted: [#17](https://github.com/gaurabh-pei/nogrammerly/issues/17) | |
| Microsoft Outlook (16.115) | ✅ | ✅ | ✅ | Underlines in the right place; right-click › Replace, ⌘Z and Rewrite sentence work. Harper flags names and place names in signatures ([#26](https://github.com/gaurabh-pei/nogrammerly/issues/26)). | Maintainer, 1 Dec 2026 |
| Apple Mail | ✅ | ✅ | ✅ | From the next release: underlines in the right place in a new message; right-click › Replace and Rewrite sentence (preview, then Accept) work. The message body is an editable web view, read through text markers ([#35](https://github.com/gaurabh-pei/nogrammerly/issues/35)). | Maintainer, 12 Dec 2026 |
| Notes | ✅ | ✅ | ✅ | Underlines in the right place; right-click › Replace and Rewrite sentence (preview, then Accept) work. | Maintainer, 12 Dec 2026 |
| Zoom (chat) | ❓ | ❓ | ❓ | | |
| Google Chrome | ✅ | ✅ | ❓ | From 1.5.1: underlines in the right place, right-click › Replace and ⌘Z work. Earlier versions didn't see Chrome's text fields at all ([#21](https://github.com/gaurabh-pei/nogrammerly/issues/21)). | Maintainer, 1 Dec 2026 |
| Brave, Arc, Edge, Vivaldi, Opera | ❓ | ❓ | ❓ | Chromium browsers, handled the same way as Chrome from 1.5.1 but not tested yet. | Brave was reported in [Discussion #2](https://github.com/gaurabh-pei/nogrammerly/discussions/2) |
| Safari | ✅ | ✅ | ❓ | Tested in a web page text area: underlines in the right place, right-click › Replace and ⌘Z work. Since [#27](https://github.com/gaurabh-pei/nogrammerly/issues/27), the field button stays off the address bar and search fields (checked against Safari's Accessibility tree; not yet re-tested by focusing the address bar). | Maintainer, 1 Dec 2026 |
| Sublime Text | ❓ | ❓ | ❓ | | |
| Discord, VS Code | ❓ | ❓ | ❓ | Electron, so they should behave like Slack. | |

If underlines are missing but the field button shows a count, the app reports its text but not where the text is on screen. You can still apply every suggestion from the field button or the ✦ menu-bar icon.

## 🪟 Windows

| App | Underlines | Replace | Rewrite | Notes | Source |
|---|---|---|---|---|---|
| Notepad | ⚠️ | ✅ | ❓ | A live UI Automation test in CI reads the text, finds where it is on screen and replaces it. It doesn't check the drawn underlines. Rewrite uses Phi Silica on a Copilot+ PC and built-in rules otherwise; neither is confirmed in Notepad yet. | CI |
| WordCraft | ❌ | ❌ | ❌ | | [Discussion #4](https://github.com/gaurabh-pei/nogrammerly/discussions/4) |
| Microsoft Teams | ❓ | ❓ | ❓ | Help wanted: [#22](https://github.com/gaurabh-pei/nogrammerly/issues/22) | |
| Outlook (new and classic) | ❓ | ❓ | ❓ | Help wanted: [#22](https://github.com/gaurabh-pei/nogrammerly/issues/22) | |
| Word | ❓ | ❓ | ❓ | Help wanted: [#22](https://github.com/gaurabh-pei/nogrammerly/issues/22) | |
| Slack | ❓ | ❓ | ❓ | Help wanted: [#22](https://github.com/gaurabh-pei/nogrammerly/issues/22) | |

## 📱 iPhone and iPad

The keyboard works in any app that allows third-party keyboards. iOS always switches to the system keyboard for password and phone-number fields, and some apps block third-party keyboards altogether.

| App | Fix chips | Rewrite | Notes | Source |
|---|---|---|---|---|
| Nogrammerly editor | ✅ | ✅ | | Maintainer, real iPhone 15 Pro |
| Messages, Mail, Notes, Slack, WhatsApp | ❓ | ❓ | Some apps share only the current paragraph with keyboards. | |
