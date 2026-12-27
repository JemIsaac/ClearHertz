# Tuning guide

- [What you need](#what-you-need)
- [Stay safe](#stay-safe)
- [1. Set up](#1-set-up)
- [2. Scan the piano](#2-scan-the-piano)
- [Pitch raise](#pitch-raise)
- [3. Tune](#3-tune)
- [4. Save](#4-save)
- [Styles and temperaments](#styles-and-temperaments)
- [Graphs](#graphs)
- [Microphones, interfaces and headphones](#microphones-interfaces-and-headphones)
- [Updates](#updates)
- [Shortcuts](#shortcuts)
- [Problems](#problems)

## What you need

- A Mac with ClearHertz ([how to install](README.md#install))
- A tuning lever (also called a hammer)
- Felt or rubber mutes
- A quiet room

## Stay safe

- Turn pins only a little at a time.
- Check that the lever is on the same string you are playing.
- Strings can break. Keep your face away from them.
- Ask a technician if the piano is far below pitch, old or damaged, or if a pin is loose.

## 1. Set up

1. Put the Mac or microphone near the strings.
2. Press **Listen** and allow the microphone.
3. Set **A4**. It is usually 440.
4. Choose a style and a temperament. **Balanced** and **Equal** are good first choices.

## 2. Scan the piano

Stiff strings sound slightly sharp in their higher overtones, and every piano is different. A scan notes how your strings sound and how far out of tune they are.

1. Press **Scan Piano**.
2. Choose how many keys the piano has. Many older pianos have **85** and stop at A7. ClearHertz then leaves out the keys that are not there.
3. Choose **Every A and D♯**, which is enough for most pianos, or every key.
4. Press **Start Scan**. Play each key it asks for, firmly, with all but one of its strings muted. It moves on by itself.

Use **Skip Key** if a string will not read, and **Redo Last** if you played the wrong key. In the highest notes it may only be able to note the pitch.

To measure just one string, choose its key and press **Measure String Stiffness**.

## Pitch raise

If the scan finds the piano 10 cents or more out, do a quick rough pass first. Changing the pitch of many strings changes the load on the piano, which pulls the others back.

1. Press **Start Pitch Raise** when the scan finishes. For a fast check without measuring, scan with **Pitch only**.
2. Tune every note quickly. ClearHertz moves each target a little past the right pitch, to allow for the pull. This is called overpull.
3. Press **Finish Raise**, then tune the piano normally.

**Overpull…** changes how far past to go. The starting values are common rules of thumb, so adjust them to how your piano behaves. If the piano is more than 50 cents flat, ask a technician: strings can break.

## 3. Tune

1. Press **Unlock Key** so ClearHertz follows what you play.
2. Mute all but one string of the note.
3. Play it. Bands moving **right** mean sharp; **left** means flat.
4. Turn the lever in small steps until the bands stop and it says **In tune**.
5. Unmute the next string and tune it to the first by ear, until the wavering stops.

If a string is so far out that the wrong note shows, lock the right key first. ClearHertz can then follow it up to a semitone away.

## 4. Save

Press **⌘S**. Each piano is its own `.clearhertz` file holding its settings, measurements and history. ClearHertz keeps them in a **ClearHertz** folder inside Documents, and you can save anywhere else too. If macOS asks to let ClearHertz use your Documents folder, press **Allow**.

To bring in a piano exported from the old web version, choose **File → Import Web Version File…**. Your old file is not changed.

## Styles and temperaments

Use the button beside each menu to customise it.

- **Style** decides which intervals ClearHertz tries hardest to make pure. You can weight each interval, and add extra stretch in the bass and treble.
- **Temperament** decides how the twelve notes share out the small gap that is left. Use Equal unless you want a historical sound. You can type your own values and choose which note it starts on.

**Save** keeps yours for other pianos.

## Graphs

- **Curve:** the target for each key. Click one to choose it.
- **Intervals:** how far each interval will be from pure, in cents or beats per second.
- **Spectrum:** the sound now, with lines where the note's overtones belong.
- **Overtones:** how loud each overtone is. If a reading jumps about, choose a stronger overtone to read from.
- **History:** press **Save This Tuning** when you finish, to see how the piano drifts between visits. If you close the window without saving it, those notes are lost.

**Piano Details** holds the maker, serial number, owner and notes. They are stored in the piano's file, so take care who you send it to.

## Microphones, interfaces and headphones

Press **Audio** in the toolbar.

- **Microphone:** any input your Mac can see. For an interface with several inputs, choose the channel too.
- **Level:** play loudly and turn the input down if it says *Too loud*.
- **Hear the microphone live:** plays the piano through your headphones, which helps you hear the wavering between strings. It does not change the reading.

Use wired headphones. Loudspeakers can howl, and Bluetooth adds a delay. Start with the volume low.

**Calibration:** most inputs are accurate already. If you have a tone you trust, such as a good tuning fork, enter its frequency, press **Calibrate** and sound it.

## Updates

When a new version is out, a banner appears with a **Download** button. It opens the GitHub page: download the zip, open it, and drag ClearHertz to Applications to replace the old one. Your pianos are not affected.

To check at any time, choose **ClearHertz → Check for Updates…**.

## Shortcuts

| Action | Keys |
|---|---|
| Listen or stop | ⌘R |
| Lock or unlock the key | ⌘L |
| Previous or next key | ⌘[ or ⌘] |
| Scan the piano | ⇧⌘K |
| Measure string stiffness | ⇧⌘M |
| Hear the microphone live | ⇧⌘L |

## Problems

- **The app will not open:** go to System Settings → Privacy & Security and press **Open Anyway**.
- **It hears nothing:** check the microphone in **Audio**, and allow ClearHertz in System Settings → Privacy & Security → Microphone. After an update, macOS may ask again.
- **Wrong note:** lock the key you are tuning.
- **Measuring does not finish:** play louder, move the microphone closer, and check that only one string sounds.
- **The reading jumps about:** mute the other strings of the note, and wait a moment after striking the key.
