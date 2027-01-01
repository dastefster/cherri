// ===================================
// Documentation
// v0.0.26 BUILD 2027-01-01 04:52
// In-app reference for everything Cherri Shortcuts does: the editor, the Actions picker, Compile, Export, building with AI, automations, Find actions, third-party app actions, the app's own Shortcuts actions and the Shortcut Log, Settings, and what stays on your device. Content lives in the docTopics array so it can be edited without touching layout code.
// dev by @dastefster 🍒🔨
// ===================================

import SwiftUI

// ===================================
// DOCUMENTATION CONTENT
// ===================================

let docTopics: [GuideSection] = [
    GuideSection(id: "overview", title: "What Cherri Shortcuts does", symbol: "sparkles", blocks: [
        .text("Cherri Shortcuts lets you build Apple Shortcuts by writing code instead of dragging blocks. You write in **Cherri**, a language made for Shortcuts, and the app turns it into a real shortcut you can add to your library and run like any other."),
        .text("Everything runs from one screen: an editor, an **Actions** button, **Compile**, **Export** and **Import**."),
        .tip("New to Cherri? The Guide has a short tour of the language. This documentation covers what the app itself can do."),
    ]),
    GuideSection(id: "editor", title: "The editor", symbol: "square.and.pencil", blocks: [
        .text("Type Cherri code directly into the editor. It saves automatically on your device, so closing or force-quitting the app never loses your work."),
        .text("**Syntax highlighting** colors your code as you type: comments, strings, numbers, keywords (shown in bold), variables, actions and type names each get their own color. It also colors names you declare, like constants and loop variables, and anything in braces inside a string."),
        .text("Actions and values you insert from the Actions picker land **at your cursor**, so tap in the editor first to choose the spot."),
        .tip("Colors and font are set in Settings, under Appearance."),
    ]),
    GuideSection(id: "picker", title: "The Actions picker", symbol: "list.bullet.rectangle", blocks: [
        .text("Tap **Actions** to open every action Cherri Shortcuts knows, grouped into categories the way Shortcuts groups them. Use the search field to find one by name or description."),
        .text("**Tap an action** to open its form. Each parameter is a field in plain words, marked **required** or **optional**. Options become menus, yes/no values become an On/Off menu, and anything that takes a variable gets a small menu button next to the field."),
        .text("**The variable menu** lists the variables and constants in your code, newest first, plus Cherri's built-ins: `ShortcutInput`, `Clipboard`, `CurrentDate` and `Device`."),
        .text("**Your code** at the bottom of the form is a live preview of what will be inserted. Leave an optional field empty and it's skipped for you. If a required field is empty, a placeholder is inserted that you can edit afterwards."),
        .text("Tap **Insert** to add it at your cursor. Actions with no parameters are inserted as soon as you tap them."),
        .text("**Quick Add:** swipe left on an action and tap **Quick Add** to drop in starter code without opening the form."),
        .text("**Favorites:** swipe right on an action and tap **Favorite**, or press and hold it, to star it. The **Favorites** card at the top opens them. Tap **Edit Favorites** to drag them into your own order or remove one."),
        .text("**Automations**, at the top of the list, has every trigger that can start a shortcut by itself. **Find actions** open a form for their filters. Both have their own page here."),
        .text("**Choosing an app.** Actions and triggers that need an app let you search Apple's apps and the App Store by name. The app can't see which ones you have. One that isn't installed shows up blank in Shortcuts and won't work."),
        .text("**The i button** opens the action's help: its signature, what it does, any iOS or app requirements, and every parameter with its type and default. Tap an allowed value to insert it at your cursor."),
        .text("**Show cancel button:** the Alert action has a switch that adds a Cancel button. It's written as `confirm` in your code instead of `alert`."),
    ]),
    GuideSection(id: "compile", title: "Compile", symbol: "hammer", blocks: [
        .text("**Compile** checks your code and builds the shortcut. It runs entirely on your device and sends nothing anywhere, so it works offline."),
        .text("If it works, you'll see how big the finished shortcut is. If not, the important error appears in red under the editor."),
        .text("Tap **Show details** for the full compiler output, or **Copy full message** to copy everything, which is handy for asking for help."),
        .tip("Compile as you go. Small steps make errors easy to spot."),
    ]),
    GuideSection(id: "export", title: "Export", symbol: "square.and.arrow.up", blocks: [
        .text("**Export** compiles your code, gets the shortcut signed, and opens the share sheet. iOS only accepts signed shortcuts, and signing is done either by the app's signing server (the default) or, if you set up Cherri Helper, on your own Mac. Export needs an internet connection."),
        .text("In the share sheet, choose the **Shortcuts** icon (swipe the row if you don't see it). Shortcuts opens with an Add Shortcut screen. Tap the blue **Add Shortcut** button at the bottom and the shortcut joins your library."),
        .text("Export goes straight ahead without asking: your shortcut is sent out to be signed, to the signing server or to your own Mac if you use Cherri Helper. If you'd like a confirmation first, turn on **Ask Before Exporting** in Settings. The first time you export, a short tip reminds you to tap **Shortcuts** in the share sheet; turn on **Show Export Tip** if you want it every time."),
        .tip("If Export seems stuck after choosing Save to Files, force-quit Cherri Shortcuts, reopen it, and pick the Shortcuts icon instead."),
    ]),
    GuideSection(id: "mac", title: "Sign on your Mac", symbol: "desktopcomputer", blocks: [
        .text("**Cherri Helper** is an optional, free app for your Mac. With it, Export is signed on your own Mac instead of by the signing server, and your shortcut goes straight from your iPhone to your Mac over your Wi-Fi."),
        .text("**Set it up.** Download Cherri Helper at dastefster.github.io/cherricuts/helper, install it, and open it on your Mac. It shows a QR code. In Cherri Shortcuts, open **Settings**, then **Signing**, choose **My Mac**, tap **Scan QR Code**, and point your camera at the code."),
        .text("**What you need.** Your Mac signed in to iCloud and online, your iPhone and Mac on the same Wi-Fi, and Cherri Helper running. It lives in your Mac's menu bar."),
        .text("When Signing is set to **My Mac**, Export never falls back to the signing server. If your Mac can't be reached, Export tells you, and your code is safe."),
        .tip("To switch back, choose Cherri Server in Settings, under Signing."),
    ]),
    GuideSection(id: "import", title: "Import", symbol: "square.and.arrow.down", blocks: [
        .text("**Import** is Export in reverse. It takes a shortcut you already have in the Shortcuts app and turns it into Cherri code in the editor, so you can read it, change it, and export it again."),
        .text("**Method 1: from the app.** In the Shortcuts app, open a shortcut's share menu and tap **Copy iCloud Link**. In Cherri Shortcuts tap **Import**, tap **Paste** (Apple's Paste button, so there's no permission prompt), then tap **Import**. You can also type or paste the link into the field yourself."),
        .text("**Method 2: from the share sheet.** In the Shortcuts app, tap **Share** on a shortcut and choose **Cherri Shortcuts** in the share sheet. If you don't see it, swipe the row of apps or tap More. Cherri Shortcuts opens and imports the shortcut automatically. If the app can't open by itself, it tells you to open Cherri Shortcuts by hand, and the link is kept for 15 minutes."),
        .text("**Replacing your code.** Import puts the shortcut in the editor. If the editor already has your code, the app asks before replacing it, and there is no undo. An empty editor, or the untouched starter code, is replaced without asking."),
        .text("**Actions that aren't supported yet.** The shortcut still imports. Any action Cherri Shortcuts doesn't know is kept in your code as a `rawAction` line, and the app lists them. Those lines may lose their settings or not work once compiled. **Tell Support** opens a report with the action names and your link filled in, and shows you everything before it is sent."),
        .text("**When iCloud can't find the shortcut.** The link may be old, or sharing may be off. Copy a fresh link and try again. A link from the share sheet can take a few seconds to be published, so the app waits and retries before showing an error. Tap **Copy full message** on the error to send me the details."),
        .text("After an import, tap **Compile** to check the code, then **Export** if you want it back in your library."),
        .tip("Shortcuts may ask you to Create iCloud Link before it shares. Anyone who has that link can view the shortcut, so only share links you're happy for others to see."),
    ]),
    GuideSection(id: "style", title: "Name, color and icon", symbol: "paintpalette", blocks: [
        .text("Three optional lines at the top of your code control how the exported shortcut looks:"),
        .code("#define name My Shortcut\n#define color blue\n#define glyph hammer"),
        .text("**name** sets the shortcut's name, which is also used for the exported file. Without it, the name is Shortcut."),
        .text("**color** sets the shortcut's color. Choose from `red`, `darkorange`, `orange`, `yellow`, `green`, `teal`, `lightblue`, `blue`, `darkblue`, `violet`, `purple`, `pink`, `darkgray`, `gray` or `taupe`."),
        .text("**glyph** sets the icon on the shortcut. `apple` and `hammer` are two examples."),
        .tip("Your shortcut's name is sent along with the shortcut to whatever signs it, the signing server or your own Mac, when you Export."),
    ]),
    GuideSection(id: "thirdparty", title: "Third-party app actions", symbol: "square.grid.2x2", blocks: [
        .text("The **Third-Party Apps** category holds actions for other apps, such as **Claude**, **Scriptable**, **Pythonista** and **Menu Box**. You need the app itself installed to run them. **Ask Claude** sends a message and gives you the answer as text. Other categories include actions for apps like Craft, Photos and Reminders."),
        .text("These shortcuts need the app installed. If you don't have it, Shortcuts shows an install prompt when you add the shortcut."),
        .text("Some actions ask you to choose something when the shortcut runs, like a script, folder, space or list. That's normal: those choices are specific to your device."),
        .text("Newer actions can need a newer version of iOS. If Shortcuts shows an Unknown Action with an Update Shortcuts button, your iOS is older than the action requires. The action's help screen lists any requirement."),
    ]),
    GuideSection(id: "ai", title: "Build with AI", symbol: "sparkles", blocks: [
        .text("Say what you want in plain words, and an AI writes the Cherri code for a shortcut that does it. You set this up once, as a shortcut of your own with five actions."),
        .aiSetup,
        .text("**1. Ask for Input.** This is where you'll type or say your request. Give it a question, like *What should I build?*"),
        .text("**2. Get Cherri AI Prompt.** Put **Provided Input** in Request. The action hands back your request together with everything the AI needs to know about Cherri."),
        .text("**3. Your AI action.** Put **Get Cherri AI Prompt** in as the whole prompt, with nothing before or after it. The slideshow uses Apple's **Use Model** with **Cloud Pro**. Any action that takes text and gives back text can go here, like **Ask Claude**."),
        .text("**4. Make Shortcut from Cherri Code.** Put the AI's answer in Code. With Use Model it's called **Response**. The action compiles the code, signs it and gives you a shortcut file."),
        .text("**5. Open File.** Tap **Default App** and pick **Shortcuts**. Run it, and Shortcuts opens with your new shortcut, ready to add."),
        .text("**Which model?** We recommend **Cloud Pro**. Of the choices in Use Model, it wrote the best code in our tests. It needs iCloud+ with 200 GB or more, and Apple doesn't offer it in every country. If you have a ChatGPT subscription, **ChatGPT** is a good second choice. Plain **Cloud** works too, but it makes more mistakes."),
        .text("**Other models and limits.** Claude also did very well in our tests, through **Ask Claude**. Every model has usage limits, and the prompt is long, so each shortcut you build counts for more than a normal question. On-Device can't be used, because the prompt is too long for it."),
        .text("**Ask for one thing at a time.** Name the apps, people, lists and times you mean. Say when it should start by itself, like \"every weekday at 7\", and you get an automation."),
        .text("**What's left for you.** Some things only you can pick, like a place, one specific alarm or an NFC tag. Open the new shortcut and look for empty fields. Automations always arrive switched off, so turn each trigger on there."),
        .text("**Notes from the AI.** If it had to leave a step out, or left something for you to pick, the new shortcut starts with a **Comment** that says what. It does nothing when the shortcut runs, so delete it whenever you like."),
        .text("**Cherri couldn't compile this code** means the AI made a mistake. Run it again. To see and fix what it wrote, send its answer to **Edit in Cherri** instead."),
        .text("**Cherri didn't build a shortcut** means the request needs something Cherri can't write yet. The message says what is missing."),
        .tip("Read a shortcut before you run it, especially one that sends or deletes something. An AI can get it wrong."),
    ]),
    GuideSection(id: "automations", title: "Automations", symbol: "bolt.badge.clock", blocks: [
        .text("An automation starts a shortcut by itself. Tap **Actions**, then **Automations**, to see every trigger under the same headings Shortcuts uses. Pick one, choose its options, and the app adds a `#trigger` line to the top of your code. Shortcuts can only run triggers on **iOS 27 or later**."),
        .code("#trigger wifi joined \"Studio\"\n#trigger arrive 17:00 to 23:00\n#trigger notification \"messages\" title \"Mom\"\n\nvibrate()"),
        .text("**Several triggers** are fine. The shortcut runs when any one happens. At least one action has to follow, because Shortcuts can't run a trigger by itself."),
        .text("**Daily Routine:** Time of Day, Alarm, Sleep. **Location:** Arrive, Leave. **Communication:** Email, Message. **Connectivity:** Airplane Mode, Wi-Fi, Bluetooth, NFC, CarPlay, Keyboard. **Apps:** App, Wallet, Screenshot, Notification. **Power:** Battery Level, Charger, Low Power Mode. **Environment:** Sound Recognition. **Focus:** every built-in mode."),
        .text("**Picked in Shortcuts:** the place for Arrive and Leave, one specific alarm, the NFC tag, a Wallet card, one mail account, and sounds you recorded. The trigger's form tells you when that's the case. A Focus you made yourself has to be added in Shortcuts."),
        .text("**Names** of Wi-Fi networks and Bluetooth devices have to be typed exactly as Settings shows them. The app can't see them."),
        .tip("Shortcuts adds every automation switched off. Open the shortcut and turn on each trigger. Its Notify and Confirm Before Run switches are set there too."),
    ]),
    GuideSection(id: "find", title: "Find actions", symbol: "magnifyingglass", blocks: [
        .text("Find actions search what's on your phone: **Contacts**, **Calendar Events**, **Reminders**, **Photos**, **Notes**, **Mail** and **Messages**. **Filter Files** does the same for files you already have. Tap one in the Actions picker to build it in a form."),
        .text("**Filters.** Add as many as you need, and choose whether all of them or any of them must match. In code they follow `where`, joined with `&&` or `||`."),
        .code("const events = findCalendarEvents(\"Start Date\", \"Oldest First\") where \"Start Date\" isToday && \"Is All Day\" == false\nfor event in events {\n    const title = getEventDetail(@event, \"Title\")\n    speak(\"{title}\")\n}"),
        .text("**Comparisons** depend on the field. Text has `contains`, `beginsWith` and `endsWith`. Dates have `isToday`, `inTheLast 3 days` and `inTheNext 2 weeks`. Sizes and durations take a unit, like `> 50 MB` or `>= 2 minutes`."),
        .text("**Sort and limit** are optional. Without a limit you get everything that matches. A limit of 1 gives you the item itself, so you don't need a loop."),
        .text("**Search in.** To narrow down a list you already have, choose its variable in the form. The code then uses the matching filter action, like `filterReminders`."),
        .text("**Calendar events** always need a Start Date filter, because that's how Shortcuts searches them."),
        .tip("Type the names of calendars, reminder lists, albums and contact groups the way they show in their app. Note tags have to match exactly, capital letters included. In Notes, any folder other than Notes has to be picked once in Shortcuts."),
    ]),
    GuideSection(id: "actions", title: "Shortcut actions", symbol: "bolt", blocks: [
        .text("Cherri Shortcuts adds seven actions of its own to the Shortcuts app. Search for **Cherri Shortcuts** when you add an action, or for the action's name. In your Cherri code they're in the Actions picker, under **Third-Party Apps**, then **Cherri Shortcuts**."),
        .text("**Log Step** adds a line to the Shortcut Log without opening the app, so you can see how far a shortcut got. Tap **+** to add messages. Each one takes typed text or a variable from an earlier action, so you can log the output of any step. Tap the arrow at the end of the action to show **Level**: **Info** (the default), **Success**, **Warning** or **Error**. The level sets the icon and color of the line in the log. **Title** adds a heading above the message on the card, and you can search for it. **Include Device Details** adds your iOS version, device, app version, network, battery, Low Power Mode and thermal state to the line, shown in a **Device Details** section on its card. It's off by default, which is also what shortcuts made before it existed use. **Attachments** keeps images or files with the line, up to 25 MB each."),
        .code("log(\"Backup started\")\nlog(\"Photos copied\", \"success\")\nlog(\"Low on space\", \"warning\")\nlog(\"Upload failed\", \"error\")\nlog(\"Sync crashed\", \"error\", \"Sync\", true)"),
        .text("**Log If** logs only when a condition is met, like an If action for the Shortcut Log. Pick an **Input** and a **Condition**: **is**, **is not**, **contains**, **does not contain**, **begins with**, **ends with**, **has any value** or **does not have any value**. Add a **Value** to compare it with, except for the two \"any value\" conditions, which don't need one. Then add the messages to log when it matches and, if you like, different messages to log when it doesn't. A side with no messages logs nothing, so you can log only when something is true. Capital letters count by default. Turn **Case Sensitive** off to ignore them. Tap the arrow at the end of the action to show a **Level** and a **Title** for each side, **Attachments** and **Include Device Details**."),
        .code("const status = \"Upload failed\"\nlogIf(status, \"beginsWith\", \"Upload\", \"Upload problem\", \"All fine\", \"error\", \"info\")\nlogIf(status, \"hasAnyValue\", \"\", \"Got a status\", \"Nothing came back\", \"success\", \"warning\")"),
        .tip("In Cherri code, the arguments go in order: input, condition, value, the messages for when it matches, then the messages for when it doesn't, and the rest after that. For the two \"any value\" conditions, leave the value as empty quotes."),
        .text("**Get Cherri Code** takes a shortcut and gives you its Cherri code as text. Use it with **Get My Shortcuts** and **Choose from List** to pick any shortcut in your library, then show, copy or save its code."),
        .text("**Edit in Cherri** takes Cherri code as text, and in Shortcuts it reads **Edit code … in Cherri**. It opens the app with that code in the editor, ready to compile. If the editor already has your code, the app asks before replacing it."),
        .text("**Edit Shortcut in Cherri** takes a shortcut, not text, and in Shortcuts it reads **Edit shortcut … in Cherri**. It sends that shortcut straight to the editor as code. Use **Get My Shortcuts** and **Choose from List** to pick one, then add this action. The app opens with the shortcut you picked turned into code. It does the same job as Get Cherri Code followed by Edit in Cherri, in a single action."),
        .code("const shortcuts = getShortcuts()\nconst picked = chooseFromList(shortcuts, \"Pick a shortcut\")\neditShortcutInCherri(picked)"),
        .text("If the action's shortcut slot is empty when you add it, tap the slot and choose the output of **Choose from List**."),
        .tip("Always put Choose from List between Get My Shortcuts and this action. Get My Shortcuts on its own hands over just one shortcut, and it isn't necessarily the one that's running."),
        .text("**Get Cherri AI Prompt** and **Make Shortcut from Cherri Code** go on either side of an AI action to build a shortcut from a sentence. Build with AI, in this documentation, shows how."),
        .tip("Pick the right one. **Edit code** wants Cherri code. **Edit shortcut** wants a shortcut. Feeding a shortcut into Edit code opens the editor with just the shortcut's name. Feeding text, such as a menu result, into Edit shortcut stops with an error, because text isn't a shortcut."),
    ]),
    GuideSection(id: "log", title: "The Shortcut Log", symbol: "list.bullet.rectangle", blocks: [
        .text("The Shortcut Log shows every line your shortcuts have written with **Log Step** or **Log If**. Open it from **Settings**, under **Shortcut Actions**, then **Shortcut Log**. Pull down to refresh. It also reloads when you come back to the app from Shortcuts."),
        .text("**Runs.** Lines are grouped into one block per run of a shortcut, newest first. A pause of more than 5 seconds between two lines starts a new block. A block's header shows when it started, how many lines it has and how long it took. Inside a block, the newest line is on top too. You can turn all of this around with **Sort**."),
        .text("**Cards.** Each line is a card. Above it you'll see its level, the exact time it was written, and a gap such as **+0.02 s**, which is how long after the line before it this one came. Slow steps stand out. If a line has a **title**, it's in bold above the message. If it has **Device Details**, tap that row to open the list."),
        .text("**Long messages** fold after six lines. Tap **Show all** to read the rest and **Show less** to fold it again. Web links in a message are tappable."),
        .text("**Search.** The search field at the bottom finds lines whose message or title contains your words, ignoring capital letters."),
        .text("**Filter.** The filter button at the top lists the four levels with how many lines each has. Tick or untick levels to show only what you need. The menu stays open so you can choose several at once. **Clear All** unticks everything, which makes it quick to turn on a single level, and **Show All Levels** brings everything back. Filter and search work together."),
        .text("**Sort.** The filter menu also has a **Sort** section. **Newest First** is the default. **Oldest First** turns around both the blocks and the lines inside them, and opens the log at the bottom, where the latest lines are. The app remembers your choice."),
        .text("**Copy, Share and Delete.** Swipe a card to the left. **Delete** removes that one line right away, without asking. **Copy** puts the full message on your clipboard, even when the card is folded. **Share** sends the time and level, then the title, the message and any device details."),
        .text("**Pause.** Tap the pause button at the top to stop new lines from being logged. A **Logging is paused** banner stays on screen with a **Resume** button, and logging stays off until you resume, even if you close the app. Your shortcuts keep running normally. Their lines just aren't saved."),
        .text("**Delete.** The trash button opens a menu. **Delete All** deletes every line. **Delete Filtered** deletes only the lines your search and level filter are showing, and it's greyed out when nothing is filtered. Both ask first, and neither can be undone."),
        .text("**Select.** Tap the checkmark button to choose several lines. Tap a card to tick it. **Select All** ticks every line you can see, and **Delete** at the bottom removes the ticked lines after asking. Only lines that are showing count, so a filter can never hide a line from a delete. Tap **Done** when you're finished."),
        .tip("The log holds about 256 KB of text. When it's full, the oldest half is dropped, so it never grows without limit."),
    ]),
    GuideSection(id: "settings", title: "Settings", symbol: "gearshape", blocks: [
        .text("Open Settings with the gear at the top left of the editor."),
        .text("**Appearance** controls how the editor looks. Your iPhone's light or dark appearance decides which of two themes the editor uses. Choose them under **Light Mode** and **Dark Mode**, with a live preview of each. They start as **Dracula** in light mode and **Tomorrow Night Bright** in dark mode. Pick a font with Apple's font picker, which shows monospaced fonts only. To add more, tap **Manage Fonts** in the picker and install one. Font size goes from 10 to 28. **Reset to Defaults** puts everything back."),
        .text("**Custom themes** are part of Premium. Under **Light Mode** or **Dark Mode**, tap **New Theme** to start from the theme you're using and change any color, or **Import Theme** to bring in one made for VS Code (.json), TextMate or Sublime Text (.tmTheme), or Xcode (.xccolortheme). Save the file to Files first. Hold one of your themes to edit, duplicate, share or delete it."),
        .text("**More Fonts**, also Premium, adds your own TTF and OTF files, and lets you pick from every font on your iPhone, including ones installed by font apps."),
        .text("**Editor settings** are Premium, and you can try every one in the preview at the top of its screen before you buy. **Indentation** sets what the Tab key does and can indent new lines for you. **Invisible Characters** shows spaces, tabs and line breaks. **Lines** has line numbers, line height, wrapping and a highlight for the line you're on. **Page Guide** draws a line where your code gets long. **Editing** closes brackets and quotes for you and can show the line and column you're at, the same way error messages count them. **Search**, **Formatting** and **Scrolling** fine-tune the rest."),
        .text("**Above the keyboard**, the magnifying glass opens **find and replace**. The wand **formats your code**: it lines up the indentation, adds spaces after commas and removes extra blank lines, without changing what your shortcut does. Undo takes it back in one step. Both are free. With Premium there is also a **Tab** key, the arrow. Hold it to move a line back out."),
        .text("**Ask Before Exporting** adds a confirmation before Export (off by default). **Show Export Tip** shows the reminder about the Shortcuts icon in the share sheet on every export (off by default; it always appears once, the first time you export)."),
        .text("**Shortcut Log**, under **Shortcut Actions**, opens the log written by the Log Step and Log If actions. The Shortcut Log page explains what's in it."),
        .text("**Reset Editor to Starter Code** replaces everything in the editor with the starter code. It asks first, and it can't be undone."),
        .text("**Help** has the Guide, this documentation, and a way to see the welcome screen again. **Online Documentation** opens the website, which also has a page for every action. **Report an Issue** sends me a report with a note from you. You see everything in it before you send it."),
        .text("**About** shows the app version, the Cherri compiler version and the licenses."),
    ]),
    GuideSection(id: "privacy", title: "Your code and your privacy", symbol: "lock.shield", blocks: [
        .text("Your code is stored only on your device."),
        .text("**Compile** never leaves your device."),
        .text("**Export** sends the compiled shortcut and its name to be signed, and nothing else. By default that is the signing server run by the app's developer, which doesn't keep a copy. If you use Cherri Helper, it goes straight to your own Mac instead and the developer's server isn't involved. Cherri Shortcuts has no accounts, no ads and no analytics."),
        .text("**Import** looks up the iCloud link you give it on Apple's iCloud servers to download that shortcut, and nothing else. The shortcut is turned into code on your device. The Share sheet option only reads the link and hands it to the app. It doesn't use the internet itself."),
        .text("**Choosing an app** sends the words you search for, and your phone's region, to Apple's App Store search. It happens only when you tap Search. The icons in the results come from Apple too."),
        .text("**Recent shortcuts.** The Import sheet keeps the last 10 shortcuts you downloaded on your device, so you can use one again without downloading it twice. They aren't backed up or sent anywhere. Swipe one to remove it, tap Clear Recent, or turn this off in Settings, which deletes them."),
        .text("**The Shortcut Log** is a text file on your device, shared only between the app and its own actions. A line is added only when one of your shortcuts runs Log Step or Log If, and nothing in it is sent anywhere. If you turn on **Include Device Details**, the line also keeps your iOS version, device, app version, network, battery and thermal details, in the same file on your device. Get Cherri Code and the Edit actions turn shortcuts into code on your device and don't use the internet."),
        .text("**Make Shortcut from Cherri Code** signs the shortcut the same way Export does, so it sends the compiled shortcut and its name to be signed, to the signing server or your own Mac if you use Cherri Helper, and nothing else. **Get Cherri AI Prompt** builds its prompt on your device. The AI action you put after it sends your request and the prompt to that AI, under its own privacy rules."),
        .text("**Reports.** The app keeps a Diagnostic Log of what Compile, Export and Import did, on your device. It leaves your phone only if you send a report. A report has your note, the error, the log, and your app version, iOS version and device model. Your email, a shortcut link and your code are only in it if you add them."),
        .text("If you install the app through TestFlight, Apple collects its own crash and usage data for testing."),
        .tip("The full privacy policy is in Settings, under About."),
    ]),
]

// ===================================
// DOCUMENTATION VIEW
// ===================================

struct DocumentationView: View {
    private let palette: [Color] = [.gray]

    var body: some View {
        List {
            Section {
                ForEach(Array(docTopics.enumerated()), id: \.element.id) { index, topic in
                    NavigationLink {
                        DocPageView(topic: topic)
                    } label: {
                        SettingsLabel(title: topic.title, symbol: topic.symbol, color: palette[index % palette.count])
                    }
                }
            } footer: {
                Text("What Cherri Shortcuts can do. More will be added as the app grows.")
                    .foregroundStyle(Color.helperText)
            }

            Section("Cherri language") {
                Link(destination: URL(string: "https://cherrilang.org/language/")!) {
                    Label("Language reference", systemImage: "book")
                }
            }
        }
        .navigationTitle("Documentation")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// ===================================
// DOCUMENTATION PAGE
// ===================================

struct DocPageView: View {
    let topic: GuideSection

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(topic.blocks.enumerated()), id: \.offset) { _, block in
                    GuideBlockView(block: block)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
