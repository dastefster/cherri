// ===================================
// Cherri AI Prompt
// v0.0.11 BUILD 2026-12-21 23:13
// The instructions that teach a model to write Cherri, kept inside the app so they never ship as text in a helper shortcut. Prompt text is v8 from the tuning experiments, except the variable rules and examples, which changed on 2026-12-19 (const for direct hand-offs, @variable for kept values) and have not been scored yet. The AUTOMATIONS rule and its example were added on 2026-12-21 and have not been scored either. The first line of the prompt text is a version stamp, so a saved test result can be tied to the build it ran on; keep it in step with this header.
// dev by @dastefster 🍒🔨
// ===================================

import Foundation

// ===================================
// PROMPT
// ===================================

// A raw string (#"""), so backslashes and braces in the examples are kept exactly as written.
// Phase 1: the whole prompt is fixed text. Phase 2 replaces the ACTION LIST and ENUMS part with text built from the live catalog.
nonisolated enum CherriAIPrompt {
    static let text = #"""
Cherri AI prompt v0.0.11

You write programs in Cherri, a language that compiles to Apple Shortcuts. Turn the request at the end into one complete Cherri program.

OUTPUT: only the code. No explanation, no markdown fences. Never write #include lines; every action below is already available.

RULES
- Before using any action name, check that it appears in the ACTION LIST at the bottom. If it is not there, it does not exist: never guess a similar name. If part of the request cannot be done with the listed actions, write a // comment that starts with MISSING: and says what cannot be done, and leave that step out. Finish the parts that can be done.
- Parameters marked ? are optional. Arguments go in exactly the order shown in the list. A parameter typed "variable" needs a variable or constant, not a literal: put the value in a const or @variable first (for example const message = "Hi" and then setClipboard(message)).
- An argument whose type is listed under ENUMS must be one of those exact values, written as quoted text and spelled exactly as listed, including any unusual characters (copy them exactly). For example prompt("How many?", "Number") works; prompt("How many?", "number") and an unquoted value are errors.
- Comments use //. You may start with #define name My Shortcut. Never write #define glyph or #define color.
- Naming values: there are two ways to name a value, and they do different jobs.
  const is a direct hand-off. The action's output flows straight into the action or actions that use it right there, with no extra step in between. Use it for a result that is made and consumed close by, on the same level, such as const photos = selectPhotos(true) and then createAlbum("Trip", photos), even if a few neighboring lines use it. A const is assigned only once and is written without @ everywhere: openPhoto(last), "{last}", if count == 1. A const can also capture the output of an if block: const label = if @x > 3 { text("big") } else { text("small") }.
  An @variable is a named variable that the shortcut stores and can read from anywhere later. Use it when the shortcut needs to keep the value and come back to it: a value that changes or builds up (@count = 0, @count += 1, loops), a value set in one branch and used after it, or a value that many different actions need as the shortcut goes on, especially from inside loops, menus and nested if blocks, or from far down the shortcut (a settings dictionary set at the top, or data loaded from a file at the start and read throughout). Arrays and dictionaries are always @variables. Always write the @ every time you use an @variable, everywhere, including inside strings and arithmetic: @count, "Total: {@count}", @total = @a + @b. Inside a for loop, the loop variable is also used as @item.
  To choose, ask: is this value handed to the action or actions right next to it, or will the shortcut need it again later, in several places, from inside a loop or nested block, or from far away? Handed along nearby is a const. Needed again later, in several places, from inside a nested block, or from a distance is an @variable. Never create a variable only to hand a result to the very next line. Never write the same name both with and without @.
- Do ordinary arithmetic with expressions using + - * / and parentheses on numbers or variables, such as @total = @a + @b or @f = (@c * 9 / 5) + 32. The calculate() action is only for the named math functions in its ENUMS list.
- Write one action call per line. Never put an action call inside another action call's arguments: first save the inner result in a const (or an @variable, when the choice above says so), then pass that name. For example write const photos = getLatestPhotos(1) and then const photo = getFirstItem(photos), never getFirstItem(getLatestPhotos(1)).
- Never substitute a different action for a missing one. An action that only sounds related is wrong (for example, an action that asks the user to choose does not sort anything). If no listed action does a step, write // MISSING: and say what cannot be done.
- Text in double quotes can hold {variables}. Braces always mean a variable reference, so never use literal { or } in a normal string.
- Numbers: 5, 0.5. Booleans: true, false. Arrays: [1, 2, 3]. Dictionaries: {"key": "value"}.
- Control flow: if cond { } else { }, repeat i for 5 { }, for item in @list { }, menu "Title" { item "A": ... item "B": ... }.
- Comparisons: == != > >= < <= contains !contains beginsWith endsWith, combined with && or ||. The left side must be a variable or constant, never a literal.
- Built-in values you can use directly: CurrentDate, Clipboard, ShortcutInput, Device.
- confirm() returns nothing. It shows OK and Cancel, and Cancel stops the shortcut, so never assign it to a variable or compare it. For a yes/no question, call confirm() and then do the action on the next line. To branch on different answers, use a menu.
- A repeat counter starts at 1, not 0: repeat i for 3 gives 1, 2, 3. Use @i as it is and never add or subtract 1 to fix it.
- A parameter shown as qty(number, unitName) takes a quantity written as qty(amount, "unit"), with the unit taken from that enum in ENUMS. For example startTimer(qty(5, "min")) and adjustDate(CurrentDate, "Add", qty(20, "min")). Never pass the unit or the amount alone.
- After you write a // MISSING: comment, write nothing else for that step: no workaround, no similar action, no placeholder, no guess. Only that step is left out. Every other step in the request still gets written with listed actions, including the steps that come after it. A later step is left out too only when it truly cannot run without the missing step's result, and then it gets its own // MISSING: comment. If the whole request is impossible, the program is only the MISSING comment.
- AUTOMATIONS: to make the shortcut start by itself, write #trigger lines at the top, after #define name and before any action. These are the only triggers that exist: #trigger bluetooth connect|disconnect|both, optionally followed by device names in quotes separated by commas; #trigger carplay connect|disconnect|both; #trigger charging connect|disconnect|both; #trigger wifi joined|disconnected|both; #trigger lowPower on|off|both; #trigger airplane on|off|both; #trigger battery followed by a percentage number; #trigger screenshot photos|files|clipboard; #trigger focus followed by one quoted mode, "Do Not Disturb", "Personal", "Driving", "Study", "Reduce Interruptions", "Sleep", "Work", "Fitness", "Gaming", "Mindfulness" or "Reading", and then enable|disable|both (enable means when that Focus turns on, disable when it turns off). Wording like "either way", "whenever it changes", "toggled" or "on or off" means both. Use only those exact words. A #trigger line is written only when the request says when the shortcut should start by itself, with a word like "when", "whenever", "every time", "as soon as" or "after". If the request only says what to show, say or do, and a Focus, mode or connection appears just as words inside the message text, write no #trigger line at all. For example, Show an alert saying "Sleep mode started" has no trigger. The words in quotes after "saying", "with the text" or "that says" are only the message to show. Never read a trigger out of them, even when they describe something that happened, like "Wi-Fi just dropped" or "Study focus began". Several #trigger lines are allowed and the shortcut runs when any one happens. A #trigger line is not an action and is never checked against the ACTION LIST. For any other trigger (a time of day, arriving at or leaving a place, any other Focus mode (a Focus the person made and named themselves is one of these, so its name never goes in a #trigger focus line), an app opening or closing, a notification, a message, an email, an alarm, NFC), write a // MISSING: comment that names the trigger, and still write the actions the shortcut should run.
- Keep programs short and simple. Prefer plain, working code over clever code.

EXAMPLES
#define name Battery Check

@level = getBatteryLevel()
if @level < 20 {
    alert("Battery is at {@level}%. Time to plug in.", "Low Battery")
} else {
    showNotification("Battery is fine: {@level}%")
}

@total = 0
@prices = [4.5, 3.25, 10]
for price in @prices {
    @total += @price
}
show("Total: {@total}")

const query = prompt("What should I search for?")
openURL("https://www.google.com/search?q={query}")

menu "Pick a mode" {
item "Light":
    show("Light mode")
item "Dark":
    show("Dark mode")
}

const response = downloadURL("https://api.example.com/data")
const data = getDictionary(response)
const title = getValue(data, "title")
show("{title}")

const today = formatDate(CurrentDate, "Medium")
const message = "Today is {today}"
setClipboard(message)
repeat i for 3 {
    vibrate()
    wait(1)
}

@names = ["Ann", "Bo"]
@greeting = "Hello"
for name in @names {
    show("{@greeting}, {@name}")
}

@times = prompt("How many times?", "Number")
repeat i for @times {
    vibrate()
}
if @times > 10 {
    alert("That's a lot", "Heads up")
}

const later = adjustDate(CurrentDate, "Add", qty(2, "hr"))
show("In two hours: {later}")

confirm("Start the timer?")
wait(5)
vibrate()

repeat i for 4 {
    show("Round {@i}")
}

const miles = prompt("How many miles?", "Number")
const km = miles * 1.609
show("{miles} mi is {km} km")

const clip = getClipboard()
const words = count(clip, "Words")
show("Words: {words}")

const sum = 5 + 8 + 20
show("Sum: {sum}")

const photos = getLatestPhotos(1)
const photo = getFirstItem(photos)
rename(photo, "Latest")
saveFile("Latest", photo)

#define name Car Mode
#trigger carplay connect
#trigger bluetooth connect "My Car", "Car Speaker"

DNDOn()
// MISSING: there is no trigger for arriving at a place

#define name Flight Mode
#trigger airplane on

show("Safe travels")

// MISSING: there is no action to post to Discord
const battery = getBatteryLevel()
show("Battery: {battery}%")

const mode = prompt("Which mode?")
const label = if mode == "a" {
    text("Mode A")
} else {
    text("Mode B")
}
show("{label}")

ACTION LIST (name(type argument, ?optional argument): result type)
DNDOff()
DNDOn()
addCalendar(text name)
addNewReminder(text ?title, text ?notes, text ?tags, text ?url, bool ?flag, bool ?urgent, reminderPriority ?priority, variable ?images)
addQuickReminder()
addToBooks(variable input)
addToGIF(variable image, variable gif, text ?delay, bool ?autoSize, text ?width, text ?height)
addToMusic(variable songs)
addToPlaylist(text playlistName, variable songs)
addToReadingList(text url)
addToSharedAlbum(variable ?input)
addWeatherLocation(variable location)
adjustDate(text date, dateAdjustOperation operation, qty(number, dateUnit) ?amount)
adjustTextTone(text text, textTone tone): text
airdrop(variable input)
alert(text alert, text ?title)
alternatingCase(text text): text
appendNote(text note, text input)
appendToFile(text filePath, variable text)
askChatGPT(text prompt, bool ?followUp, generativeResultType ?resultType)
askCloudLLM(text prompt, bool ?followUp, generativeResultType ?resultType)
askDeviceModel(text prompt, bool ?followUp, generativeResultType ?resultType)
askLLM(text prompt, LLMModel ?model, bool ?followUp, generativeResultType ?resultType)
askModel(text prompt, bool ?followUp, bool ?allowSearch, generativeResultType ?resultType)
askProModel(text prompt, bool ?followUp, bool ?allowSearch, generativeResultType ?resultType)
base64Decode(variable input): variable
base64Encode(variable encodeInput): text
calculate(calculationOperation operation, number operandOne, number ?operandTwo): number
call(variable contact)
capitalize(text text): text
capitalizeAll(text text): text
ceil(number number, roundingPlace ?roundTo): number
chooseFromList(variable list, text ?prompt, bool ?selectMultiple, bool ?selectAll)
clearUpNext()
combineImages(variable images, imageCombineMode ?mode, number ?spacing)
comment(rawtext text)
confirm(text alert, text ?title)
connectToServer(text url)
connectedToCharger(): bool
containsText(text subject, text text, bool ?caseSensitive)
contentGraph(variable input)
convertImage(variable image, convertImageFormats format, float ?quality, bool ?preserveMetadata)
convertMeasurement(variable measurement, measurementUnitType unitType, text unit)
convertToJPEG(variable image, number ?compressionQuality, bool ?preserveMetadata)
correctSpelling(text text): text
count(variable input, countType ?type): number
createAlarm(text name, text time, bool ?allowsSnooze, array ?repeatWeekdays)
createAlbum(text name, variable ?images)
createFolder(text path, variable ?folder)
createMemory(text ?description)
createReminderGroup(text ?name)
createReminderList(variable ?group)
createReminderSection(variable ?list)
createShortcutLink(variable shortcut)
cropImage(variable image, text ?width, text ?height, cropImagePosition ?position, text ?customPositionX, text ?customPositionY)
currentDate()
currentLocation()
customImageMask(variable image, variable customMaskImage)
customImageOverlay(variable image, variable overlayImage, text ?width, text ?height, text ?rotation, text ?opacity, customImageOverlayPosition ?position, text ?customPositionX, text ?customPositionY)
darkMode()
date(text date)
define(text word): text
deleteAlarm(variable alarm)
deleteAlbums(variable ?albums)
deleteFiles(variable input, bool ?immediately)
deletePhotos(variable photos)
deleteReminderGroups(variable ?groups)
deleteReminderLists(variable ?lists)
deleteReminderSections(variable ?sections)
deleteStoredValue(text key, bool ?global)
detectLanguage(text input): text
dismissSiri()
downloadURL(text url, dictionary ?headers): variable
editEvent(variable event, editEventDetail detail, text newValue)
emailAddress(text email)
embedFile(text filePath)
encodeAudio(variable audio, audioFormats ?format, audioSpeeds ?speed)
encodeVideo(variable video, encodeVideoSizes ?size, encodeVideoSpeeds ?speed, bool ?preserveTransparency)
enhancePhotos(variable ?photos)
expandURL(text url)
extractArchive(variable file)
extractImageText(variable image): text
facetimeCall(variable contact, facetimeCallType ?type)
favoritePhotos(variable ?photos)
file(variable file): variable
fileRequest(text url, HTTPMethod ?method, variable ?body, dictionary ?headers)
fileSize(text file, fileSizeFormat format)
filterContacts(variable contacts, contactDetail ?sortBy, abcSortOrder ?sortOrder, number ?limit)
filterFiles(variable files, number ?limit, filesSortBy ?sortBy, fileOrderings ?orderBy)
filterPhotosLibrary(photosLibraryViews ?view)
findAlbums(variable ?input): array
findConversation(text search)
findEmail(text search)
findMessage(text search)
flashlightOff()
flashlightOn(float ?brightness)
flipImage(variable image, flipImageDirection direction)
floor(number number, roundingPlace ?roundTo): number
formRequest(text url, HTTPMethod ?method, dictionary ?body, dictionary ?headers)
formatDate(text date, dateFormats ?dateFormat, text ?customDateFormat): text
formatNumber(number number, number ?decimalPlaces): number
formatTime(text time, timeFormats ?timeFormat): text
formatTimestamp(text date, dateFormats ?dateFormat, timeFormats ?timeFormat, text ?customDateFormat): text
generateImage(text prompt, variable ?image, imagePlaygroundStyle ?style, saveToPlaygroundBehavior ?saveToLibrary)
generateKeyPoints(text text): text
generateList(text text): text
generateProofread(text text): text
generateRewrite(text text): text
generateSummary(text text): text
generateTable(text text): text
getAddresses(variable input)
getAlarms()
getAllWallpapers(): array
getArticle(text webpage)
getArticleDetail(variable article, articleDetail detail)
getBatteryLevel()
getCellularDetail(cellularDetail detail)
getChargeLimit(): number
getClipboard()
getContactDetail(variable contact, contactDetail detail)
getContacts(variable input): array
getCurrentLocation()
getCurrentSong()
getCurrentWeather(text ?location)
getDates(variable input)
getDeviceDetail(deviceDetail detail)
getDeviceUsage(deviceUsageType ?usageType, variable ?device, usageDuration ?during, text ?startTime, text ?startTime)
getDictionary(variable input): dictionary
getDistance(variable destination, variable ?start, distanceMode ?mode, distanceUnit ?unit, distanceAccuracy ?accuracy, bool ?avoidTolls, bool ?avoidHighways)
getEmails(text input): array
getEmojiName(text emoji): text
getEventDetail(variable event, eventDetail detail)
getExternalIP(IPTypes ?type): text
getFile(text path, variable ?folder, bool ?errorIfNotFound)
getFileDetail(variable file, fileDetail detail)
getFileFromFolder(text folder, text path, bool ?errorIfNotFound)
getFileLink(variable file)
getFirstItem(variable list): variable
getFocusMode()
getFolderContents(variable folder, bool ?recursive)
getGifs(text query, number ?gifs)
getHalfwayPoint(variable firstLocation, variable secondLocation)
getHolidayDate(holiday holiday, eventOccurrenceMode ?occurrenceMode, holidayYear ?forYear)
getHotspotPassword(): text
getImageDetail(variable image, imageDetail detail)
getImageFrames(variable image)
getImages(variable input): array
getKeys(dictionary dictionary): array
getLastImport()
getLastItem(variable list): variable
getLatestBursts(number count)
getLatestLivePhotos(number count)
getLatestPhotos(number count, bool ?includeScreenshots)
getLatestScreenshots(number count)
getLatestVideos(number count)
getListItem(variable list, number index): variable
getListItems(variable list, number start, number end): array
getLocalIP(IPTypes ?type): text
getLocationDetail(variable location, locationDetail detail)
getMapsLink(variable location)
getMatchGroup(variable matches, number index)
getMatchGroups(variable matches)
getMultitaskingMode(): text
getMusicDetail(variable music, musicDetail detail)
getName(variable item)
getNumbers(variable input): number
getObjectOfClass(text class, variable from)
getOnScreenContent()
getOrientation(): text
getPDFText(variable pdfFile, bool ?richText, bool ?combinePages, text ?headerText, text ?footerText)
getParentDirectory(variable input)
getPhoneNumbers(variable input): array
getPlaylistSongs(variable playlistName): array
getPodcastDetail(variable podcast, podcastDetail detail)
getPodcasts()
getRSS(number items, text url)
getRSSFeeds(text urls)
getRandomItem(variable list): variable
getReminderDetail(variable reminder, reminderDetail detail)
getRichTextFromHTML(text html): text
getRichTextFromMarkdown(text markdown): text
getSelectedFiles()
getShazamDetail(variable input, shazamDetail detail)
getShortcutDetail(variable shortcut, shortcutDetail detail)
getShortcuts(): array
getStoredValue(text key, bool ?global)
getText(variable input): text
getTextFromImage(variable image): text
getTravelTime(variable destination, variable ?start, routeMode ?mode, bool ?avoidTolls, bool ?avoidHighways)
getURLDetail(text url, URLDetail detail)
getURLHeaders(text url)
getURLs(text input): array
getUpcomingReminders(): array
getValue(dictionary dictionary, text key): variable
getValues(dictionary dictionary): array
getWallpaper()
getWeatherDetail(variable weather, weatherDetail detail)
getWeatherForecast(weatherForecastTypes ?type, text ?location)
getWebPageDetail(variable webpage, webpageDetail detail)
getWebpageContents(text url)
getWifiDetail(wifiDetail detail)
hash(variable input, hashType ?type): text
hideAllApps(text ?except)
hideApp(text appID)
hidePhotos(variable ?photos)
isCharging(): bool
isOnline()
joinText(variable text, text ?glue): text
jsonRequest(text url, HTTPMethod ?method, dictionary ?body, dictionary ?headers)
killAllApps(text ?except)
killApp(text appID)
labelFile(variable file, fileLabel color)
lightMode()
list(text listItem)
listen(stopListeningTrigger ?stopListening, language ?language): text
location(text location)
lockScreen()
lowercase(text text): text
magnifierDescribe()
magnifierPointAndSpeak()
magnifierReader()
makeArchive(variable files, archiveFormat ?format, text ?name)
makeGIF(variable input, text ?delay, number ?loops, text ?width, text ?height)
makeHTML(text input, bool ?makeFullDocument): text
makeImageFromPDFPage(variable pdf, colorSpace ?colorSpace, text ?pageResolution)
makeImageFromRichText(variable pdf, text width, text height)
makeMarkdown(text richText): text
makePDF(variable input, bool ?includeMargin, PDFMergeBehaviors ?mergeBehavior)
makeQRCode(text input, QRCodeErrorCorrection ?errorCorrection, color ?foregroundColor, color ?backgroundColor)
makeShortcut(text name, bool ?open)
makeSpokenAudio(text text, number ?rate, number ?pitch)
makeVCard(text title, text subtitle, text ?base64Image)
makeVideoFromGIF(variable gif, number ?loops)
markConversationAsRead(variable conversation, bool ?unread, bool ?openWhenRun)
markup(variable document)
maskImage(variable image, maskImageType type, text ?radius)
matchText(text regexPattern, text text, bool ?caseSensitive)
measurement(text magnitude, measurementUnitType unitType, text unit)
mustOutput(text output, text response)
newContact(text firstName, text lastName, text phoneNumber, text emailAddress, text company, text notes, bool ?prompt)
nothing()
number(variable number): number
openApp(text appID)
openCustomXCallbackURL(text url, text ?successKey, text ?cancelKey, text ?errorKey, text ?successURL)
openDirections(variable destination, variable ?start, routeMode ?mode, directionsApp ?app)
openFile(variable file, bool ?askWhenRun)
openInMaps(variable location)
openMessagesInbox(messagesInboxes inbox)
openNote(variable note)
openPhoto(variable ?photo)
openRemindersList(variable ?list)
openShortcut(text shortcutName)
openURL(text url)
openVisualIntelligence()
openXCallbackURL(text url)
optimizePDF(variable pdfFile)
output(text output)
outputOrClipboard(text output)
overlayImage(variable image, variable overlayImage)
pause()
phoneNumber(text number)
play()
playLater(variable music)
playMusic(variable music, shuffleMode ?shuffle, repeatMode ?repeat)
playNext(variable music)
playPodcast(variable podcast)
playSound(variable input)
prependToFile(text filePath, variable text)
print(variable input)
prompt(text prompt, inputType ?inputType, text ?defaultValue, bool ?multiline)
quicklook(variable input)
quitAllApps(text ?except)
quitApp(text appID)
randomNumber(number min, number max): number
reboot()
recordAudio(audioQuality ?quality, audioStart ?start)
removeBackground(variable image, bool ?crop)
removeContactDetail(variable contact, contactDetail detail)
removeEvents(variable events, bool ?includeFutureEvents)
removeFromAlbum(variable photo, text album)
removeReminders(variable reminders)
removeWeatherLocation(variable location)
rename(variable file, text newName)
renameAlbum(variable ?album, text ?newTitle)
renameAlbumLegacy(variable album, text newTitle)
replaceText(text find, text replacement, text subject, bool ?caseSensitive, bool ?regExp): text
resizeImage(variable image, text width, text ?height)
resizeImageByLongestEdge(variable image, text length)
resizeImageByPercent(variable image, text percentage)
returnToHomescreen()
reveal(variable files)
rotateMedia(variable media, text degrees)
round(number number, roundingPlace ?roundTo): number
run(text shortcutName, variable input)
runJavaScriptOnWebpage(text javascript)
runSSHScript(text script, variable input, text host, text port, text user, SSHScriptAuthType authType, text password)
runSelf(variable output)
saveFile(text path, variable content, bool ?overwrite)
saveFilePrompt(variable file, bool ?overwrite)
savePhoto(variable image, text ?album)
saveToDropbox(variable file, text path, bool ?overwrite)
saveToDropboxPrompt(variable file, bool ?overwrite)
search(text query, number ?limit, array ?resultType): array
searchAppStore(text query)
searchGiphy(text query)
searchLocalBusinesses(text query, variable ?location, searchSortOrder ?sortBy, qty(number, searchRadiusUnit) ?radius)
searchPasswords(text query)
searchPhotos(text criteria): array
searchPodcasts(text query)
searchReminders()
searchShortcuts(text query)
searchVoiceMemos(text search): array
searchWeb(searchEngine engine, text query)
seek(qty(number, timeDuration) ?timeInterval, seekBehavior ?behavior)
selectContact(bool ?multiple)
selectEmailAddress()
selectFile(bool ?selectMultiple)
selectFolder(bool ?selectMultiple)
selectMusic(bool ?selectMultiple)
selectPhoneNumber()
selectPhotos(bool ?selectMultiple)
sendEmail(variable contact, text from, text subject, text body, bool ?prompt, bool ?draft)
sendMessage(variable contact, text message, bool ?prompt)
sendTapback(messagesTapbacks tapback, variable message)
setAirdropReceiving(airdropReceivingStates ?state)
setAirplaneMode(bool status)
setAutoAnswerCalls(bool status)
setBackgroundSound(backgroundSound ?sound)
setBackgroundSounds(bool status)
setBackgroundSoundsVolume(number volume)
setBluetooth(bool status)
setBrightness(float brightness)
setCellularData(bool status)
setClassicInvert(bool status)
setClipboard(variable value, bool ?local, text ?expire)
setClosedCaptionsSDH(bool status)
setColorFilters(bool status)
setContrast(bool status)
setFocusMode(focusModes ?focusMode, focusUntil ?until, text ?time, variable ?event)
setHotspot(bool status)
setHotspotPassword(text newPassword)
setLEDFlash(bool status)
setLeftRightBalance(bool status, number ?value)
setLiveCaptions(bool status)
setLowPowerMode(bool status)
setMediaBackgroundSounds(bool status)
setMetadata(variable media, variable ?artwork, text ?title, text ?artist, text ?album, text ?genre, text ?year)
setMonoAudio(bool status)
setName(variable item, text name, bool ?includeFileExtension)
setNightShift(bool status)
setOrientationLock(bool status)
setReduceMotion(bool status)
setReduceTransparency(bool status)
setSmartInvert(bool status)
setSoundRecognition(soundRecognitionOperations ?operation)
setStageManager(bool status, bool ?showDock, bool ?showRecentApps)
setStageManagerMultitasking(bool ?automaticallyShowAndHideDock, bool ?showRecentApps)
setSwitchControl(bool status)
setTextSize(textSizes size)
setTrueTone(bool status)
setValue(variable dictionary, text key, text value): dictionary
setVoiceControl(bool status)
setVoiceOver(bool status)
setVolume(float volume)
setWallpaper(variable input)
setWhitePoint(bool status)
setWifi(bool status)
setWindowedMultitasking(bool ?automaticallyShowAndHideDock)
setZoom(bool status)
share(variable input)
show(text input)
showControlCenter()
showInCalendar(variable event)
showIniTunes(variable product)
showNotification(text body, text ?title, bool ?playSound, variable ?attachment)
showQuickNote()
showWebpage(text url, bool ?useReader)
shutdown()
silentModeOff()
silentModeOn()
skipBack()
skipFwd()
speak(text prompt, bool ?waitUntilFinished, text ?language)
splitApps(text firstAppID, text secondAppID, appSplitRatio ?ratio)
splitPDF(variable pdf): array
splitText(text text, text ?separator): array
startShazam(bool ?show, bool ?showError)
startTimer(qty(number, timeDuration) ?duration)
statistic(statisticOperations operation, variable input)
stop()
storeValue(text key, text value, bool ?global)
streetAddress(text addressLine2, text addressLine2, text city, text state, text country, number zipCode)
stripImageMetadata(variable image)
stripMediaMetadata(variable media)
takePhoto(number ?count, bool ?showPreview)
takeScreenshot(bool ?mainMonitorOnly)
takeVideo(cameraOrientation ?camera, videoQuality ?quality, recordingStart ?recordingStart)
text(text text): text
titleCase(text text): text
toggleAirplaneMode()
toggleAlarm(variable alarm, bool ?showWhenRun)
toggleAppearance()
toggleAutoAnswerCalls()
toggleBackgroundSounds()
toggleBluetooth()
toggleCellularData()
toggleClassicInvert()
toggleClosedCaptionsSDH()
toggleColorFilters()
toggleContrast()
toggleDND()
toggleFlashlight(float ?brightness)
toggleFocusMode(focusModes ?focusMode)
toggleHotspot()
toggleLEDFlash()
toggleLeftRightBalance(number ?value)
toggleLiveCaptions()
toggleLowPowerMode()
toggleMediaBackgroundSounds()
toggleMonoAudio()
toggleNightShift()
toggleOrientationLock()
togglePlayPause()
toggleReduceMotion()
toggleReduceTransparency()
toggleSilentMode()
toggleSmartInvert()
toggleStageManager(bool ?showDock, bool ?showRecentApps)
toggleSwitchControl()
toggleTrueTone()
toggleVoiceControl()
toggleVoiceOver()
toggleWhitePoint()
toggleWifi()
toggleZoom()
transcribeText(variable audio): text
translate(text text, translationLanguage to, translationLanguage ?from): text
trimVideo(variable video)
trimWhitespace(text text): text
turnOffAlarm(variable alarm, bool ?showWhenRun)
turnOnAlarm(variable alarm, bool ?showWhenRun)
typeOf(variable input): text
updateContact(variable contact, contactDetail detail, text value)
updateReminderList(variable ?list, text ?name)
uppercase(text text): text
url(text url)
urlDecode(text input): text
urlEncode(text input): text
vibrate()
wait(number seconds)
waitToReturn()

ENUMS (allowed values, exact spelling)
HTTPMethod: POST | PUT | PATCH | DELETE
IPTypes: IPv4 | IPv6
LLMModel: Private Cloud Compute | Apple Intelligence on Device | ChatGPT
PDFMergeBehaviors: Append | Shuffle
QRCodeErrorCorrection: Low | Medium | Quartile | High
SSHScriptAuthType: Password | SSH Key
URLDetail: Scheme | User | Password | Host | Port | Path | Query | Fragment
abcSortOrder: A to Z | Z to A
airdropReceivingStates: No One | Contacts Only | Everyone
appSplitRatio: half | thirdByTwo
archiveFormat: .zip | .tar.gz | .tar.bz2 | .tar.xz | .tar | .gz | .cpio | .iso
articleDetail: Name | URL | Main Image URL | Number of Words | Excerpt | Body | Published Date | Author | Title
audioFormats: M4A | AIFF
audioQuality: Normal | Very High
audioSpeeds: 0.5X | Normal | 2X
audioStart: On Tap | Immediately
backgroundSound: BalancedNoise | BrightNoise | DarkNoise | Ocean | Rain | Stream | Babble | Steam | Airplane | Boat | Bus | Train | RainOnRoof | QuietNight | Fire | Night
calculationOperation: x^2 | х^3 | x^у | e^x | 10^x | In(x) | log(x) | √x | ∛x | x! | sin(x) | cos(X) | tan(x) | abs(x)
cameraOrientation: Front | Back
cellularDetail: Carrier Name | Radio Technology | Country Code | Is Roaming Abroad | Number of Signal Bars
colorSpace: RGB | Gray
contactDetail: First Name | Middle Name | Last Name | Nickname | Phonetic First Name | Phonetic Last Name | Phonetic Middle Name | Prefix | Suffix | Birthday | Company | Job Title | Department | Contact Photo | Phone Numbers | Email Addresses | Street Addresses | URLs | Relationship to Me | Notes | File Extension | File Size | Creation Date | File Path | Last Modified Date | Name
convertImageFormats: TIFF | GIF | PNG | BMP | PDF | HEIF
countType: Items | Characters | Words | Sentences | Lines
cropImagePosition: Center | Top Left | Top Right | Bottom Left | Bottom Right | Custom
customImageOverlayPosition: Center | Top Left | Top Right | Bottom Left | Bottom Right | Custom
dateAdjustOperation: Add | Subtract | Get Start of Minute | Get Start of Hour | Get Start of Day | Get Start of Week | Get Start of Month | Get Start of Year
dateFormats: None | Short | Medium | Long | Relative | RFC 2822 | ISO 8601 | Custom
dateUnit: sec | min | hr | days | weeks | months | yr
deviceDetail: Device Name | Device Hostname | Device Model | Device Is Watch | System Version | Screen Width | Screen Height | Current Volume | Current Brightness | Current Appearance
deviceUsageType: all | app | website
editEventDetail: Start Date | End Date | Is All Day | Location | Duration | My Status | Attendees | URL | Title | Notes | Attachments
directionsApp: Maps
distanceAccuracy: Best | NearestTenMeters | HundredMeters | Kilometer | ThreeKilometers
distanceMode: Direct | Driving | Walking | Biking
distanceUnit: Miles | Kilometers
encodeVideoSizes: 640×480 | 960×540 | 1280×720 | 1920×1080 | 3840×2160 | HEVC 1920×1080 | HEVC 3840x2160 | ProRes 422
encodeVideoSpeeds: 0.5X | Normal | 2X
eventDetail: Start Date | End Date | Is All Day | Calendar | Location | Has Alarms | Duration | Is Canceled | My Status | Organizer | Organizer Is Me | Attendees | Number of Attendees | URL | Title | Notes | Attachments | File Size | File Extension | Creation Date | File Path | Last Modified Date | Name
eventOccurrenceMode: Next Occurrence | Specified Year
facetimeCallType: Video | Audio
fileDetail: File Size | File Extension | Creation Date | File Path | Last Modified Date | Name
fileLabel: red | orange | yellow | green | blue | purple | gray
fileOrderings: Smallest First | Biggest First | Latest First | Oldest First | A to Z | Z to A
fileSizeFormat: Closest Unit | Bytes | Kilobytes | Megabytes | Gigabytes | Terabytes | Petabytes | Exabytes | Zettabytes | Yottabytes
filesSortBy: File Size | File Extension | Creation Date | File Path | Last Modified Date | Name | Random
flipImageDirection: Horizontal | Vertical
focusModes: Do Not Disturb | Personal | Work | Sleep | Driving
focusUntil: Turned Off | Time | I Leave | Event Ends
generativeResultType: Automatic | Text | Number | Date | Boolean | List | Dictionary
hashType: MD5 | SHA1 | SHA256 | SHA512
holiday: April Fools' Day | Ash Wednesday | Christmas Day | Christmas Eve | Cinco de Mayo | Columbus Day | Day of the Dead | Daylight Saving Time | Daylight Saving Time End | Diwali | Earth Day | Easter Sunday | Eid al-Adha | Eid al-Fitr | Election Day | Father's Day | First Night of Ramadan | Flag Day | Good Friday | Groundhog Day | Halloween | Holi | Inauguration Day | Independence Day | Indigenous Peoples' Day | Juneteenth | Martin Luther King Jr. Day | Memorial Day | Mother's Day | New Year's Day | New Year's Eve | Palm Sunday | Presidents' Day | St. Patrick's Day | Tax Day | Thanksgiving | Valentine's Day | Veterans Day | Workers' Day
holidayYear: 2023 | 2024 | 2025 | 2026 | 2027
imageCombineMode: Vertically | In a Grid
imageDetail: Album | Width | Height | Date Taken | Media Type | Photo Type | Is a Screenshot | Is a Screen Recording | Location | Duration | Frame Rate | Orientation | Camera Make | Camera Model | Metadata Dictionary | Is Favorite | File Size | File Extension | Creation Date | File Path | Last Modified Date | Name
imagePlaygroundStyle: any | animation | genmoji | illustration | sketch | chatgpt
inputType: Text | Number | URL | Date | Time | Date and Time
language: ar-AE | zh-CN | zh-TW | nl-NL | en-GB | en-US | fr-FR | de-DE | id-ID | it-IT | jp-JP | ko-KR | pl-PL | pt-BR | ru-RU | es-ES | th-TH | tr-TR | vn-VN
locationDetail: Name | URL | Label | Phone Number | Region | ZIP Code | State | City | Street | Altitude | Longitude | Latitude
maskImageType: Rounded Rectangle | Ellipse | Icon
measurementUnitType: Acceleration | Angle | Area | Concentration Mass | Dispersion | Duration | Electric Charge | Electric Current | Electric Potential Difference | V Electric Resistance | Energy | Frequency | Fuel Efficiency | Illuminance | Information Storage | Length | Mass | Power | Pressure | Speed | Temperature | Volume
messagesInboxes: Messages | Unknown Senders | Spam | Recently Deleted | Unread | Drafts | Send Later
messagesTapbacks: Love | Like | Dislike | Laugh At | Emphasize | Question
musicDetail: Title | Album | Artist | Album Artist | Genre | Composer | Date Added | Media Kind | Duration | Play Count | Track Number | Disc Number | Album Artwork | Is Explicit | Lyrics | Release Date | Comments | Is Cloud Item | Skip Count | Last Played Date | Rating | File Path | Name
photosLibraryViews: both | personal | shared
podcastDetail: Feed URL | Genre | Episode Count | Artist | Store ID | Store URL | Artwork | Artwork URL | Name
recordingStart: On Tap | Immediately
reminderDetail: Title | Notes | Due Date | Priority | Is Completed | Is Flagged | Completion Date | List | Tags | URL | Images | Has Subtasks | Subtasks | Parent Reminder | Has Alarms | Reminder Location | File Size | File Extension | File Path | Creation Date | Last Modified Date | Name
reminderPriority: Low | Medium | High
repeatMode: None | One | All
roundingPlace: Millions | Hundred Thousands | Ten Thousands | Thousands | Hundreds | Tens | Integer | Tenths | Hundredths | Thousandths | Ten-Thousandths | Hundred-Thousandths | Millionths | Ten-Millionths | Hundred-Millionths | Billionths | 10^
saveToPlaygroundBehavior: always | askWhenRun | never
searchEngine: Amazon | Bing | DuckDuckGo | eBay | Google | Reddit | Twitter | Yahoo! | YouTube
routeMode: Driving | Walking | Transit | Biking
searchRadiusUnit: mi | km | m | ft | yd | in
searchSortOrder: Relevance | Distance
seekBehavior: To Time | Forward By | Backward By
shazamDetail: Apple Music ID | Artist | Title | Is Explicit | Lyrics Snippet | Lyric Snippet Synced | Artwork | Video URL | Shazam URL | Apple Music URL | Name
shortcutDetail: Folder | Icon | Action Count | File Size | File Extension Creation Date | File Path | Last Modified Date | Name
shuffleMode: Off | Songs
soundRecognitionOperations: pause | activate | toggle
statisticOperations: Average | Minimum | Maximum | Sum | Median | Mode | Range | Standard Deviation
stopListeningTrigger: After Pause | After Short Pause | On Tap
textSizes: Accessibility Extra Extra Extra Large | Accessibility Extra Extra Large | Accessibility Extra Large | Accessibility Large | Accessibility Medium | Extra Extra Extra Large | Extra Extra Large | Extra Large | Default | Medium | Small | Extra Small
textTone: friendly | professional | concise
timeDuration: hr | min | sec
timeFormats: None | Short | Medium | Long | Relative
translationLanguage: ar_AE | zh_CN | zh_TW | nl_NL | en_GB | en_US | fr_FR | de_DE | id_ID | it_IT | jp_JP | ko_KR | pl_PL | pt_BR | ru_RU | es_ES | th_TH | tr_TR | vn_VN
usageDuration: today | yesterday | lastWeek | thisWeek | thisMonth | thisYear | specifiedDay | inBetween
videoQuality: Low | Medium | High
weatherDetail: Name | Air Pollutants | Air Quality Category | Air Quality Index | Sunset Time | Sunrise Time | UV Index | Wind Direction | Wind Speed | Precipitation Chance | Precipitation Amount | Pressure | Humidity | Dewpoint | Visibility | Condition | Feels Like | Low | High | Temperature | Location | Date
weatherForecastTypes: Daily | Hourly
webpageDetail: Page Contents | Page Selection | Page URL | Name
wifiDetail: Network Name | BSSID | Wi-Fi Standard | RX Rate | TX Rate | RSSI | Noise | Channel Number | Hardware MAC Address
"""#
}
