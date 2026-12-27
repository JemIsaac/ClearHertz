# Tuning guide

- [What you need](#what-you-need)
- [Stay safe](#stay-safe)
- [1. Set up](#1-set-up)
- [2. Measure the piano](#2-measure-the-piano)
- [3. Tune](#3-tune)
- [4. Save](#4-save)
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

## 2. Measure the piano

Stiff strings sound slightly sharp in their higher overtones, and every piano is different. Measuring some strings lets ClearHertz fit the tuning to yours. Every A and D♯ is enough.

1. Click the key on the stretch curve, or use **◀ ▶**. This locks it.
2. Mute all but one of that note's strings.
3. Press **Measure String Stiffness**.
4. Play the key firmly and let it ring until it says *measured*.

Measured keys show as larger dots.

## 3. Tune

1. Press **Unlock Key** so ClearHertz follows what you play.
2. Mute all but one string of the note.
3. Play it. Bands moving **right** mean sharp; **left** means flat.
4. Turn the lever in small steps until the bands stop and it says **In tune**.
5. Unmute the next string and tune it to the first by ear, until the wavering stops.

If a string is so far out that the wrong note shows, lock the right key first. ClearHertz can then follow it up to a semitone away.

## 4. Save

Press **⌘S**. Each piano is its own `.clearhertz` file holding its settings and measurements. ClearHertz keeps them in a **ClearHertz** folder inside Documents, and you can save anywhere else too. If macOS asks to let ClearHertz use your Documents folder, press **Allow**.

To bring in a piano exported from the old web version, choose **File → Import Web Version File…**. Your old file is not changed.

## Microphones, interfaces and headphones

Press **Audio** in the toolbar.

- **Microphone:** any input your Mac can see. For an interface with several inputs, choose the channel too.
- **Level:** play loudly and turn the input down if it says *Too loud*.
- **Hear the microphone live:** plays the piano through your headphones, which helps you hear the wavering between strings. It does not change the reading.

Use wired headphones. Loudspeakers can howl, and Bluetooth adds a delay. Start with the volume low.

## Updates

When a new version is out, a banner appears with a **Download** button. It opens the GitHub page: download the zip, open it, and drag ClearHertz to Applications to replace the old one. Your pianos are not affected.

To check at any time, choose **ClearHertz → Check for Updates…**.

## Shortcuts

| Action | Keys |
|---|---|
| Listen or stop | ⌘R |
| Lock or unlock the key | ⌘L |
| Previous or next key | ⌘[ or ⌘] |
| Measure string stiffness | ⇧⌘M |
| Hear the microphone live | ⇧⌘L |

## Problems

- **The app will not open:** go to System Settings → Privacy & Security and press **Open Anyway**.
- **It hears nothing:** check the microphone in **Audio**, and allow ClearHertz in System Settings → Privacy & Security → Microphone. After an update, macOS may ask again.
- **Wrong note:** lock the key you are tuning.
- **Measuring does not finish:** play louder, move the microphone closer, and check that only one string sounds.
- **The reading jumps about:** mute the other strings of the note, and wait a moment after striking the key.
