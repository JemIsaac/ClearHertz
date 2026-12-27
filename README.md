<div align="center">
<img src="Resources/icon.svg" width="140" alt="ClearHertz icon">

# ClearHertz

**A free, open source piano tuner for your Mac.**<br>
No account, no subscription, and it works offline.

[Download](https://github.com/JemIsaac/ClearHertz/releases) · [Tuning guide](GUIDE.md) · [Report a problem](https://github.com/JemIsaac/ClearHertz/issues)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/tuner-dark.png">
  <img src="docs/images/tuner-light.png" width="680" alt="ClearHertz showing the note A4 in tune, with a strobe, a needle and the stretch curve">
</picture>
</div>

> [!NOTE]
> **ClearHertz is in beta.** It is tested with simulated piano notes, but has not yet been checked on a real piano against a trusted reference.

## What it does

- **Finds the note for you**, or stays on one key when you lock it.
- **Shows pitch three ways:** a strobe, a needle and a cents readout.
- **Measures your piano's strings** and works out how far to stretch the octaves to suit them.
- **Three tuning styles:** Balanced, Clean octaves and Pure twelfths.
- **Four temperaments:** Equal, Werckmeister III, Kirnberger III and Vallotti.
- **Any A4 from 400 to 480 Hz.**
- **Works with your gear:** choose any microphone or audio interface and its channel, and listen live through headphones.
- **Saves each piano** as its own file.

## Install

You need macOS 14 or later, on Apple silicon or Intel.

1. Download `ClearHertz.zip` from [Releases](https://github.com/JemIsaac/ClearHertz/releases) and open it.
2. Drag **ClearHertz** to your Applications folder and open it.
3. macOS will block it the first time, because the app is not registered with Apple. Go to **System Settings → Privacy & Security**, scroll down and press **Open Anyway**.
4. Press **Listen** and allow the microphone.

Then follow the **[tuning guide](GUIDE.md)**.

## Privacy

Sound is analysed on your Mac. It is never recorded, saved or sent anywhere.

The app goes online for one thing only: when it opens, it asks GitHub whether there is a newer version. It sends nothing about you or your pianos. To turn this off, untick **ClearHertz → Check for Updates Automatically**.

## What's next

1. Pitch raise, for pianos that are far out of tune
2. A smarter stretch curve and custom styles
3. Spectrum and interval graphs
4. More temperaments, and your own
5. Tuning history and customer records
6. An iPhone app

## Build it yourself

You need Xcode 16 or later.

```bash
scripts/build-app.sh
```

The app appears in `build/`. To run the tests:

```bash
swift test -c release -Xswiftc -enable-testing
```

`Sources/TuningEngine` holds the tuning maths and `Sources/ClearHertz` the Mac app. The first web version is in `prototype/`.

---

[MIT licence](LICENSE)
