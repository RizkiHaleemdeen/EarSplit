# EarSplit

Play your PC's audio in one earbud and your iPhone's audio in the other, using one pair of Bluetooth earbuds.

I built this to follow match commentary on my phone and still hear my laptop, without reconnecting Bluetooth every time I wanted to switch.

## How it works

- Both earbuds stay connected to the PC as a normal stereo pair.
- The iPhone streams its audio to the PC over Bluetooth.
- EarSplit limits each app's sound to the left or right channel.

Nothing is installed, and no audio is recorded or sent anywhere. Your ear and volume choices are saved in `%APPDATA%\EarSplit\rules.txt`.

## Requirements

- Windows 10 version 2004 or later, or Windows 11
- Windows PowerShell 5.1 (included with Windows)
- Stereo Bluetooth earbuds
- An iPhone paired with the PC

Used so far with Soundcore Life Note 3i earbuds, an iPhone and a Windows laptop.

## Setup

1. On the iPhone, forget the earbuds so they don't connect to it.
2. Connect both earbuds to the PC and set them as its sound output.
3. Pair the iPhone with the PC in Windows Bluetooth settings.
4. On the iPhone, turn on **Settings > Accessibility > Audio & Visual > Mono Audio**, so one ear gets the full sound.
5. Download `EarSplit.ps1`, right-click it and choose **Run with PowerShell**.
6. Pick your iPhone, click **Connect phone** and play something on it.

PC apps start in the left ear. The phone usually appears as `svchost` and starts in the right ear. You can change the ear and volume for each row, or click **Swap ears**.

Close EarSplit with the window's X. That returns open apps to both ears.

## Known limits

- Only the left or right channel of a PC app is heard, not a mix of the two.
- It is for listening only. If an app uses the earbud microphone, the earbuds usually drop to mono and the split stops.
- One Bluetooth adapter receives and sends at the same time, so some PCs may stutter.

## Credits

Built with [Claude](https://claude.ai).
