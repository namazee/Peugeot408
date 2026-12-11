# Build "Peugeot408" — iOS 26 CarPlay widget app (no Mac, cloud builds)

You are building a personal iOS app called Peugeot408 for my 2025 Peugeot 408 GT (1.6T PureTech, Malaysia). Its main purpose is a set of WidgetKit widgets that show on the CarPlay widget screen (iOS 26+ shows any iPhone widget in CarPlay, no CarPlay entitlement needed). The app itself is the place where I enter data and change settings; the widgets display it.

App name: the public name is **DashCraft** (display name, home-screen and CarPlay label, App Store name, every user-visible text). The Xcode targets, scheme, bundle IDs, App Group and URL scheme keep their internal `Peugeot408`/`peugeot408` names, which users never see (§10). It started as a personal app for me through TestFlight and is now also prepared for the App Store (Phase 15, §10); it is not affiliated with Peugeot/Stellantis or any car maker. Do not use Peugeot logos or the lion emblem anywhere — use my own car photo and original artwork only. Keep the display name in one setting (`PRODUCT_NAME`/`CFBundleDisplayName` in `project.yml`) so I can rename it later.

I do not own a Mac. Everything must build, sign and upload to TestFlight through GitHub Actions on a macOS runner. Never assume I can open Xcode. Generate the Xcode project from a spec file (XcodeGen), and keep every manual step I must do (Apple Developer portal, App Store Connect, GitHub secrets) in a checklist in `SETUP.md`.

## 0. How we work (read this first, every session)

* This file is the spec. On the very first run, save this entire prompt as `docs/SPEC.md` and commit it before writing any code. From then on, `docs/SPEC.md` is the single source of truth for what the app should be.
* Every new session starts the same way: read `docs/SPEC.md` and `CHANGELOG.md`, work out which phase we're on, and continue from there. Don't ask me to paste the prompt again.
* Changes go into the spec first. When I ask for anything new or different later (a new widget, a different colour, a changed behaviour), you must:
   1. Update `docs/SPEC.md` with the change (in the right section, and in the phase list if it adds work), and show me the diff.
   2. Commit the spec change on its own (`spec: …`).
   3. Only then build it, and record it in `CHANGELOG.md`. Never implement something that isn't in the spec. If code and spec disagree, the spec wins; ask me if it's unclear.
* One phase at a time. Build only the current phase. At the end of each phase, stop and wait for me to say "Continue with Phase N". Don't start the next phase on your own.
* Keep `CHANGELOG.md` up to date with which phase is done and anything left over, so a fresh session can pick up where the last one stopped.

Work in phases (below). At the end of each phase: commit, push, make sure the CI build is green, and give me a short summary plus anything I need to do by hand. Ask me before anything that costs money or can't be undone.

## 1. Tech stack and project structure

* Swift 6, SwiftUI, WidgetKit, ActivityKit, App Intents, SwiftData, CoreBluetooth, CoreLocation, MapKit, EventKit, WeatherKit, PhotosUI, MusicKit
* Deployment target: iOS 26.0; iPhone only
* App Intent titles, descriptions and Siri phrases never contain the word "Apple" (App Store Connect rejects such builds, error 90626); say "Music" instead, e.g. "the song playing in Music".
* XcodeGen (`project.yml`) generates the `.xcodeproj` on CI. Do not commit the `.xcodeproj`.
* Targets:
   * `Peugeot408`: main app
   * `Peugeot408Widgets`: widget extension (all widgets + the Live Activity UI)
   * `CarKit`: shared Swift package/framework (models, storage, services, formatting, theme) used by both
   * `CarKitTests`: unit tests
* App Group `group.<bundle-prefix>.peugeot408` shared by app and extension. All widget data lives in a SwiftData store (or JSON files where simpler) in the App Group container.
* Bundle ID prefix: ask me once at the start, then put it in one place (`project.yml` settings) so it's easy to change.
* After any data change in the app, call `WidgetCenter.shared.reloadTimelines(ofKind:)` for the affected widget only.

## 2. CarPlay widget rules (follow these strictly)

* CarPlay shows widgets in stacks on a dedicated screen. Support `.systemSmall` for every widget (this is what CarPlay uses). Also support `.systemMedium` and the Lock Screen accessory families where they make sense, for use on the iPhone itself.
* Treat the CarPlay display as glanceable while driving: one or two big values per widget, short labels, high contrast, no paragraphs, no small print, no scrolling.
* Taps on third-party widgets may do nothing in CarPlay. Design every widget to be fully useful read-only. Add `widgetURL`/`Link` deep links into the app as a bonus for when it's used on the iPhone.
* Use `containerBackground(for: .widget)` and make sure each widget looks right in both the default and the tinted/clear (Liquid Glass) rendering modes. Use `widgetAccentable()` on key values and check with `@Environment(\.widgetRenderingMode)`.
* Remember the widget extension memory limit (~30 MB). Downsample all images to the widget's pixel size before saving them to the App Group.
* Widgets refresh on a budget. Build sensible timelines (pre-computed future entries for countdowns, `Text(date, style: .timer/.relative)` for live-ticking text) instead of relying on frequent reloads.

## 3. Visual design

* Dark-first look for the car: near-black background, Peugeot "Obsession Blue"-style accent (a deep, saturated blue, roughly `#1F4FD8`; put it in one theme file so I can tune it), white primary text, muted grey secondary text, amber for "due soon", red for "overdue".
* SF Pro Rounded for numbers, SF Symbols for icons. Big monospaced digits for countdowns.
* Build a shared `WidgetCard` style in `CarKit` so all widgets look like one family.
* Every widget gets an Xcode `#Preview` with sample data (useful later even though I can't run previews now), and the same sample data powers the placeholder and snapshot states.

### Widget styles (switchable)

* Every widget, every Split/Quad card, and the app's screens come in two complete looks. Settings → Appearance sets the style for the whole app; each Car Slot can override it (Default / Bold / Neon). The aim is attractive and eye-catching, like a gallery of designed tiles rather than one repeated dark card.
   * **Bold:** each data source has its own full-colour background (a soft gradient with a subtle texture), and the colour follows the state:
      * air quality uses the AQI band colours;
      * service and renewals go blue → amber → red;
      * Touch 'n Go is teal, and amber when low;
      * prayer shows a sky that changes with the next prayer (dawn, day, dusk, night);
      * weather shows a sky for the condition and time of day.
     Each tile has one huge centred number, a short caps label, and a large symbol or illustration.
   * **Neon:** a near-black base, and the key value in a bright colour with a soft glow. It has progress rings and arc gauges (service km left of the interval, renewal days, fuel against my best km/L, boost), thin tick rings, and glowing accent lines. It uses the same state colours.
   * Both styles:
      * use rings and gauges wherever a value has a range;
      * show my My Car photo as the hero on car widgets where it fits;
      * keep every value big and glanceable (§2).
   * Tinted / clear rendering: backgrounds and glows step aside, key values stay `widgetAccentable()`, and the warning glyph stays.
   * Both palettes live in `theme/tokens.json`, so Remotion can match.
   * The app's screens use the selected style (the Slots mock, the card previews on the Car and Daily screens, the tab tint), so the phone matches the head unit.
   * Original artwork only; no brand logos.

### Panorama hero (Phase 14)

* One wide "hero" design spread across Car Slots 1–3. Each slot draws its third, so the three tall columns read as one picture, e.g. my My Car photo spanning the screen with big lettering behind it. The gaps between columns stay, because CarPlay draws them.
* A Hero template for it: a greeting, big "408 GT" (or my own text) lettering behind the car, my car photo and a weather line. No brand logos or emblems.
* More Hero templates (Phase 17), all on the panorama canvas, each keeping its text inside one column so nothing is cut by the gaps:
   * **Sunset Road:** an orange-to-purple sky and sun with the road running into the middle column, my car photo on it, the clock and date left, the temperature and weather place right.
   * **Night City:** a city skyline with lit windows under a crescent moon, my car photo in the middle, the greeting and clock left, the date and temperature right.
   * **Cockpit:** three instrument dials, one per column: fuel (km/L) left, a big chrome dial with the clock middle, km to service right.
   * **Live Sky:** the live sky (§4b) across all three columns with hills and my car photo, the temperature left, the greeting top middle and the next prayer countdown right.
   * **Neon Grid:** a retro purple grid floor in perspective under a striped sun, my car photo in the middle, the clock and date left and the temperature and weather place right, in glowing Orbitron.
   * **Glass Info:** soft colour blobs behind three frosted glass panels, one per column: the next prayer and countdown, the weather, and km to service.
  New original stickers for these: city skyline, neon grid floor and striped sun.
* Another round of Hero templates (Phase 18), with the same rules:
   * **Garage:** a dark garage with a brick wall, a warm light cone on my car photo, the clock and date left, the temperature and weather place right.
   * **Coastal Drive:** a sea horizon at golden hour with waves and palm silhouettes, my car photo in the middle, the greeting and clock left, the temperature and weather place right.
   * **Rain City:** the rain background across all three columns with my car photo, the clock and date left, the temperature and weather place right.
   * **Starting Grid:** a carbon panel with five red start lights across the top of the middle column, a chequered strip along the bottom, my car photo, the clock left and km to service right.
   * **Mountain Pass:** layered misty mountains with a winding road, my car photo, the greeting and clock left, the temperature and weather place right.
   * **Departure Board:** three split-flap boards, one per column: the next prayer and its time, the weather, and km to service.
  New stickers: light cone, palms, waves, mountains, start lights and chequered strip. The template gallery gets a **Hero** section (the old Hero template moves there from Car) that always previews at the panorama shape across the full width, whatever the Size picker says. On the Panorama hero screen, "Create a Hero design" lets me pick any Hero template.
* A third round of Hero templates (Phase 19), with the same rules (my car photo in the middle, text kept inside one column):
   * **Highway Lights:** a night highway in perspective with red and white light trails, the clock and date left, the temperature and weather place right.
   * **Paddy Fields:** green paddy terraces under a sunrise with a low sun and mist, the greeting and clock left, the temperature and weather place right.
   * **Rainforest:** layered rainforest canopy with light rays coming through, the clock and date left, the next prayer countdown right.
   * **Monsoon Storm:** dark storm clouds with a lightning bolt and rain streaks, the clock and date left, the temperature and rain line right.
   * **Pit Lane:** a garage with overhead strip lights, tyre stacks and a painted pit box line, the clock left and km to service right.
   * **Blueprint:** a blue technical-drawing grid with dimension lines around my car photo (drawn as white outlines where possible), the clock and date left, km to service right.
  New stickers: light trails, paddy terraces, rainforest canopy, lightning bolt, strip lights, tyre stack and dimension lines. All original artwork.
* One-tap Hero (Phase 19): in the template gallery, tapping a Hero template offers **Use as Panorama** (saves it as a design, selects it on the Panorama hero screen and turns Panorama on, after the same "replaces Slots 1–3" confirmation) and **Customise** (opens the builder, as before).
* New data fields:
   * a time-of-day greeting with my name ("Good morning, …" / "Selamat pagi, …");
   * the weather place and condition ("Kuala Lumpur · Sunny").
* Turning Panorama on asks before it replaces what Slots 1–3 show, and turning it off restores them.
* In the car each slot draws its part of the picture as the widget's content (with plain black behind it), not only as the widget background, because CarPlay can drop widget backgrounds and would leave the slots blank.

### App icon

* Source art: my own icon artwork (generated from a photo of my car), stored in `remotion/assets/icon/` as `icon-default.jpg` (plus `icon-dark.jpg` and `icon-tinted.jpg` if I provide them). This is the master art: don't redraw the car. No logos; the only text is the "DASHCRAFT" wordmark (layer 5).
* Remotion composition `AppIcon` (1024×1024), prop `variant: "default" | "dark" | "tinted"`, built in layers:
   1. Background `#05070D` with a soft radial blue glow (`#1F4FD8` at ~25% opacity) behind the car.
   2. The source image, scaled/cropped so the headlights, light strips and grille sit inside the central 80% safe area.
   3. Glow boost: duplicate the brightest areas (luminance threshold), blur, tint `#7FD4FF`, screen-blend at ~40%, so the lights pop at small sizes.
   4. A subtle vignette and a faint Liquid Glass highlight along the top edge.
   5. Wordmark "DASHCRAFT" (the app name in capitals; it replaced the earlier "GTCP") centred below the car on one line, inside the safe area: wide-tracked (less than before so the nine letters fit), wide sans-serif (open-licence font, recorded in `ASSETS-LICENSES.md`), white with a soft `#7FD4FF` glow (white glow on tinted), sized to be readable at 180 and 120 px. The car moves up slightly to make room; the lights stay inside the safe area. In `IconReveal` the wordmark fades in as the icon settles.
   * If the dark/tinted source images aren't provided, generate them: dark = pure-black background and the car at −15% brightness, lights unchanged; tinted = grayscale with strong contrast, lights brightest.
* `IconPreview` (1920×1080): each variant at 1024, 180, 120, 60 and 40 px on a mock iPhone home screen (light and dark wallpaper) and on a CarPlay-style dark dashboard mock, to judge it at real sizes.
* `IconReveal` (3.5 s; 1080×1080 and 1080×1920): starts black, the light strips draw on top to bottom, the headlights flash on with a bloom, a glow sweeps across, then it settles on the final icon. Used on the app's first-run screen and for sharing.
* `npm run icon` (in `/remotion`) renders `AppIcon-1024.png`, `AppIcon-1024-dark.png`, `AppIcon-1024-tinted.png` (`npx remotion still`), `IconPreview.png` and the `IconReveal` MP4s into `/remotion/out`, and copies the three PNGs into the app's `Assets.xcassets/AppIcon.appiconset/` with a `Contents.json` for a single 1024 iOS icon with Any, Dark and Tinted appearances.
* The default PNG must have no alpha channel: a check script fails the build if it has one.
* The icon render runs in the Remotion GitHub Actions job, which uploads the outputs as artifacts.
* `SETUP.md` notes that a full Icon Composer `.icon` file needs a Mac; these PNG appearances are the no-Mac route and work on iOS 26.

## 4. The widgets

For each widget: an app screen to enter or configure the data, a timeline provider, `.systemSmall` CarPlay layout first, plus empty/placeholder and error states.

### Car and driving

1. Service Tracker
   * App: log odometer readings; define service items with an interval in km and/or months (presets: engine oil & filter, tyre rotation, brake pads check, wheel alignment check, air filter, spark plugs, battery check). Allow a one-off item such as "alignment check after rim swap".
   * Estimate current mileage between readings from the average daily km.
   * Widget: the most urgent item, e.g. "Oil service · 1,240 km / 23 days", coloured by urgency. The medium size shows the top 3.
2. Fuel Log
   * App: add fill-ups (date, odometer, litres, RM total, RON95/RON97, full tank yes/no). Compute km/L with the full-to-full method. Allow tagging a "mod" event (e.g. exhaust change) so I can compare consumption before and after.
   * Widget: last price per litre, average km/L (last 3 fills), RM spent this month.
3. Road Tax & Insurance
   * App: expiry dates for road tax (LKM), insurance, and optional extras (driving licence, Puspakom, etc.).
   * Widget: the nearest renewal with a days-left countdown; amber at ≤30 days, red at ≤7 days or overdue. Also schedule a local notification 30 and 7 days before.
4. Parking
   * App and App Intent/Shortcut: "Save parking" stores GPS location, time, and optional floor/bay/note (e.g. "IOI City Mall, B2, pillar C14"). Also offer an option to auto-save when the iPhone disconnects from CarPlay, if feasible; otherwise document a Shortcuts automation for it in `SETUP.md`.
   * Widget: location name, floor/bay, "parked 2h 14m ago" (live relative time).
5. Live OBD2 (Live Activity): build this last.
   * CoreBluetooth client for a BLE ELM327-type OBD2 dongle (e.g. Vgate iCar Pro BLE / OBDLink CX). Make the BLE service/characteristic UUIDs configurable and add a dongle scan screen.
   * Read: coolant temp (PID 0x05), intake manifold pressure (0x0B) minus barometric pressure (0x33) = boost in bar, battery voltage (`ATRV`), RPM (0x0C). Also read: vehicle speed in km/h (0x0D), intake air temp in °C (0x0F), throttle position % (0x11), calculated engine load % (0x04) and fuel level % (0x2F). RPM, boost and speed are read every poll; the others less often (throttle and load every 2nd, coolant every 3rd, battery and intake air every 5th, fuel every 10th) so the poll stays quick. These extra values show on the app's Live OBD2 screen and in the card "Value" picker (§4b); the Live OBD2 widget keeps the original four (boost, RPM, coolant, battery) and the Live Activity shows the four values I choose (below). Poll at a modest rate and handle unsupported PIDs gracefully (PSA/Stellantis ECUs may not report every PID). Each command's timeout applies to that command only; a late timeout from an earlier command must never cancel a newer one (the first PID after connecting can take several seconds while the adapter searches for the car's protocol).
   * Show the values in an ActivityKit Live Activity (which CarPlay displays) while a "Drive session" is running. Also write the latest values to the App Group so a normal widget can show the last-known values with a timestamp.
   * The iPhone does all the reading; the head unit only shows what the phone sends. The Live Activity is the fast view (updated every 2 s). Widgets and slot cards are snapshots that CarPlay redraws only when asked, so while a session runs the app saves the latest values and asks the Live OBD2 widget and every slot showing OBD2 to redraw: every 5 s while DashCraft is open on the iPhone (iOS doesn't count these against the widget budget), and every 60 s while it runs in the background (these do count, so on long drives iOS may slow them down). The Live OBD2 screen says this, and that the Live Activity is the quickest way to watch values in the car.
   * Add a demo mode with simulated values so the Live Activity can be tested without a dongle.
   * Drive panel values: on the Live OBD2 screen I choose which four values the Live Activity (the Drive session panel in CarPlay and on the Lock Screen) shows, in order, from all nine. Default: Boost, RPM, Coolant, Battery. Picking a value that's already on the panel swaps the two, so there are never duplicates. In the Dynamic Island the first two are the big values and the other two sit below; the compact view shows the first value. Values on the panel are read at least every 2nd poll (fuel level every 5th; it changes slowly), on top of the normal schedule. The choice is saved in the App Group and applies from the next update, also during a running session.
   * Auto-start: App Intents "Start Drive Session" and "Stop Drive Session" (also listed as App Shortcuts). Start connects to the saved dongle and starts the session and its Live Activity, also when DashCraft runs in the background; if the dongle doesn't answer, it tries once more after 5 s; with no dongle picked, or when both tries fail, the shortcut ends with a clear message. If a session is already running it does nothing. Stop ends the running session (nothing happens if none is running). The connect-sound automation guide (§4b) gets an optional step: add "Start Drive Session" below "Play Connect Sound"; the disconnect guide adds "Stop Drive Session". The Live OBD2 screen has a "Start automatically in the car" row that opens the connect guide.

### Daily life

6. Prayer Times
   * Primary source: JAKIM e-Solat API, zone SGR01 by default (covers Sepang/Cyberjaya), with a zone picker and an "auto from location" option. Endpoint pattern: `https://www.e-solat.gov.my/index.php?r=esolatApi/TakwimSolat&period=month&zone=SGR01`. Verify the current response format before coding against it.
   * Fallback: offline calculation (e.g. the Adhan Swift library) using JAKIM-style parameters, in case the API is down.
   * Cache a month ahead in the App Group. Widget: next prayer name, time, and a live countdown. When the prayer time arrives the countdown stops at 0:00 (it never counts up past it) until the card moves on to the next prayer; the same goes for every prayer and iftar countdown in slots and Studio designs. Medium size shows all 5 times for today.
   * Keep this module self-contained in `CarKit/PrayerTimes`. I'll reuse it in another app later.
   * Prayer-time alert (Phase 21): Daily → Prayer Times → "Alert at prayer time", off by default. When on, a local notification arrives at each chosen prayer's start (Subuh, Zohor, Asar, Maghrib, Isyak; all five ticked by default; never Syuruk), titled with the prayer and time, e.g. "Asar · 4:32 PM", body "It's time for Asar (SGR01).". It works with DashCraft closed and shows in CarPlay like other notifications. Sound: the iPhone's default, any built-in DashCraft sound (not Voice cues) or an imported clip, converted for notifications (iOS plays at most 30 s). The next 7 days are scheduled (at most 35 alerts), and rescheduled whenever prayer times refresh, the zone changes or the alert settings change. Uses notification permission (asked when turned on); if it's denied, the screen says so with a link to Settings. The settings live outside the PrayerTimes module (with the app's sound settings). Silent mode and Focus can still silence it; the footer says so. DashCraft bundles no azan recording; an imported clip can be used.
7. Commute
   * App: save Home and Work (APU, Bukit Jalil) locations.
   * Widget: ETA and travel time to whichever is relevant (to Work in the morning, Home after 4pm, configurable) using MapKit `MKDirections`, plus my next calendar event (EventKit: read in the app and cache in the App Group if extension access is a problem).
8. Weather & Haze
   * WeatherKit (add the capability and include the attribution Apple requires): current temp, rain in the next hour or the next rainy hour today.
   * Air quality: use an API that covers Malaysia (e.g. WAQI/aqicn.org with a free token, or OpenWeather Air Pollution). Make the provider swappable, store the API key safely (not hard-coded in git), and show the API value colour-coded (Malaysian API bands: Good / Moderate / Unhealthy / Very Unhealthy / Hazardous).
9. Touch 'n Go Reminder
   * No API exists, so this is manual: I enter my balance after top-ups and tolls (quick +/- buttons), and set a low-balance threshold.
   * Widget: balance and "Top up soon" when below the threshold.

### Map, Music and Photos (widget versions; no live navigation or audio)

CarPlay widgets can't play audio or run navigation (those need Apple CarPlay entitlements), so build display-only versions:

10. Map Snapshot: `MKMapSnapshotter` image rendered in the timeline provider. Show the parked-car location when a parking spot is saved, otherwise the route/area to the next commute destination. Dark map style, with a pin in the accent colour.
11. Music: an Apple Music card via MusicKit (ask for authorisation in the app): a featured playlist or recently played item with artwork and title. Add interactive App Intent buttons (play/pause/next for the system music player) only if they work; it must still look complete without them. Note in `SETUP.md` that Spotify's now-playing info isn't available to third-party widgets.
12. Photo Frame: pick photos in the app (PhotosPicker, e.g. family photos), downsample them into the App Group, and have the widget rotate through them every 30–60 minutes using timeline entries. Allow a configurable album/selection via an App Intent widget configuration.
13. Synced lyrics (Phase 13):
   * A Lyrics widget, a Lyrics card for slots, and a Live Activity version.
   * It shows the current song's lines: 1, 3 or 5 at once, with the active line big and bright, the previous line faded, and the next line dimmer.
   * The song and playback position come from the Apple Music system player (MusicKit / `MPMusicPlayerController.systemMusicPlayer`).
   * Time-coded lyrics come from the free LRCLIB service (no key). They are cached in the App Group and fetched only for songs I play.
   * Each line becomes a pre-scheduled timeline entry (or Live Activity update), so lines change without the app running. Sync is approximate and is re-anchored whenever the app sees the player.
   * Settings: number of lines, text size, accent colour, an optional translation line when LRCLIB has one.
   * Spotify isn't supported: other apps can't read its now-playing data. Say so in the app and in `SETUP.md`.
   * When a song has no synced lyrics, show the title and artist instead (or plain lyrics if that's all there is).
   * Personal use; lyrics are fetched on demand and never bundled.
   * The App Store build leaves this whole feature out (§10 Build flavours): LRCLIB lyrics are only in my personal TestFlight builds.

## 4b. Customisation studio (design it in the app → the head unit updates by itself)

Goal: I set things up once in the app, and my car's CarPlay screen reflects it automatically. I should never have to dig back into iPhone Settings → CarPlay → Widgets after the first setup.

### The "slot" system (the core of this)

* Provide 5 generic widgets named "Car Slot 1" to "Car Slot 5" (one widget kind each, `.systemSmall` + `.systemMedium`). I add them to my CarPlay widget stacks once.
* In the app, a Slots screen lets me assign any design to any slot: one of the data widgets from section 4 (service, fuel, prayer…), a template, or a custom design from the builder. I can reorder slots by dragging.
* Simple first (Phase 20): the Slots screen shows the car-screen mock at the top (tap a slot, or a card in a Split/Quad slot, to change it), then "Undo setup" (when there is one), Panorama hero, and a "More options" page holding the slot order list (drag to reorder) and the flash test. The slot editor opens with the preview and "Pick what it shows": a grid of big live previews of every data widget and every saved Studio design. Tapping one selects it, with a checkmark, for the slot (or, in a Split/Quad slot, for the card that was tapped; the first card if the slot itself was tapped) and the preview updates; Save applies it. Everything else (Look, Layout, the per-card pickers including Custom text, the OBD2 "Value" picker, Centre picture, text and background, Rotate by time of day, Reset) sits under "More options", collapsed when the editor opens.
* Assignments live in the App Group. Saving a slot calls `WidgetCenter.shared.reloadTimelines(ofKind:)` for that slot, so the head unit changes within seconds the next time CarPlay draws it.
* Each slot can optionally rotate between up to 3 assigned designs on a schedule (e.g. prayer times at dawn and dusk, service tracker otherwise) or by time-of-day rules. Use timeline entries for this, not reloads.
* Keep the dedicated widgets from section 4 too, for people who'd rather add them individually. The slots are the main path.
* Picture instead of an icon (simple text slot designs and cards): besides the SF Symbol icons, I can pick a picture: my current My Car photo (live, with my paint colour and plate), any built-in My Car photo (always in its original colours, whatever paint colour I picked in My Car, but with my plate), or one I upload (PhotosPicker). Uploaded pictures are downsampled, keep their transparency, and have empty transparent margins trimmed. The picture is always shown whole (fit, never cropped) at the largest size the slot allows, with the big value and label beside or below it (or alone if I leave the text empty).
* Background colour for simple text slot designs (and Custom text cards): Dark, Blue, or **any colour** from a colour picker, with quick swatches including the 408's Malaysian paint colours. In the Bold look the tile is that colour (with the same sheen and texture as the data tiles). In the Neon look it's the glow colour on near-black. "Dark" is always a near-black tile.
* Single-layout slot extras (any content, data source or custom text):
   * **Centre picture:** my My Car photo, any built-in photo, or an uploaded picture, drawn whole in the middle of the tile, with the label at the top and the big value at the bottom, so a single slot isn't plain in the middle.
   * Custom text: **text alignment** Left / Centre / Right.
   * Custom text: **text size per line**, separate sliders for the big value and the small label (about 70–150%), still shrinking to fit so nothing is cut off.
* Split-card slot layouts. My 408's head unit shows 3 columns of tall widgets (Slot 1–3 visible), and the car controls the column count, so each slot can be split into several cards for more information:
   * Each Car Slot has a layout setting: "Single" (1 card, the original behaviour), "Split" (2 cards stacked top/bottom, the default), or "Quad" (2×2, icon + value only).
   * Each card in a layout is assigned its own data source or design (any widget from section 4 or the Studio), so 3 visible slots in Split = 6 cards on screen.
   * Split card design: icon + short label + one large value, with minimum font sizes so it stays readable on the car screen; a thin divider or gap between cards; the "due soon/overdue" colours still apply per card.
   * Quad: icon + value only, no labels; the app warns that it's harder to read while driving.
   * A Live OBD2 card in a Split or Quad layout has a "Value" picker: RPM, Coolant, Boost, Battery, Speed, Intake air, Throttle, Engine load or Fuel level (Boost by default, as before), so two OBD2 cards can show different values. The card's icon, label and gauge follow the chosen value.
   * The Slots tab mock CarPlay screen shows the real 3-column layout with split cards, and I can tap any card to change it.
   * Default setup: Slot 1 = Next prayer / Road tax, Slot 2 = Service tracker / Fuel log, Slot 3 = Weather & haze / Parking.
   * Slots 4 and 5 stay available for stacking behind the visible columns (Smart Rotate).
   * The "flash all slots" test labels each card, e.g. "Slot 2 · Top ✓" / "Slot 2 · Bottom ✓".
* First-run onboarding walks me through the one-time step (add Car Slot 1–5 in Settings → General → CarPlay → [car] → Widgets, 5 per stack) with screenshots, plus a "Test: flash all slots" button that pushes an identifying design ("Slot 3 ✓") to each slot so I can check which is which in the car.

### Templates (ready-made styles)

* A template gallery with live previews using my real data. Styles: Sporty (carbon texture, red/blue accents, gauge-like arcs), Minimal (big number, thin label), Premium (dark glass, fine serif accents), Dashboard (multi-value grid), Photo (full-bleed image with a caption), Clock (analogue and digital variants), Countdown, and Anniversary ("Married 9 years, 213 days" / days until an event).
* Every template can be bound to any data source (e.g. Sporty + Fuel Log, Minimal + Prayer Times).
* More eye-catching templates, added to the ones above:
   * **Bold Tile:** a solid, vivid colour that follows the bound source's state, with one huge centred number and a caps label.
   * **Neon Ring:** black, a glowing progress ring and a glowing value.
   * **Twin Gauges:** two arc gauges side by side (the primary and secondary values).
   * **Aurora:** a vivid multi-colour gradient behind a huge value.
   * **Sunset Drive:** an orange-to-purple sky with a sun and an open road.
   * **Night Drive:** a deep navy glow, my My Car photo and a glowing value.
   * **Showroom:** a spotlight behind my My Car photo, with my plate.
   * **Racing Stripes:** a bold colour with diagonal stripes and the value in Orbitron.
   * **Starry Night:** a starfield with a crescent and the prayer countdown.
   * **Big Date:** a calendar page with the weekday, a giant day number and the month.
   * **Year Progress:** this year's percentage, with a progress bar.
   * **Retro LED:** an amber digital clock with a soft glow on black.
  To draw these, the design model gains:
   * a multi-colour (aurora) gradient and a radial spotlight background;
   * a progress ring and a progress bar layer;
   * an optional glow on any layer;
   * calendar fields (weekday, day of month, month, year progress);
   * new original stickers (sun, road, starfield).
  All of these are optional fields, so saved designs still load. The gallery groups templates (Data, Car, Clock & Date, Special) so the new ones are easy to find, and every new template is also available in the builder.
* Realistic templates (Phase 16), added to the ones above. Each has its own Small and Medium layout (not the small one stretched), shows my real data in the gallery preview, and can be bound to any data source like the others:
   * **Chrome Dial:** a realistic instrument dial: black face, numbered tick marks, a red needle pointing at the value's progress, a chrome bezel and the value in the centre. Medium: two dials (the main and second values) either side of a digital readout, like an instrument cluster.
   * **Fuel Gauge:** a half dial marked E, ½ and F with a fuel-pump icon and a needle at the value's progress, with the value under it. Medium: the gauge on the left, the value, label and second value on the right.
   * **Odometer:** the value on rolling-counter wheels (white digits in dark boxes, the last box red) on brushed metal, with the label engraved above. Medium adds the second value as a smaller counter.
   * **Highway Sign:** a green road-direction sign with a white border, an arrow, and the label and value in white sign lettering (e.g. "SERVICE  1,240 km", "HOME  24 min"). Medium: two lines (main and second value), like a two-destination sign. Generic, not copied from any real sign.
   * **Leather Stitch:** dark leather grain with a stitched border and the value in pressed lettering. Medium adds the label and second value.
   * **Digital Cockpit:** a dark glass display with thin cyan lines, the label top-left, a big value in Rajdhani and a segmented bar that fills with the value's progress. Medium adds the second value and a row of small status icons.
   * **Head-Up Display:** a dark windscreen gradient with a faint horizon and lane lines in perspective, and the value in glowing green HUD lettering. Medium puts the value left and the label and second value right.
   * **Frosted Glass:** soft, blurred colour blobs behind a frosted glass panel with the icon, a big value and the label. Medium adds the second value on its own glass panel.
   * **Live Sky:** a sky that follows the time of day (dawn, day, dusk, night, with sun or moon and stars), using today's Syuruk and Maghrib prayer times for sunrise and sunset (fixed 7:15 am and 7:20 pm when there are no prayer times), behind the value. It changes on its own through the day.
   * **Boarding Pass:** a ticket with notches and a perforated line: "FROM" and "TO" in big letters (Home and Work by default, editable), the value as the "departs" time on the stub. Medium is the full ticket; Small shows the stub only.
  To draw these, the design model gains (all optional or new cases, so saved designs still load, and every new piece is also available in the builder):
   * a dial layer with two styles (instrument and fuel), drawing its own ticks, numbers and needle;
   * an odometer layer that draws the value's characters on counter wheels;
   * a segment count on the progress bar layer;
   * a leather texture, a frosted-glass background and a live sky background;
   * new original stickers: stitching, sign frame, road arrow, HUD horizon lines, ticket (with notches and perforation) and a frosted glass panel (the frosted-glass background draws only the blurred colour blobs, so a design can have one or two panels).
  The gallery shows these first, in a new **Realistic** section, marked "New". Every realistic template gets a render test from JSON in both sizes.
* More realistic templates (Phase 17), added to the Realistic section with the same rules (own Small and Medium layouts, any data source, marked "New"):
   * **Split-Flap:** the value on split-flap tiles (white characters on dark tiles with a hairline split across the middle), the label above in small caps. Medium is a departure board: two rows, the label and value, then the second value.
   * **Neon Sign:** a dark brick wall with a glowing neon tube frame (pink) and the value in glowing cyan neon lettering. Medium adds the label in pink neon and the second value.
   * **Wood Trim:** walnut wood grain with a thin brass inlay frame and the value in engraved brass serif lettering. Medium adds the label and second value.
   * **Car Stereo:** a dark faceplate with an amber LCD panel showing the value in mono lettering. Medium adds a radio tuning scale (numbers and a red needle) above the LCD and the label beside it.
   * **Navigation:** a night-mode street map drawn in code (blocks, roads, a blue route line and a pin) with the value in a pill. Medium: the map on the left, a turn arrow, the value and the second value on the right.
   * **Rainy Window:** blurred city lights (bokeh) behind raindrops on glass, with the value in big white lettering. Medium adds the label and second value.
   * **Parking Ticket:** a thermal-paper ticket with zigzag torn edges and the label, value and second value in black mono lettering. Medium is the ticket turned slightly, on a light grey car-park floor (so the black lettering keeps its contrast).
   * **Number Plate:** the value on a black number plate with white lettering and a chrome edge (a generic plate, no country marks). Medium adds the label and second value beside the plate.
  To draw these, the design model gains (new cases, so saved designs still load, and every piece is in the builder):
   * a split-flap layer that draws the value's characters on flap tiles;
   * wood and brick textures;
   * a rain background (two bokeh colours);
   * new original stickers: neon tube frame, thermal ticket, plate frame, radio tuning scale, street map and LCD panel.
* Another round of realistic templates (Phase 18), added to the Realistic section with the same rules:
   * **Shift Lights:** a row of shift-light LEDs (green, then amber, then red) lit by the value's progress over a carbon panel, with the value in big digital lettering. Medium adds the label and second value beside it.
   * **Polaroid:** my My Car photo in a white instant-photo frame pinned to a cork board, with the value as the caption. Medium adds a sticky note with the second value.
   * **Sticky Note:** a yellow sticky note with tape on a cork board, the label and value in bold marker-style lettering. Medium: two notes (the value and the second value).
   * **Dot Matrix:** an overhead LED board: a black panel with a fine dot grid and the value in amber dot-style lettering. Medium adds the label and second value on a second line.
   * **Chalkboard:** a green chalkboard with chalk smudges, the label and value in white chalk lettering and a chalk underline. Medium adds the second value.
   * **Thermometer:** a glass thermometer whose red column fills with the value's progress, with the value beside it. Medium adds the label and second value.
   * **Battery:** a big battery shape whose cells fill with the value's progress (green, amber when under 30%, red under 15%), with the value inside. Medium adds the label and second value.
   * **Speed Sign:** a round white road sign with a red ring and the value in black sign lettering, on a pale roadside sky. Medium adds the label and second value beside the sign. Generic, not copied from any real sign.
  New pieces: a shift-lights layer, a thermometer layer and a battery layer (each filled by a field's progress); cork and chalkboard textures; stickers: instant-photo frame, sticky note, dot-matrix panel and speed-sign disc.
* More templates in the other sections (Phase 18), marked "New", each with its own Small and Medium layout:
   * **Flip Clock** (Clock & Date): the time on split-flap tiles, with the date below.
   * **Word Clock** (Clock & Date): the time in words to the nearest five minutes ("HALF PAST TEN", "TEN TO ELEVEN"), in big lit capitals over a faint grid of letters. New data field: time in words; the widget timeline has an entry every five minutes.
   * **Hijri Date** (Clock & Date): today's Islamic date in Malay month names ("6 Jamadilakhir 1448"), calculated with the Umm al-Qura calendar (it can differ by a day from JAKIM's official date, and it changes at midnight, not Maghrib), with a crescent and the Gregorian date. New data field: Hijri date.
   * **Moon Phase** (Special): tonight's moon drawn in its real phase (calculated from the date) on a starfield, with the phase name ("Waxing crescent"). New layer: moon phase; new data field: moon phase name.
   * **Vinyl** (Data): a vinyl record with grooves and a coloured centre label, and the value beside it; bindable to any source (the README preview shows it with Music).
   * **Comic Pop** (Data): a bold halftone background with a comic burst behind the value; bindable to any source.
  New pieces: a halftone texture; stickers: vinyl record, comic burst and letter grid.
* A third round of templates (Phase 19), marked "New", each with its own Small and Medium layout:
   * **Tachometer** (Realistic): a big rev-counter dial (0–8 with a red zone) whose needle follows the value's progress, the value in a small window. Medium adds the label and second value. Any data source.
   * **Compass** (Realistic): a compass rose with the needle pointing by the value's progress and the value in the centre. Medium adds the label and second value. Any data source.
   * **Cassette** (Realistic): a cassette tape with the label and value written on its paper label and reels. Medium adds the second value. Any data source.
   * **Neon Tube** (Realistic): the value in bent glowing glass-tube lettering on a dark brick wall with mounting clips. Medium adds the label in a second colour. Any data source.
   * **Glow Orb** (Realistic): a glass sphere that fills with glowing liquid by the value's progress, the value below it. Medium adds the label and second value. Any data source.
   * **Postage Stamp** (Realistic): a stamp with a perforated edge, a small illustration (my car photo if set), the value as the denomination and a round postmark. Medium adds the label and second value. Any data source.
   * **Tear-off Calendar** (Clock & Date): a paper day-calendar page with rings at the top, the weekday, a big day number and the month, plus the Hijri date small at the bottom.
   * **LCD Watch** (Clock & Date): a retro digital watch face with grey LCD segments, the time, weekday and date.
  New pieces: a tachometer dial (needle by progress), a compass rose, a glow orb (fill by progress), a perforated stamp edge; stickers: cassette tape, neon tube clips, calendar rings and postmark.
* One-tap use (Phase 19): tapping a template in the gallery offers **Use on Slot 1–5** (saves it as a design with the chosen data source and size, puts it on that slot and reloads the widgets; on a Split or Quad slot it replaces the slot with a Single layout after a warning) and **Customise** (opens the builder, as before).
* Ready-made setups (Phase 19): a **Setups** section at the top of the gallery, each filling all five slots in one tap, after a confirmation. Before applying, the current slots (and Panorama setting) are saved, and an **Undo setup** button on the Slots tab brings them back until another setup is applied. The setups:
   * **Daily Driver:** Slot 1 Prayer / Weather, Slot 2 Service / Fuel, Slot 3 Parking / Road tax (all Split), Slot 4 Commute, Slot 5 Touch 'n Go. App look.
   * **Night Cruise:** Neon look on every slot; Slot 1 the Digital Clock template, Slot 2 Weather / Live OBD2, Slot 3 Fuel / Parking (Split), Slot 4 Prayer, Slot 5 Music.
   * **Road Trip:** Slot 1 Commute / Weather, Slot 2 Fuel / Touch 'n Go, Slot 3 Parking / Service (all Split), Slot 4 Map, Slot 5 Prayer.
   * **Ramadan:** Slot 1 the Ramadan seasonal design (iftar countdown), Slot 2 the Hijri Date template, Slot 3 Prayer / Weather (Split), Slot 4 Service, Slot 5 Fuel.
  Setups turn Panorama off (it would cover Slots 1–3).
* Seasonal packs for Malaysia that the app can switch to automatically on the right dates: Hari Raya Aidilfitri, Ramadan (with an iftar countdown using the prayer module's Maghrib time), Aidiladha, Merdeka/Malaysia Day, Chinese New Year, Deepavali, Christmas, New Year. All original artwork, drawn in SwiftUI shapes/SF Symbols or as bundled assets generated in Remotion; nothing copied from other apps.

### Custom builder

* A layer-based editor (a canvas in the exact aspect ratio of the CarPlay small and medium widgets, with a safe-area overlay): background (solid, gradient, photo, texture), car photo, text, SF Symbols icons, stickers (a bundled set of original stickers), and data fields (any value from section 4: next prayer, km to service, km/L, TnG balance, days to road tax, parking time, etc.).
* Per layer: position, size, rotation, opacity, font (system fonts plus a few bundled open-licence fonts), colour, shadow. Snap-to-grid, undo/redo, duplicate, lock.
* Store designs as a versioned Codable JSON model in the App Group. The widget extension renders that JSON with SwiftUI, so builder previews and the car look identical. Write snapshot/unit tests that render each template from JSON.
* Enforce glanceability: warn when text is too small for CarPlay or the contrast is too low (WCAG contrast check), and limit each design to 2 data fields in `.systemSmall`.
* Export/import designs as files (share sheet) so I can back them up or share them.

### My car as the hero image

* Pick a photo of my 408 GT, then use one-tap background removal with Apple's Vision framework (`VNGenerateForegroundInstanceMaskRequest`, fully on-device). Allow manual touch-up (erase/restore brush), then save it as a transparent PNG downsampled for widget size.
* Built-in default photos: a few photos of my 408 that I supplied (already cut out, transparent background), bundled with the app so My Car works before I pick my own. The lion badges are removed with a smooth fill (no visible mosaic or grid), so no Peugeot emblem shows. I can pick one of these in My Car, and choosing my own photo (above) still works and replaces it. The side view is used until I choose.
  * Studio renders: six more built-in photos of my 408 that I supplied (front, front ¾, side, rear ¾, rear, front detail) supplied already cut out (transparent background), so no on-device background removal is needed. The paint colour and plate work the same as on the other built-in photos. Any badge or wheel-cap logo is removed the same way.
  * Paint colour (built-in photos only): a colour picker with swatches of the 408's Malaysian colours (Obsession Blue = original, Elixir Red, Okenite White, Selenium Grey, Perla Nera Black) plus any colour. Only the body paint is recoloured on the device (keeping its shading): windows (traced per photo), plates, lights and their glow, trim and tyres stay as they are.
  * Number plate (built-in photos only): the plate text I type in My Car is drawn over the white "408" show plate on the photos where a plate is visible, in Malaysian style (black plate, white characters), following the plate's perspective and matched to the photo's lighting and sharpness so it looks real. With no plate text, the original plate stays.
  * Plate font: I can pick the plate's font from a few styles (classic bold, condensed, monospaced, rounded, Orbitron, Rajdhani; bundled or system fonts only). The same font is used by the plate layer in Studio designs.
* A ready-made "My Car" template: the cut-out car over a gradient in Obsession Blue, with a chosen data line underneath (e.g. "Oil service in 1,240 km"), plus an optional number-plate-style label (text I type in).

### Connect sound (plays when CarPlay connects)

* iOS doesn't let an app play a sound automatically when CarPlay connects, so implement it the supported way:
   * An App Intent "Play Connect Sound" (with the sound selection as a parameter) that plays through the current audio route (so it comes out of the car speakers), at a set volume, with ducking.
   * The shortcut runs DashCraft in the background, where iOS only lets an app start audio that can mix with others. So the sound's audio session ducks **and** mixes with other audio. If iOS still refuses to start it (for example while the car is switching audio), it tries again every half second for up to 3 seconds, then once more without ducking. If that fails too, the shortcut's error message includes iOS's error code.
   * The car can take a few seconds after CarPlay connects to switch its audio to the iPhone, and a sound played before that is lost. So when the shortcut runs (not for "Test sound"), it first waits until the audio route reaches the car (a CarPlay, Bluetooth or USB car audio output), for up to 6 seconds, then waits about 1 more second for the car to settle, then plays. If the car never appears in the route, it plays anyway when the 6 seconds are up.
   * The app guides me step by step to create a Shortcuts personal automation: "When CarPlay connects → Play Connect Sound", set to run immediately without asking. Provide a screen with the exact steps and screenshots, and a "Test sound" button.
* A bundled library of original sounds (generate them yourself or use clearly licensed free sounds and record the licence in `ASSETS-LICENSES.md`): clean chimes, a soft "welcome" tone, sporty engine-style revs, and a spoken "Welcome back" made with on-device `AVSpeechSynthesizer` in English or Malay with my name.
* Let me import my own audio file (trim in-app to ≤15 seconds for imported clips, so a full travel doa fits; built-in sounds stay ≤5 seconds).
* Optional matching "disconnect" automation that also triggers Save Parking (ties into the Parking widget).
* Sound packs (Phase 12). The library grows into packs, each with several sounds and a preview button:
   * **Engine starts:** real recordings (V8, V12, flat-six, turbo four, rotary or similar, and EV whine) taken only from public-domain (CC0) sources such as Freesound. Each file's source, author and licence goes in `ASSETS-LICENSES.md`. Ask me before downloading.
   * **EV whoosh, Luxury, Retro arcade, Minimal pings, Sci-fi:** original sounds synthesised by `tools/make-sounds.py`.
   * **Voice cues:** short spoken lines ("Drive safe", "Welcome back", "CarPlay connected", Malay versions too), made on-device with `AVSpeechSynthesizer` and a choice of voices.
   * Every built-in sound is trimmed to at most 5 seconds (imported clips to at most 15) and loudness-normalised, so none is much louder than the others. Imported clips are normalised the same way.
   * A separate sound choice for disconnect, as well as for connect.
   * No sounds are copied from other apps or websites.
* Car connection (Phase 21). Not every car has CarPlay, so the automations can start from any of four triggers, all Shortcuts personal automations set to run immediately:
   * **CarPlay** (connects / disconnects), as before.
   * **Bluetooth**: when the car's Bluetooth (picked by name in Shortcuts) is connected / disconnected.
   * **Charger**: when a charger is connected / disconnected. The guide warns that it also runs when charging at home or work.
   * **Driving Focus**: when Driving Focus turns on / off. The guide says how to make Driving Focus turn on by itself (Settings → Focus → Driving → While Driving: Automatically, or when connected to car Bluetooth).
   * First launch asks "How do you connect to your car?" (CarPlay, Bluetooth, Cable/charger, No connection: Driving Focus), on a new page after the welcome page; Skip keeps CarPlay. The choice is saved with the sound settings (older files: CarPlay) and can be changed in Studio → Connect sounds ("Your car connects by"). The connect and disconnect guides, the Live OBD2 "Start automatically in the car" row and the wording on the Connect sounds screen ("When your car connects") follow it. Start Drive Session still needs the OBD2 dongle in range; the sound waits up to 6 s for car audio as before, then plays anyway (with a charger or Driving Focus it may play through the phone).
* Animated guides (Phase 21): each automation guide opens with "Watch it", a walkthrough that plays by itself: the drawn screens of each step in turn, about 3 s each, with a pulsing tap mark on the row to tap and the step's text underneath; it loops, and can be paused. When a real screen recording for that guide is bundled (the Phase 8 clips, named `Guide-<trigger>-<connect|disconnect>.mp4`), the recording plays instead.
* Doa tip (Phase 21): the Imported section of Connect sounds has a tip: to set off with Bismillah or the travel doa (doa naik kenderaan), record it yourself in Voice Memos, or import a recording you have the right to use, then trim it (up to 15 s). DashCraft bundles no recitations.

### Sync behaviour

* Any edit in the builder, templates, slots or data shows on the CarPlay head unit without opening Settings: it all goes through the App Group plus `reloadTimelines`. Document in the app that CarPlay may take a moment to redraw, and that the car screen redraws faster after reconnecting.
* Also mirror the slots as iPhone Home Screen/StandBy widgets for free (the same widget kinds work there).

## 5. The app (iPhone)

* Tab layout: Slots (what's on my head unit right now, as a mock CarPlay screen showing all 5 slots with live data; tap a slot to change it), Studio (templates, custom builder, seasonal packs, my car photo, connect sounds), Car (service, fuel, renewals, parking, OBD2), Daily (prayer, commute, weather, TnG), Settings (Map, Music and Photos setup live under Studio → Data sources).
* Settings: units, theme accent colour, prayer zone, home/work locations, API keys, OBD2 dongle, data export/import as JSON (for backup), "Reload all widgets" button.
* A "How to add to CarPlay" screen: Settings → General → CarPlay → [car] → Widgets, up to 5 widgets per stack, Smart Rotate on/off.
   * Include a tip for Google Maps' own CarPlay ETA widget (ETA, distance and next turn while Google Maps navigates). Other apps can't read Google Maps' navigation, so don't rebuild it: add Google's widget to the same stack as a Car Slot, and Smart Rotate brings it forward while navigating.
* Accessibility: Dynamic Type in the app and VoiceOver labels on widgets.

## 6. CI/CD: GitHub Actions → TestFlight (no Mac)

* Workflow `ios.yml` on a macOS runner with Xcode 26 selected (pick the runner image that has it; fail with a clear message if not).
* Steps: install XcodeGen → generate the project → resolve packages → run `CarKitTests` on an iOS simulator → archive → export IPA → upload to TestFlight.
* Signing without a Mac: use App Store Connect API key authentication with `xcodebuild -allowProvisioningUpdates` (or fastlane `match` with a private certs repo). Choose one, explain why, and document it.
* Secrets to document in `SETUP.md`: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (base64), `TEAM_ID`, plus any API keys (air quality).
* Auto-increment the build number from the GitHub run number.
* Separate workflow (or job) that only builds and tests on pull requests, without uploading.
* `SETUP.md` must list in order: Apple Developer Program enrolment, creating the App ID(s) with App Groups, WeatherKit, and the other capabilities, creating the app record in App Store Connect, creating the API key, adding GitHub secrets, installing TestFlight on my iPhone, and adding the widgets to CarPlay.

## 7. Remotion (design and marketing assets)

Widgets themselves are static SwiftUI, so use Remotion only for the animated assets around the app, in a separate `/remotion` folder (TypeScript, React):

* Widget showcase video: a CarPlay-style dashboard (wide screen, ~1920×720) where each widget animates in and its values tick (service countdown, prayer countdown, boost gauge rising, photo frame crossfade). Use the same colours, typography and sample data as the Swift theme (export the theme tokens to a shared JSON file that both Swift and Remotion read).
* App Store/TestFlight preview video (iPhone portrait, 886×1920 or the current required size) walking through logging a fill-up and seeing the widget update.
* Onboarding animation clips rendered to MP4 for the app's first-run screens (played with AVPlayer).
* Add a GitHub Actions job that renders the Remotion videos and uploads them as build artifacts.

## 8. Phases

1. Skeleton + slots: XcodeGen project, three targets, App Group, theme, `WidgetCard`, Car Slot 1–5 widgets with a simple text design I can change from the app, and the "flash all slots" test. Get CI green and upload the first TestFlight build. Stop and let me install it, add the slots in CarPlay, and confirm that changing a slot in the app updates the head unit before continuing.
2. Service Tracker, Fuel Log, Road Tax & Insurance, Touch 'n Go (all local data), each assignable to a slot.
3. Parking + Map Snapshot, Prayer Times, Commute, Weather & Haze.
4. Photo Frame, Music. App icon from my artwork (§3 App icon): `AppIcon`, `IconPreview` and `IconReveal` in `/remotion`, the three icon appearances in the asset catalog, the alpha check, and the CI render job.
5. Studio: design JSON model + renderer, template gallery, custom builder, My Car photo with background removal, seasonal packs.
6. Connect sound: App Intent, sound library, Speech greeting, guided Shortcuts automation, disconnect → Save Parking.
7. OBD2 + Live Activity (with demo mode).
8. Split-card slot layouts (§4b): Single / Split / Quad per slot, a data source or design per card, the 3-column mock with tap-to-change cards, the new default setup, and per-card flash labels. Stop and let me test it in the car.
9. Remotion assets (also use Remotion to render seasonal pack artwork and the onboarding clip showing the slot setup).
10. Polish: rendering modes, accessibility, empty states, JSON backup, README with screenshots/video frames.
11. Widget styles (§3): Bold and Neon looks for every widget, card and app screen, Settings → Appearance plus a per-slot override, both palettes in the shared tokens, the 12 new Studio templates (§4b Templates), and refreshed README snapshots.
12. Sound packs (§4b Connect sound): engine starts from CC0 recordings, synthesised EV, luxury, arcade, pings and sci-fi packs, voice cues, normalising and the 5-second trim, and a separate disconnect sound.
13. Synced lyrics (§4 item 13): the Lyrics widget, card and Live Activity from the Apple Music system player and LRCLIB.
14. Panorama hero (§3): one wide design across Slots 1–3, the Hero template, and the greeting and weather-place fields.
15. App Store release (§10): the DashCraft name in all user-visible text and the "DASHCRAFT" icon wordmark, the `store` build flavour without lyrics, Sample data mode, privacy manifests, the support and privacy pages, store metadata and screenshots, and the `store_metadata` lane. Stop before anything public: I turn on Pages and submit for review myself.
16. Realistic templates (§4b Templates): the 10 realistic templates in Small and Medium, the new dial, odometer, segmented bar, leather, frosted-glass and live-sky pieces, the Realistic gallery section, and render tests.
17. More templates (§4b Templates, §3 Panorama hero): 8 more realistic templates, 6 more Hero templates, the Hero gallery section and template picker, the split-flap, wood, brick, rain and new sticker pieces, and render tests.
18. Another round of templates (§4b Templates, §3 Panorama hero): 8 more realistic templates, 6 more Hero templates, 6 templates in the other sections (Flip Clock, Word Clock, Hijri Date, Moon Phase, Vinyl, Comic Pop), their new layers, fields, textures and stickers, and render tests.
19. One-tap templates (§4b Templates, §3 Panorama hero): Use on Slot / Use as Panorama from the gallery, the four ready-made Setups with Undo, 6 more Hero templates, 8 more templates (Tachometer, Compass, Cassette, Neon Tube, Glow Orb, Postage Stamp, Tear-off Calendar, LCD Watch), their new pieces and stickers, and render tests.
20. Simpler car screen (§4 item 5, §4b slots): drive panel values, Start/Stop Drive Session shortcuts with the automation guide steps, the simpler Slots screen and slot editor.
21. Car connection and prayer alerts (§4b Connect sound, §4 item 6): the four connection triggers with their guides and the first-launch choice, animated guides, the doa tip and 15 s imported clips, and the prayer-time alert.

## 9. Quality bar

* Unit tests for every calculation: km/L full-to-full, service due logic (km vs date, whichever comes first), mileage estimation, renewal countdowns, prayer "next prayer" logic across midnight, TnG threshold, boost conversion.
* No force unwraps in widget code; every provider returns a valid entry even with no data.
* No secrets in git. Keep a `.env.example` for Remotion and an `xcconfig` template for Swift.
* Keep a `CHANGELOG.md` updated each phase.

## 10. App Store release (Phase 15)

### Name and wording

* Public name: **DashCraft**. App Store subtitle: "Car widgets & dashboard". `APP_DISPLAY_NAME` in `project.yml` is `DashCraft`.
* Internal names stay as they are: targets and scheme `Peugeot408`, bundle IDs `….peugeot408…`, App Group `group.….peugeot408`, URL scheme `peugeot408://`, backup format id `peugeot408-backup`. Renaming them would lose the data in the App Group, need new signing and break existing backups, and users never see them.
* No user-visible text says "Peugeot", "Stellantis" or "408": permission prompts, Siri/Shortcuts descriptions, Settings, help texts, onboarding, error messages, backup file names ("DashCraft backup <date>.json"), the IconPreview mock label. Generic wording instead ("your car", "Some cars' ECUs don't answer every standard PID"). Settings footer: "Not affiliated with any car maker."
* Defaults for a new install use neutral text: Slot 1 "MY CAR" instead of "408 GT", the Hero template lettering "MY CAR", plate placeholder "ABC 1234". My own saved slots and designs are not changed.
* The built-in My Car photos are my own photos and stay in both builds.

### Build flavours

* `personal` (default): every push to `main`, as now. Everything in this spec, including LRCLIB lyrics. Goes to TestFlight.
* `store`: run the iOS workflow by hand with input `flavour: store`. Compiles with the Swift condition `STORE_BUILD`, which leaves out the Lyrics feature: the LRCLIB client (no lyrics are ever fetched), the Lyrics widget, the Lyrics Live Activity, the Sync Lyrics intent and its Siri phrase, and the lyrics screen; Lyrics is not offered in any picker. Only the `lyrics` data-source identifier and the offline lyrics models stay, so older saved slots and backups still open; such a slot shows the Music card instead. No hidden switches: the lyrics fetching and screens aren't in the store binary at all.
* Both flavours upload to the same App Store Connect app and share the run-number build numbers; the store build's TestFlight note says "Store build". Only a store build is ever submitted for review (`SETUP.md` says how to pick it).

### Sample data (for App Review and first look)

* Settings → "Sample data" switch, also offered on the last onboarding page ("Try it with sample data"). While it is on, the app and every widget show `SampleData` (a full service history, fill-ups, renewals, prayer times, TnG, parking, OBD values) and the app shows a small "Sample data" badge at the top of each tab. My real data is untouched and comes back when it is turned off.
* The App Review notes tell the reviewer to turn it on, so they can see filled widgets without a car, OBD dongle or Malaysian data.

### Privacy

* No account, no analytics, no tracking, no ads; nothing is sent to me. Data stays on the phone in the App Group (and in backups I export myself). App Privacy answer in App Store Connect: "Data Not Collected".
* What leaves the phone, only to answer a request: location to Apple WeatherKit (weather) and, if I add a WAQI key, to the WAQI air-quality service; the prayer zone code to JAKIM e-solat; song title and artist to LRCLIB (personal build only).
* `PrivacyInfo.xcprivacy` privacy manifests in the app and the widget extension, declaring the required-reason APIs used (UserDefaults, file timestamps, system boot time if used) and no tracking.
* `ITSAppUsesNonExemptEncryption = NO` stays (export compliance).

### Web pages

* `site/index.html` (support: what the app does, how to add widgets to CarPlay, contact by GitHub issue), `site/privacy.html` (the Privacy section above in plain words). Plain HTML and CSS in the app's colours, the DashCraft icon, no logos, no trackers, no external scripts.
* Published with GitHub Pages from the `site/` folder by a `pages.yml` workflow. Turning Pages on makes the pages public: ask me first. Their URLs are the App Store support and privacy URLs.

### Store listing

* `fastlane/metadata/` (deliver format), English (UK, `en-GB`, the app record's primary language in App Store Connect) and Malay: name, subtitle, description, keywords, promotional text, release notes, support URL, privacy URL; plus the review notes (no login; turn on Sample data; how to add widgets in CarPlay on iOS 26; the OBD2 dongle is optional hardware), category Utilities (secondary Lifestyle), free, and the age-rating answers (4+), all written down in `SETUP.md` for anything deliver can't set.
* The description says what works best in Malaysia (JAKIM prayer times, Touch 'n Go, road tax and insurance renewals). Availability is set by me in App Store Connect (suggested: Malaysia first).
* Screenshots for the 6.9-inch iPhone size (1320×2868), 6 of them, taken from the app running on the simulator with Sample data on (a UI test with launch argument `-screenshots`, run in Malaysia time, `Asia/Kuala_Lumpur`, so the clocks and the greeting agree), then framed in Remotion (`StoreScreenshot` composition: dark background in the theme colours, a short headline above the phone screen, no device frame from Apple's artwork). Screens: Slots mock CarPlay, Studio template gallery, a Bold vs Neon card pair (Settings → Appearance), Car service and fuel, Panorama hero, Connect sounds. Rendered by a manual `store-assets` job and uploaded as an artifact.
* Product page header: one universal creative asset (5244×2950 PNG, no transparency), rendered by the Remotion still `StoreHeader` (`npm run header`, saved as `remotion/out/store-header.png` and committed as `fastlane/creative/store-header.png`). A dark night background in the theme colours with a blue glow, soft light dots and a neon perspective grid floor; inside Apple's central art safe area (1402×962 at x 1921, y 660) a head-unit screen with the Hero across three columns: my car's side photo, big "MY CAR" lettering, the clock, the temperature and the plate placeholder. Real Bold and Neon widget tiles float at both sides in the outer area. No words, so the same image serves English and Malay. No logos or emblems. Uploaded by hand (or by Claude in the browser) under Product Page Information → Header and Search Results.
* fastlane lane `store_metadata` uploads the metadata and screenshots only (`skip_binary_upload`, `submit_for_review: false`), from a manual workflow run. I submit for review myself in App Store Connect; CI never submits.
* `SETUP.md` §15 lists my manual steps in order: rename the app record to DashCraft (and check the name is free), answer App Privacy, approve turning on GitHub Pages, run the store build, run `store_metadata`, pick the store build, submit.

Start with Phase 1. First, ask me only for: the bundle ID prefix, my Apple Developer Team ID (or whether I've enrolled yet), and the GitHub repo name.
