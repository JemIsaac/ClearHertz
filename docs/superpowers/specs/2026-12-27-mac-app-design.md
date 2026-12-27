# ClearHertz for Mac: version 1 design

Date: 27 December 2026. Status: approved. Updated after the code review.

## Goal

A free, open source, native Mac app that lets anyone tune a piano with a microphone. The long-term aim is a complete toolkit for tuning and looking after pianos, with an original look and wording. GitHub is the main home of the code, guides and downloads.

Version 1 replaces the web prototype. It succeeds when someone can download it, open it, measure a piano, tune it and reopen their piano file later, without a browser.

**Agreed:** native Mac app, no web wrapper; Mac first, iPhone later; free and open source.

**Assumed:** macOS 14 or later, on Apple silicon and Intel; English only; no Apple Developer account yet; GitHub Pages is not needed.

## Scope

In version 1:

- Everything the prototype does: automatic key detection, key lock, string stiffness measurement, stretch curve, three styles, four temperaments, strobe, needle, cents readout, A4 from 400 to 480 Hz, piano files, light and dark mode.
- A choice of sound input and output, including external microphones, audio interfaces and headphones, with live monitoring.
- Mac basics: menus, shortcuts, several windows, autosave, recent files, VoiceOver.
- The fixes listed under "Changes from the prototype".
- An app icon, an updated README with screenshots, and an updated guide.

Not in version 1. Each gets its own spec, in this order:

1. Pitch raise with overpull
2. Full curve optimisation and custom styles
3. Spectrum, partial strength and interval graphs
4. More temperaments and custom temperaments
5. Tuning history, instrument and customer records, device calibration
6. iPhone app

## Structure

One Swift package, using only Apple frameworks.

| Path | Contents | May use |
|---|---|---|
| `Sources/TuningEngine` | All tuning maths. No screens, no microphone. | Foundation, Accelerate |
| `Sources/ClearHertz` | The Mac app: screens, microphone, files | TuningEngine, SwiftUI, Swift Charts, AVFoundation |
| `Tests/TuningEngineTests` | Engine tests with simulated piano notes | TuningEngine |
| `scripts/build-app.sh` | Builds and signs `ClearHertz.app` | Xcode tools |
| `prototype/index.html` | The web version, kept for reference | |

There is no Xcode project: contributors open `Package.swift` in Xcode. The iPhone app will add its own project and reuse `TuningEngine`, which contains nothing Mac-specific.

### Engine parts

- **Piano**: the saved data. Name, A4, style, temperament, and measured stiffness by key (0 = A0, 87 = C8).
- **Stiffness**: gives a value for every key. Uses measurements where present, interpolates between them, and falls back to default estimates.
- **TuningCurve**: turns a Piano into 88 target frequencies.
- **Spectrum**: turns a block of sound into a spectrum, and finds the exact frequency of a peak.
- **Tuner**: takes a spectrum, a curve, and an optional locked key. Returns the key and its cents error, or nothing if no note is heard.
- **StiffnessMeasurement**: collects spectra for one key and returns a stiffness value.

### Flow

Chosen input and channel → latest 32,768 samples → Spectrum → Tuner → screen, about 10 times a second. Analysis runs off the main thread, and a new block is skipped if the last one is still being processed. The strobe animates separately, at the display's refresh rate.

## Tuning behaviour

**Pitch.** A Hann window over 32,768 samples, zero-padded to 131,072, then parabolic peak interpolation. In a simulation at 48 kHz this kept error to about 0.02 cents or less across the keyboard; without padding it reached 0.23 cents in the bass.

**Which partial is shown.** As in the prototype: 6th for keys 0–23, 4th for 24–39, 2nd for 40–59, 1st for 60–87.

**Search range.** Automatic detection looks within 43 cents of target, as now. With the key locked this widens to 100 cents, so a flat piano can still be tuned. The needle stays at ±50 cents and pins at its ends.

**Curve.** The prototype's rules are kept: a 4:2 match (Clean octaves), a blend of 4:2 and 2:1 (Balanced), and 3:1 twelfths outside the middle (Pure twelfths). Better optimisation comes later.

**Stiffness measurement.** The key locks. The app fits stiffness from up to 10 partials, needs at least 4 of them, and takes the middle value of 5 good readings. Only values from 0.00001 to 0.02 are accepted. After 15 seconds without success it stops and suggests playing louder or moving closer.

### Changes from the prototype

- **A4 is exact.** With default stiffness the prototype aims A4's sounding pitch at 440.19 Hz when set to 440, 0.76 cents sharp. Version 1 sets the first partial itself to the chosen A4.
- **Measurement uses 5 readings**, not the first plausible one.
- **Style and temperament are saved** in the piano file. The prototype loses them.
- **Files are checked when opened.** The prototype accepts any JSON.

## Screen

One window per piano, top to bottom:

1. **Toolbar:** Listen, Audio. Below it, a row with A4, style and temperament, so none is ever hidden.
2. **Note:** large note name, cents, target frequency, and "Locked" when locked.
3. **Strobe and needle:** right means sharp, left means flat.
4. **Key controls:** previous, lock, next, measure.
5. **Stretch curve:** a chart of all 88 keys. Measured keys have larger dots. Clicking a key selects and locks it.

"In tune" means within 1 cent, and is shown by a tick and the words as well as colour. If Reduce Motion is on, the strobe is still and the needle does the work. Every control has a VoiceOver label.

| Action | Shortcut |
|---|---|
| Listen / stop | ⌘R |
| Lock / unlock key | ⌘L |
| Previous / next key | ⌘[ / ⌘] |
| Measure stiffness | ⇧⌘M |
| Monitoring on / off | ⇧⌘L |

The design uses standard Mac controls and an original icon. Help opens the guide on GitHub.

## Sound devices and monitoring

An **Audio** button in the toolbar opens a small panel, also reachable with ⌘, (Settings).

**Input**

- Lists every sound input macOS can see: built-in, USB, Bluetooth and audio interfaces. The default is the Mac's own current input.
- For devices with several inputs, a channel choice (for example, input 2 of an interface). Channels are not mixed.
- A live level meter, with a warning when the sound is too loud and distorting.

**Monitoring** lets you hear the microphone live, for example through headphones to pick out beats between strings.

- On/off switch, output device and volume. Shortcut: ⇧⌘L.
- Plays the chosen input channel only. It never changes what the tuner measures.
- Always off when the app opens. If the output is a loudspeaker, turning it on first warns that it can howl and recommends headphones. If the type of output cannot be told, it warns too.
- If the monitoring output is unplugged, monitoring turns off. It never jumps to the speakers.
- Wired headphones are recommended, because Bluetooth adds a noticeable delay.
- Volume only turns down from the original level. Boosting and filtering, such as hearing one partial alone, are not in version 1.

Device, channel and volume choices are remembered on this Mac, not in the piano file. If a remembered input is missing, the app uses the default input and says so.

**How:** Apple's AVCaptureSession supplies the samples, and its audio preview output does the monitoring, with its own output device and volume. Core Audio lists the output devices. This code is in the Mac app, since the iPhone handles devices differently.

## Piano files

Mac document windows provide open, save, autosave and recent files. Files end in `.clearhertz` and contain JSON:

```json
{"version": 1, "name": "Upright", "a4": 440, "style": "balanced",
 "temperament": "equal", "stiffness": {"12": 0.00021}}
```

- `style` is `balanced`, `cleanOctaves` or `pureTwelfths`.
- `temperament` is `equal`, `werckmeister3`, `kirnberger3` or `vallotti`.
- Prototype `.json` exports open as a new, unsaved piano with Balanced and Equal selected.
- Files with an out-of-range A4, key or stiffness, or from a newer version, are refused with a clear message. The original file is never changed.

## When things go wrong

| Problem | What the app does |
|---|---|
| Microphone refused | Explains why it is needed, with a button to System Settings |
| No microphone | Says so; everything except listening still works |
| Microphone unplugged or changed | Switches to the default input and says so, or stops if there is none |
| Device connected but sending nothing for 5 seconds | Restarts once, then stops and says so |
| Mains hum | Not shown as a note, unless it is about as loud as the piano |
| Too quiet or no note | Shows "Listening…", never a made-up reading |
| Monitoring output unplugged | Monitoring turns off and says so; tuning continues |
| Second window starts listening | The first window stops |

Sound is analysed on the Mac. It is never recorded, saved or sent anywhere, and the only network connection asks GitHub for the list of releases, which can be turned off. A newer version shows a banner with a Download button; the app never installs anything itself, because without an Apple signature it could not prove where a download came from. The app runs in Apple's sandbox with access only to sound input, its own Documents/ClearHertz folder and files the user picks.

## Testing

Engine tests use simulated notes with known pitch, stiffness, decay and noise:

- Cents error within 0.1 on every key when locked, for notes 0, ±5 and ±40 cents off.
- Correct key detected for all 88 keys, within 20 cents of target.
- Silence and noise give no reading.
- Measured stiffness within 5% of the true value for keys 0–60, and within 15% above that wherever 4 partials can be heard.
- A4's first partial equals the A4 setting in every style and temperament.
- Target frequencies rise with every key.
- Files survive saving and reopening, prototype files open, and bad files are refused.

These are targets. If one proves unrealistic, the result is reported and the target is changed openly, not quietly.

GitHub's Macs run the tests and build the app on every push, and save screenshots in light and dark mode for review.

Simulations do not prove the app works on a real piano. Before version 1 is called stable, it needs a person to:

1. Tune against a trusted reference at A2, A4 and A6.
2. Measure at least 8 strings on a real piano.
3. Confirm the microphone prompt and saving on a real Mac.
4. Try an external microphone or interface, change its channel, monitor through headphones, and unplug each while in use.

Until then, releases are marked as beta.

## Download and release

Pushing a version tag builds one app for both Apple silicon and Intel, zips it and attaches it to a GitHub release.

Without a paid Apple Developer account the app is not checked by Apple, so:

- macOS blocks it on first open. The guide will show how to allow it in System Settings → Privacy & Security.
- macOS may ask for microphone permission again after each update.

Signing with an Apple account can be added later without changing the app.
