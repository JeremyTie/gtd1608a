# GTD Studio

An independent Bluetooth LE tuner for the Blaupunkt GTD 1608 A. Explore the offline demo before connecting a DSP.

| Platform | Source | Build |
| --- | --- | --- |
| macOS 13+ | [Mac 0.11.1](macOS/) | Run `bash macOS/Build.command` on a Mac with Apple Command Line Tools. |
| iOS 17+ | [iPhone 0.4.1](iOS/) | With full Xcode installed, run `bash iOS/Build.command`. Select your signing team and phone in Xcode, then press Command-R. |

Both apps support 31 EQ bands on each of eight outputs, linked pairs, single-step EQ reset and undo, A/B gain comparison, master volume, Noise grades, and verified BLE writes. See the [Mac guide](macOS/README.md) or [iPhone guide](iOS/README.md) for backup and recovery.

## Before tuning

Pause playback, lower the volume, check the tweeter high-pass filters and export a preset. Close other tuners. Changes apply live, one group at a time. After a disconnect, resync before playback. Completed writes can remain on the DSP. A/B slots last for one connection, and each reset replaces the previous local pre-reset backup.

## Offline checks

From the repository root with Python 3 and a C compiler installed, run

```sh
python3 macOS/CheckResetEQ.py
python3 iOS/CheckResetEQ.py
```

These exercise the C codec, including partial transfers and failed readbacks. The Apple build scripts treat compiler warnings as errors. Hardware behavior, signing and sound quality require separate testing.

This experimental project is unaffiliated with Blaupunkt. Please remove device identifiers and personal information from any logs you share.
