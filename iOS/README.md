# GTD Studio for iPhone · 0.4.1

## Strict build checks

Run Build.command on your Mac before connecting the DSP. Compiler warnings are errors. The script also checks the build log for warning and error diagnostics. Both Debug and Release are built unsigned before Xcode opens. Check signing separately using your team and phone. If the script stops, inspect the timestamped log. A Linux check cannot certify the Apple build.

## Start here

Open GTDStudio.xcodeproj in full Xcode. Select the same signing team and bundle identifier used for the existing installation. Select your iPhone and press Command-R. If you used Install.command previously, it adds a team suffix to the bundle identifier. A different identifier creates a separate app with separate local backups. The optional Build.command checks an unsigned iOS build. The installer is optional.

## EQ and reconnect

- Start in Demo. Capture A in the A/B menu, reset an output, capture B, then switch between A and B. A/B applies gain values for all 248 bands. Q, frequency, output gain, crossover, phase and delay are left alone. These two slots clear on disconnect. Switching on hardware takes one verified transfer per changed band.
- Reset EQ affects the selected output and its linked partner. Reset All EQ covers all outputs. Each nonempty reset saves and verifies one local snapshot for this DSP before sending. The next reset replaces it. Demo uses RAM only. A/B → Restore pre-reset gains applies all eight channels’ saved gain values. Export a separate JSON before experimenting for longer-term recovery.
- Pause playback and lower volume before live tests. Try one unlinked output first. Multiple writes display verified progress. Pause discards unsent edits. Completed writes remain on the DSP. Never assume a partial operation rolled back.
- Reconnect last DSP searches for the last synchronized device in this app session for 15 seconds. After a lost transfer the app rereads all outputs and compares with its last verified state. It never restarts a pending write. Check master volume and Noise separately if interrupted.
- In Master gain & Noise, use Refresh first. Apply Noise sets Off or Grade 1–5 separately from volume. Unknown grades are read-only. Persistence after power cycling and audible behavior require hardware checks.
- Run python3 CheckResetEQ.py for offline C codec simulation. The release was checked on Linux. Apple compilation, Swift startup tests, signing, interface layout, actual backups and live DSP behavior still require Apple hardware.

