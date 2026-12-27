# ClearHertz: full features

Builds on [the Mac app](2026-12-27-mac-app-design.md). Where they differ, this one is right.

- **Curve.** One least squares fit over all keys. Each style is a set of interval weights. Every pair of partials is also weighted by how well its beats are heard and, once measured, by how loud the partials are. A small penalty on bends keeps the curve smooth. A4 is fixed. This replaces the octave by octave method, which left jumps in the bass.
- **Keyboard.** A piano has a lowest and highest key. Missing keys are not detected, shown, scanned or used in the fit.
- **Scan.** Goes through every A and D♯, or every key. A new note must rise 10 dB above the quietest level since its turn began, so the last note's ringing is ignored. If stiffness is not clear within 4 seconds but the pitch is steady, only the pitch is kept.
- **Pitch raise.** Overpull is a share of the average change within 6 keys: 10% in the bass, 20% in the middle and 30% in the treble, all adjustable, and never over 30 cents. These are rules of thumb and have not been checked on a real piano.
- **Temperaments.** Built from their fifths rather than typed in, except just intonation. Can start on any note.
- **History.** A reading is noted when it holds within 1 cent for 6 readings. The first is "found", the last is "left".
- **Calibration.** Per input, kept on the Mac. It scales the sample rate, so it corrects all notes equally.
- **Files.** Version 2. Version 1 files still open.
