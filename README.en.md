# HIDKeyboard

*[한국어 README](README.md)*

An unofficial configuration GUI for a mini macro keypad (6 keys + 1 rotary knob). It maps keyboard combinations, media keys, and mouse actions to each key, stores those mappings as profile files, and sets the device's LED mode — talking to the hardware directly over HID output reports, without the vendor's tool.

**The communication protocol was reconstructed from the vendor program's binary alone — no source, no documentation.** This document records both the process and the result.

<p align="center">
  <img src="docs/images/keypad.png" alt="The target keypad — six physical keys and one rotary knob" width="560">
</p>

---

## Table of Contents

1. [Why this exists](#why-this-exists)
2. [Target device](#target-device)
3. [Reconstructing the protocol without source](#reconstructing-the-protocol-without-source)
4. [Protocol reference](#protocol-reference)
5. [Application structure](#application-structure)
6. [Building](#building)
7. [Profile files](#profile-files)
8. [Diagnostic scripts](#diagnostic-scripts)
9. [Known limitations](#known-limitations)
10. [Lessons from the work](#lessons-from-the-work)

---

## Why this exists

The vendor's tool (`MINI KeyBoard.exe`, ProductName `HIDTester`) has two decisive limitations.

- **No save/load.** There is no Save or Load path anywhere in its code. Changing what the keypad does means re-entering all six keys by hand every time.
- **The device cannot be read back.** There is no read path at all. Nothing tells you what is currently mapped onto the keypad.

The device is write-only, and the vendor's tool offers no way to confirm that what is burned into it is what you think it is. So this app manages profiles **as files** — the JSON files under `%APPDATA%\HIDKeyboard\profiles\` are the single source of truth, and the device is merely where their contents get flushed. Since the device cannot be read back, losing a profile file means losing that configuration. Backups are the user's responsibility.

## Target device

| Item | Value |
|---|---|
| VID | `0x1189` |
| PID | `0x8890` |
| Layout | 6 physical keys (2 rows × 3 columns) + 1 rotary knob (turn left / press / turn right) |
| Configuration interface | `USB\VID_1189&PID_8890&MI_01` (device path contains `mi_01`, vendor-defined HID collection) |

The device exposes four USB interfaces:

```
USB\VID_1189&PID_8890&MI_00   HID keyboard              claimed exclusively by Windows
USB\VID_1189&PID_8890&MI_01   vendor-defined HID        ← the only writable interface
USB\VID_1189&PID_8890&MI_02   HID keyboard + consumer   claimed exclusively by Windows
USB\VID_1189&PID_8890&MI_03   HID mouse                 claimed exclusively by Windows
```

Every interface except `mi_01` fails `CreateFile` with `ERROR_ACCESS_DENIED` (5) — Windows' keyboard and mouse class drivers hold them. Configuration traffic can only go through `mi_01`.

---

## Reconstructing the protocol without source

### The starting point — an executable and nothing else

All that existed at the outset was the vendor's folder:

```
MINI KeyBoard.exe        217 KB
MINI KeyBoard.pdb        153 KB     ← decisive
HidLibrary.dll            45 KB
Theraot.Core.dll         788 KB
en-US\, zh-CN\                      resource DLLs
```

No documentation, no source, no protocol specification. The device enumerates as a standard HID keyboard, but **the only way to change its configuration lived inside that executable.**

### Step 1 — Identify what it was built with

Version info first:

```powershell
(Get-Item "MINI KeyBoard.exe").VersionInfo
# ProductName : HIDTester
# CompanyName : 微软中国
```

The presence of `HidLibrary.dll` said it was a .NET application using the open-source `HidLibrary` for HID traffic. And **a `.pdb` shipped alongside it** — with debug symbols, a disassembly retains the original class, method, and field names. There was no obfuscation either.

### Step 2 — IL disassembly

.NET assemblies are stored as IL, so they decompile completely. `ildasm`, bundled with the Windows SDK, was enough:

```
"C:\Program Files (x86)\Microsoft SDKs\Windows\v10.0A\bin\NETFX 4.8 Tools\x64\ildasm.exe" ^
    "MINI KeyBoard.exe" /out=keyboard.il
```

The result was roughly 18,000 lines of IL, with the class structure fully exposed:

```
HIDTester.FormMain              main form
HIDTester.FormMain/KeyParam     global state (transmit buffer, index constants)
HIDTester.HidLib                HID communication wrapper
HIDTester.BasicKeys             keyboard key selection UI
HIDTester.MULKey                media key UI
HIDTester.MouseKey              mouse action UI
HIDTester.LEDkey                LED mode UI
HIDTester.LayerFun              layer selection UI
```

### Step 3 — Read the transport layer first

How `HidLib.Connect_Device()` finds the device:

```
IL_0001:  ldc.i4     0x1189                          ← VID
IL_0006:  call       HidDevices::Enumerate(int32)
...
IL_0045:  ldstr      "mi_01"                         ← interface filter
IL_004a:  callvirt   String::IndexOf(string)
```

**It enumerates by VID `0x1189` and picks whichever device path contains `mi_01`.** It never looks at the PID — presumably because the same program supports several models.

Then `HidLib.WriteDevice(id, buff)`:

```
IL_0019:  ldc.i4.0    →  Data[0] := arrayBuff[0]
IL_0025:  ldc.i4.1    →  Data[1] := arrayBuff[1]
...
IL_0067:  ldc.i4.7    →  Data[7] := arrayBuff[7]
IL_0072:  ldc.i4     0x1f4                           ← 500ms timeout
IL_0077:  callvirt   HidDevice::WriteReport(...)
```

The buffer is allocated at 65 bytes but **only 8 are ever copied.** The protocol's effective payload is 8 bytes.

### Step 4 — Infer the packet structure

`KeyParam`'s static constructor held the buffer index constants:

```
Data_Send_Buff  = new Byte[65]
KeySet_KeyNum    = 0      ← [0] key number
KeyType_Num      = 1      ← [1] key type
KeyGroupCharNum  = 2      ← [2] combo count
KeySet_KeyValNum = 3      ← [3]
Key_Fun_Num      = 4      ← [4] modifier
KEY_Char_Num     = 5      ← [5] key code
```

What each UI button's click handler writes into those slots:

```
KEY_A_Click:     Data_Send_Buff[KEY_Char_Num] := 4      ← standard HID usage for 'A'
KEY1_Click:      Data_Send_Buff[KeySet_KeyNum] := 1     ← key number 1
K1_Left_Click:   Data_Send_Buff[KeySet_KeyNum] := 13    ← knob turn-left
```

This established that key codes are **standard HID Keyboard usage IDs** (A = `0x04`), and that the knob is addressed as key numbers 13/14/15, handled exactly like ordinary keys.

Key types came from what each UI class ORs into `[1]`:

```
BasicKeys.General_Char_Set:     buff[1] |= 1    keyboard
MULKey.MULGeneral_Char_Set:     buff[1] |= 2    media
MouseKey.MouseGeneral_Char_Set: buff[1] |= 3    mouse
LEDkey.LEDGeneral_Char_Set:     buff[1] |= 8    LED
```

Global commands were found by locating the special constants:

```
Send_SwLayer:          buff[0] := 0xA1, buff[1] := layer      switch layer
Send_WriteFlash_Cmd:   buff[0] := 0xAA, buff[1] := 0xAA       commit to flash
KeyBoardVersion_Check: buff[0] := 0x00, buff[1] := 0x00       ping (ReportID probe)
```

**That is everything static analysis yielded.** And several parts of that understanding were wrong.

### Step 5 — Measurement: where the guesses collapsed

The first implementation, built purely from static analysis, **did not work.** Each error was corrected by firing packets at the real device.

The tool for this was `tools\hidwrite.ps1` — it calls SetupAPI directly from PowerShell, with no GUI involved. That separation was the point: it let bugs in the app be told apart from misunderstandings of the protocol.

#### ① `HidD_SetOutputReport` cannot write to this device at all

Both transport methods were tried against all three candidate ReportIDs:

```
ReportID 0: SetOutputReport=False(err 0)  WriteFile=False(err 87)
ReportID 2: SetOutputReport=False(err 0)  WriteFile=False(err 87)
ReportID 3: SetOutputReport=False(err 0)  WriteFile=True (err 0)   ← the only success
```

**`HidD_SetOutputReport` fails on every ReportID.** This device does not accept SET_REPORT control transfers — only the interrupt-out endpoint (`WriteFile`). And the ReportID is **`3`**.

#### ② Sequence `0` is a header — not knowing this erased mappings

The first measurement burned F13–F18 onto keys 1–6, and **all existing mappings vanished.** Re-reading `Download_Click`'s loop explained why:

```
IL_0192:  V_0 := V_0 + 1
IL_0197:  if V_0 <= Data_Send_Buff[KeyGroupCharNum] then goto loop start
```

Not `<`, but **`<=`**. And the `switch`'s `case 0` always writes `0` into the key-code slot:

```
case 0:  V_1[4] := buff[4];  V_1[5] := 0        ← header
case 1:  V_1[4] := buff[4];  V_1[5] := buff[5]  ← step 1
case 2:  V_1[4] := buff[6];  V_1[5] := buff[7]  ← step 2
```

**Sequence 0 is a header; the real steps start at 1.** Even a single-combo key needs two packets. Sending only the header and no step packets makes the device erase the mapping — an accidental discovery that later became the way to clear a key.

It also settled that the macro limit is **5 steps, not 6**, since the `switch` only covers `case 0`–`case 5`.

#### ③ This device does not support layers

Different values were burned onto the same key across layers 1/2/3:

- With the device switched to layer 3, key 4 and the knob still emitted **the values written under layer 1**
- After `0xA1 01` switched back to layer 1, key 1 still emitted **layer 3's value**

There is one shared mapping store; the layer nibble and `0xA1` are ignored. **This finding exposed a serious bug** — the code at the time iterated over all three layers when applying, and because the store is shared, layers 2 and 3's empty-key packets overwrote what layer 1 had just written. Pressing `Apply` erased everything.

#### ④ Packet structure differs completely per key type

An attempt to implement media keys with the keyboard structure prompted a re-read of `Download_Click`'s branching:

```
IL_0083:  if (buff[1] and $0F) <> 1 then goto IL_01af   ← only keyboard runs the sequence loop
IL_01af:  if (buff[1] and $0F) <> 2 then goto IL_0219   ← media
IL_0219:  if (buff[1] and $0F) <> 8 then goto IL_0279   ← LED
IL_0279:  if (buff[1] and $0F) <> 3 then goto IL_0301   ← mouse
```

**The sequence/header concept exists only for the keyboard type.** The other three finish in a single packet, each filling its own format from `[2]` onward.

Media codes also varied by ReportID generation. Extracting the values for our generation (3) revealed they are **standard USB HID Consumer Page usage IDs**:

```
KEY_Play:      ReportID 0 → 0x40    ReportID 3 → 0xCD   (Play/Pause)
KEY_VolumeAdd: ReportID 0 → 0x40    ReportID 3 → 0xE9   (Volume Increment)
```

Mouse turned out to be four bytes at `buff[5..8]` — a **standard HID mouse report** (buttons/X/Y/wheel).

#### ⑤ What only real use revealed

After the key-capture feature was built, pressing `Ctrl+C` stored `{"mods": 0, "code": 6}` — **the `C` survived, the `Ctrl` did not.**

The hook was contradicting itself. Modifier state was read via `GetAsyncKeyState`, but **the same hook swallowed the modifier keydown**, so Windows' key-state table never updated. It was asking the system for information it had itself consumed. The fix was to have the hook track keydown/keyup itself.

The code compiled and passed review. **This was the kind of defect that only surfaces when a human actually presses the keys.**

### Static analysis versus measurement

| Learned from IL | Confirmed only by measurement |
|---|---|
| VID and interface filter | ReportID value (`3`) |
| 8-byte payload | Transport method (`WriteFile` only) |
| Meaning of each buffer offset | Sequence 0 being a header |
| Key type codes (1/2/3/8) | Lack of layer support |
| Global commands (`0xA1`/`0xAA`/`0xB0`) | Physical key number ↔ position |
| Key codes being standard HID usages | Modifier bit assignment |
| That it branches per type | What the three LED modes actually do |

**IL tells you what the program sends; it does not tell you how the device interprets it.** There was no substitute for measurement.

---

## Protocol reference

### Connecting

1. `HidD_GetHidGuid` for the HID interface class GUID
2. `SetupDiGetClassDevs` + `SetupDiEnumDeviceInterfaces` to enumerate HID devices
3. Keep only paths containing `mi_01`
4. `CreateFile`, then `HidD_GetAttributes` to confirm VID `0x1189` / PID `0x8890`
5. `HidP_GetCaps` for `OutputReportByteLength` (= 65)
6. Probe the ReportID by pinging (`0x00 0x00`) with `0` → `2` → `3` — this device answers on `3`

> On Win64, `SP_DEVICE_INTERFACE_DETAIL_DATA.cbSize` is **8**. Computing it as `SizeOf(DWORD) + SizeOf(Char)` gives 6, and `SetupDiGetDeviceInterfaceDetail` then rejects every interface with `ERROR_INVALID_PARAMETER` — the device is never found.

### Transport

```
65-byte buffer:  [ReportID][8 data bytes][56 zero bytes]

WriteFile(handle, buffer[0], 65, written, nil)
```

`HidD_SetOutputReport` always fails on this device. Only `WriteFile` works.

### Packet structure — entirely type-dependent

Only the first two bytes are common:

```
[0]  key number (0 cancels the transmission)
[1]  (layer << 4) | key type      the layer nibble is ignored by this device
```

| Type | Packets | `[2]` | `[3]` | `[4]` | `[5]` | `[6]` |
|---|---|---|---|---|---|---|
| `1` keyboard | **N+1** (header + N steps) | combo count | sequence | modifier | key code | — |
| `2` media | **1** | Consumer code | reserved | — | — | — |
| `3` mouse | **1** | button bits | X delta | Y delta | wheel | reserved |
| `8` LED | **1** | mode number | — | — | — | — |

#### Keyboard — sequence 0 is a header

Configuring N combos takes **N+1 packets**:

```
[key][type][N][0][modifier][0x00]      sequence 0 — header, key code must be 0
[key][type][N][1][modifier][keycode]   sequence 1 — first real step
[key][type][N][2][modifier][keycode]   sequence 2 — second step
...
```

**Omitting the header makes the device erase the mapping.** Conversely, sending only the header and skipping sequence 1 onward clears that key — this is how empty keys are handled.

Sequences run `0`–`5`, so macros are capped at **5 steps**.

Example — `Ctrl+Shift+S` on key 1:

```
01 11 01 00 03 00 00 00     header   (layer1<<4|type1 = 0x11, mods 0x03)
01 11 01 01 03 16 00 00     step 1   (S = 0x16)
```

#### Modifier bits (standard HID)

| Bit | Value | Meaning |
|---|---|---|
| 0 | `0x01` | Ctrl |
| 1 | `0x02` | Shift |
| 2 | `0x04` | Alt |
| 3 | `0x08` | Win |

#### Media — standard Consumer Page

A single packet, with the code at `[2]`:

| Action | Code | Consumer Page usage |
|---|---|---|
| Play/Pause | `0xCD` | Play/Pause |
| Previous track | `0xB6` | Scan Previous Track |
| Next track | `0xB5` | Scan Next Track |
| Mute | `0xE2` | Mute |
| Volume up | `0xE9` | Volume Increment |
| Volume down | `0xEA` | Volume Decrement |

Example — volume down on knob turn-left:

```
0D 12 EA 00 00 00 00 00     key 13, layer1|type2, 0xEA
```

#### Mouse — standard HID mouse report

`[2]`–`[5]` are buttons/X/Y/wheel:

| Action | Buttons `[2]` | X `[3]` | Y `[4]` | Wheel `[5]` |
|---|---|---|---|---|
| Left button | `1` | 0 | 0 | 0 |
| Right button | `2` | 0 | 0 | 0 |
| Middle button | `4` | 0 | 0 | 0 |
| Wheel up | `0` | 0 | 0 | `1` |
| Wheel down | `0` | 0 | 0 | `0xFF` (-1) |

**Buttons and wheel occupy different bytes**, so a single code value cannot express them. Internally this app uses identifiers `MOUSE_LEFT`–`MOUSE_WHEEL_DOWN` (1–5) and expands them into four bytes in `MiniKB.Protocol` just before transmission.

### Key numbers

| Number | Target |
|---|---|
| `1`–`6` | physical keys — **row-major**, top-left is 1 |
| `13` / `14` / `15` | knob — turn left / press / turn right |
| `7`–`12`, `16`–`18` | for 12-key / 2-knob models (absent on this device) |

```
┌──────┬──────┬──────┐
│  1   │  2   │  3   │      ╭─────╮
├──────┼──────┼──────┤      │ 13◀ │
│  4   │  5   │  6   │      │ 14● │
└──────┴──────┴──────┘      │ 15▶ │
                            ╰─────╯
```

### Global commands

| `[0]` | `[1]` | `[2]` | Action |
|---|---|---|---|
| `0x00` | `0x00` | — | ping (ReportID probe) |
| `0xA1` | layer number | — | switch layer — **ignored by this device** |
| `0xAA` | `0xAA` | — | **commit to flash** — required for settings to persist |
| `0xB0` | `(layer<<4)\|8` | mode | set LED mode |

There are three LED modes:

| Mode | Behaviour |
|---|---|
| `0` | off |
| `1` | always on |
| `2` | cycling — the six keys light in turn, with randomly changing colour (RGB) |

### Full transmission flow

Pressing `Apply` sends:

```
A1 01 ...                    switch to layer 1
01 11 01 00 03 00 ...        key 1 header
01 11 01 01 03 16 ...        key 1 step 1
02 11 01 00 00 00 ...        key 2 header      (header alone = cleared)
...                          keys 3–6, knob 13–15
```

`Save to device` then sends `AA AA` to commit to flash. Until that point the configuration is volatile.

**The entire profile is rewritten every time.** A partial write would leave the device's leftover state disagreeing with the profile, and since the device cannot be read back, that disagreement would be undetectable.

---

## Application structure

```
HIDKeyboard\
├─ build.ps1                 build script
├─ README.md                 Korean
├─ README.en.md              this file
├─ src\                      sources and project files
│  ├─ HIDKeyboard.dpr        entry point
│  ├─ HIDKeyboard.rc         resource script (embeds the manifest)
│  ├─ HIDKeyboard.manifest   PerMonitorV2 DPI declaration
│  ├─ MiniKB.Types.pas       shared types, constants, exception hierarchy
│  ├─ MiniKB.HID.pas         Win32 HID wrapper — enumerate, open, write, presence check
│  ├─ MiniKB.Protocol.pas    packet assembly (pure functions, device-agnostic)
│  ├─ MiniKB.KeyCodes.pas    HID usage code ↔ display name tables
│  ├─ MiniKB.Model.pas       TKeyStep · TKeyBinding · TProfile
│  ├─ MiniKB.Profile.pas     profile JSON serialisation + file IO
│  ├─ MiniKB.Layout.pas      physical layout definition (key number ↔ screen position)
│  ├─ MiniKB.Capture.pas     low-level-hook key combination capture
│  ├─ Main.pas / .dfm        main form
│  └─ LEDConfig.pas / .dfm   LED settings dialog
├─ bin\                      HIDKeyboard.exe          (git-ignored)
├─ dcu\                      compilation intermediates (git-ignored)
├─ tools\                    diagnostic scripts
└─ docs\PROTOCOL.md          full protocol specification
```

Dependencies flow one way:

- **`MiniKB.Protocol` does not reference `MiniKB.HID`.** It is a set of pure functions that know nothing about the device, so a protocol misunderstanding has exactly one place to be fixed, and its output can be verified without hardware present
- **`MiniKB.Capture` references neither the model nor the UI.** It manages the hook, interprets key combinations, and hands results back through a callback
- **`MiniKB.Layout` references neither device nor protocol.** It holds layout definitions only

There are no external dependencies. `setupapi.dll` and `hid.dll` are declared directly, so deployment is a single executable.

---

## Building

Delphi 13.0 (Studio 37.0), Win64 only. 32-bit is not supported.

```powershell
.\build.ps1          # full rebuild
.\build.ps1 -Run     # build, then launch
```

The script terminates any running `HIDKeyboard.exe` first (linking fails otherwise), creates the output folders, and runs two steps in order.

**Step 1 — resource compilation.** Embeds the manifest (PerMonitorV2 DPI declaration) as an `RT_MANIFEST` resource. The `.dpr`'s `{$R *.res}` links this file, so skipping this step breaks the build.

```
brcc32.exe HIDKeyboard.rc
```

**Step 2 — compilation.**

```
dcc64.exe -B -U"C:\works\COMPONENT\core\src" "-NSSystem;Winapi;Vcl;Data" ^
          -NU"..\dcu" -E"..\bin" HIDKeyboard.dpr
```

| Option | Meaning |
|---|---|
| `-B` | full rebuild |
| `-U` | search path for shared components (`SCLog` etc.) |
| `-NS` | namespace prefixes |
| `-NU` | **DCU output folder** — intermediates go to `dcu\` |
| `-E` | executable output folder |

Both commands run from `src\`. Sources and project files live there together; only intermediates (`dcu\`) and the result (`bin\`) go elsewhere.

> The `-U` path points at a logging unit (`SCLog`) that is not part of this repository. Replace it with your own logger, or stub out the `TSCLog.Instance.Info/Warn/Error` calls, to build without it.

---

## Profile files

Location: `%APPDATA%\HIDKeyboard\profiles\<profile name>.json`

**The filename is the profile's identity.** Copying a file in Explorer creates a new profile as-is. The `name` field inside the JSON is for human readers; the app does not read it.

Editing a key in the app saves to that profile file immediately — there is no separate Save button. The `*` in the window title does not mean "unsaved file"; it means **not yet applied to the device**.

Format:

```json
{
  "name": "default",
  "layout": "6key-1knob",
  "layers": {
    "1": {
      "4": {
        "type": "keyboard",
        "steps": [
          { "mods": 10, "code": 22 }
        ]
      },
      "13": {
        "type": "media",
        "steps": [
          { "mods": 0, "code": 234 }
        ]
      }
    }
  }
}
```

- Keys under `layers` are layer numbers (always `"1"` on this device); keys within are physical key numbers (1–6 for body keys, 13/14/15 for knob left/press/right)
- `type` is one of `keyboard` / `media` / `mouse`. LED is a device-global command rather than a key binding, so it is not stored in profiles — apply it directly from `Tools → LED settings...`
- `steps` is the ordered list of (modifier, keycode) pairs — only `keyboard` can hold more than one (a macro); `media` and `mouse` always hold exactly one
- Above, `mods: 10` is `0x0A` = Shift + Win and `code: 22` is `0x16` = `S`; `code: 234` is `0xEA` = volume down
- **Key codes are stored as numbers.** Display names can change with the UI and would break file compatibility

---

## Diagnostic scripts

PowerShell scripts under `tools\` for exercising the protocol and HID layer without the app. Run each with `pwsh -ExecutionPolicy Bypass -File <script>`.

**These tools were central to reconstructing the protocol** — they made it possible to tell an application bug apart from a protocol misunderstanding.

| Script | Purpose |
|---|---|
| `hidwrite.ps1` | Burns protocol packets to the device directly, with no GUI involved. Switches select what to verify: `-Phase2` (knob numbers, modifier bits), `-LayerTest` (whether layers work at all), `-MediaTest` (media and mouse encoding), `-LedMode N` (LED modes), `-SwitchTo N` (layer switch only), `-Restore` (clear keys 1–6) |
| `keyprobe.ps1` | Displays the virtual key code of whatever is pressed. F13–F18 mappings leave no visible characters, so this is how physical keys were matched to codes |
| `readcaptions.ps1` | Enumerates every child control's text in the running `HIDKeyboard.exe` window — for checking UI state where the GUI cannot be seen directly |
| `readlog.ps1` | Reads the running app's log memo verbatim, to inspect progress and transmitted packets without the GUI |

---

## Known limitations

- **Layers are not supported.** The protocol and model layers retain the concept (up to 3), but measurement showed this device has a single shared mapping store and ignores the layer-switch command (`0xA1`). The app always uses and transmits layer 1 only. The layer plumbing survives in the protocol layer because other firmware generations may honour it
- **The device cannot be read back.** Profile files are the single source of truth; losing one loses that configuration
- **Macros are capped at 5 steps.** Media and mouse types have exactly one step by nature
- **Hotplug is imprecise.** `DBT_DEVNODES_CHANGED` is used as a re-probe signal, so other USB devices connecting or disconnecting also trigger a re-probe. It acts only when the connection state actually changes, so there is no harmful side effect, but it is not precise
- **`Constraints.MinWidth` is pinned to the design width (800)**, so the window cannot be made narrower

---

## Lessons from the work

### Static analysis gets you halfway

IL disassembly revealed **what the program sends**. It could not reveal **how the device interprets it**. Misreading one loop condition (`<` versus `<=`) erased mappings, and the fact that layers do not work at all was invisible until measured.

**What you read out of a binary is a hypothesis. It becomes fact when the device answers.**

### Separating the measurement tool from the app was decisive

Being able to fire packets directly with `hidwrite.ps1` meant that when something broke, **"did the app build it wrong, or is the protocol understanding wrong?"** could be answered immediately. Testing only through the app would have mixed both layers of error together.

### Documentation that disagrees with code costs you

The most expensive mistakes here all lived **where prose and implementation diverged**.

- The plan's prose said "falls back to `WriteFile`" while its sample code did not — the implementer followed the code, and the device stayed silent
- A comment correctly said "8 on Win64" while the code computed 6 — the device was never found

That is why this repository records measurement results in the spec, section by section, with their evidence. Anyone returning to this device should start from that document, not from the code.

### Some defects are only visible from the whole

No amount of scrutiny of an individual feature reveals **an invariant broken across several files**.

One line loaded a profile's name from the file's contents. In isolation it looks fine — it even handles the default correctly. But save, delete, and listing all treat **the filename** as identity, and only seeing those together exposes the contradiction: copy a profile file, edit it, and the edit lands in the original, unrecoverably, because the device cannot be read back.

**That is what a final pass over the whole is for.**

### Real use finds what verification cannot

Key capture compiled, passed review, and had all three hook-release paths verified. Yet **pressing `Ctrl+C` captured only `C`.**

The hook swallowed the modifier keydown, so Windows' key-state table never updated — and the code was reading that state via `GetAsyncKeyState`. A structure that asks the system for what it has itself consumed looks perfectly natural in source.

**However thorough static verification is, it does not substitute for real use.**

---

## Protocol specification

The complete protocol — device identification, transport, packet structure, layer/media/mouse/LED encoding, and the measurement evidence with dates — is recorded in [`docs/PROTOCOL.md`](docs/PROTOCOL.md). That document is written in Korean.

It is the most valuable asset in this repository. Code can be rewritten; reconstructing this protocol would mean repeating the whole process.

## License

MIT
