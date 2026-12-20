# GTD Studio BLE 0.11.1 • live tuning

## Strict build checks

Run Build.command on your Mac before connecting the DSP. Compiler warnings are errors. The script also checks the build log for warning and error diagnostics. The Swift offline tests run before the app build. If the script stops, inspect the timestamped log. A Linux check cannot certify the Apple build.

## Start here

Run Build.command in the extracted folder on a Mac with Apple Command Line Tools. It checks the Swift offline suite before building and signing the local app. Set GTD_TEST_ONLY=1 to run only the tests.

## EQ and reconnect

- Start in Demo. Capture A in the A/B menu, reset an output, capture B, then switch between A and B. A/B applies gain values for all 248 bands. Q, frequency, output gain, crossover, phase and delay are left alone. These two slots clear on disconnect. Switching on hardware takes one verified transfer per changed band.
- Reset EQ affects the selected output and its linked partner. Reset All EQ covers all outputs. Each nonempty reset saves and verifies one local snapshot for this DSP before sending. The next reset replaces it. Demo uses RAM only. A/B → Restore pre-reset gains applies all eight channels’ saved gain values. Export a separate JSON before experimenting for longer-term recovery.
- Pause playback and lower volume before live tests. Try one unlinked output first. Multiple writes display verified progress. Pause discards unsent edits. Completed writes remain on the DSP. Never assume a partial operation rolled back.
- Reconnect last DSP searches for the last synchronized device in this app session for 15 seconds. After a lost transfer the app rereads all outputs and compares with its last verified state. It never restarts a pending write. Check master volume and Noise separately if interrupted.
- In Master gain & Noise, use Refresh first. Apply Noise sets Off or Grade 1–5 separately from volume. Unknown grades are read-only. Persistence after power cycling and audible behavior require hardware checks.
- Run python3 CheckResetEQ.py for offline C codec simulation. The release was checked on Linux. Apple compilation, Swift startup tests, signing, interface layout, actual backups and live DSP behavior still require Apple hardware.

