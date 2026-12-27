# PS VR2 Sense HID tools

PowerShell scripts that read raw input reports from PlayStation VR2 Sense controllers on Windows, plus recordings from before and after a thumbstick replacement.

The scripts only read. They open the controller in shared mode, so they also work while SteamVR is running. Nothing needs to be installed: they use Windows PowerShell 5.1 and .NET.

## The repair

After a knock, the right controller's stick X axis was stuck at full left (0). The stick was replaced with a purple K-Silver capacitive module sold for PS Portal / PS VR2. It connects with a ribbon cable, so no soldering was needed.

| Right controller | Before | After |
|---|---|---|
| Stick X | stuck at 0 | 0-255 |
| Stick Y | 0-255 | 0-255 |
| Position when released (ideal is 128) | X = 0 | mostly within 4 of 128 on both axes |
| Buttons, R3, trigger | R3 not pressed in this recording, the rest work | all work |
| Thumb touch on the stick | works | **no longer detected** |

No calibration was done after the swap. This is one controller and one module, so your result may differ.

## Usage

Connect the controller over Bluetooth or USB, then:

```powershell
# Record 3 s at rest, then 20 s of movement. Beeps mark the start of each part and the end.
powershell -ExecutionPolicy Bypass -File scripts\sense-record.ps1 -Out my-test.csv -Side R -Seconds 20

# Summarize range, rest position and button presses
powershell -ExecutionPolicy Bypass -File scripts\sense-analyze.ps1 my-test.csv

# Quick look at the raw bytes of both controllers (Bluetooth only)
powershell -ExecutionPolicy Bypass -File scripts\sense-snapshot.ps1 -Seconds 2 -Bytes 16
```

If the controller is connected both ways, `sense-record.ps1` uses USB.

## Data

Each CSV line is `milliseconds,report bytes in hex`. All recordings are of the right controller.

| File | Contents |
|---|---|
| `before-bt-moving.csv` | Broken stick, all inputs, Bluetooth, 40 s |
| `after-usb-rest-3s.csv`, `after-usb-rest-20s.csv` | New stick, untouched, USB |
| `after-usb-moving-3s.csv`, `after-usb-moving-20s.csv` | New stick, all inputs, USB, controller still open |
| `after-bt-moving-3s.csv`, `after-bt-moving-20s.csv` | Reassembled, Bluetooth; R3 and PS were not pressed |
| `after-bt-r3-ps-3s.csv`, `after-bt-r3-ps-14s.csv` | Reassembled, mainly R3 and PS, Bluetooth |

## Report layout

Worked out from these recordings, not from official documentation. USB reports have ID `0x01`. Bluetooth reports have ID `0x31` and one extra byte before the stick data. USB IDs are `054C:0E46` (right) and `054C:0E45` (left).

| USB byte | Bluetooth byte | Meaning (right controller) |
|---|---|---|
| 1 | 2 | Stick X, 0 = left, 255 = right |
| 2 | 3 | Stick Y, about 128 when centered |
| 3 | 4 | Trigger, 0-255 |
| 8 | 9 | `0x02` Cross, `0x04` Circle, `0x20` R1, `0x80` R2 |
| 9 | 10 | `0x02` Options, `0x08` R3, `0x10` PS, `0x80` trigger touch |
| 10 | 11 | `0x01`, `0x02` face button touch, `0x04` stick touch, `0x08` grip touch |

Button names follow the DualSense bit order. R3 and PS were confirmed by pressing them on purpose; Cross/Circle could be swapped.
