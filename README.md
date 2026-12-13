# Audio Timeline for Q‑SYS

![Version 1.0.1](docs/badges/version.svg) ![Q-SYS Designer 10.5.1 F6](docs/badges/designer.svg) [![License GPLv3](docs/badges/license.svg)](LICENSE)

Arrange files from a Q-SYS Core into a timed sequence. Audio Timeline manages the clips, while a standard Audio Player handles playback and audio routing.

[![Download Q-SYS ZIP](docs/badges/download.svg)](https://github.com/aronscolaro/qsys-audio-timeline/raw/refs/heads/main/downloads/qsys-audio-timeline.zip)　[SHA-256](downloads/SHA256SUMS.txt)　·　**Developed by Aron Scolaro**　·　[aronscolaro.com](https://aronscolaro.com)

![Empty Audio Timeline with Core Files, transport and clip editor](docs/images/audio-timeline-01-timeline.png)

The timeline starts empty. Select a named Audio Player to list its files and add your first clip.

Set **Script Access** on the player, select it in the panel and use **Add Clip**. Export the sequence before editing it on another system.

Extract the ZIP and install **Plugins/Audio-Timeline.qplugx**. Keep one installed copy per plugin ID.

## Panels and properties

Captured in Q-SYS Designer 10.5.1 on Windows in local emulation (F6).

<details>
<summary>Player connection and media folder</summary>

![Audio Timeline properties for a named player and Audio folder](docs/images/audio-timeline-properties.png)

</details>

<details>
<summary>Sequence backup</summary>

![Sequence Backup with JSON export and restore controls](docs/images/audio-timeline-02-backup.png)

</details>

## Install and connect

1. Extract the archive and open **Plugins/Audio-Timeline.qplugx** on the Windows computer running Q‑SYS Designer. The component appears under **Schematic Elements → Plugins**. [Q‑SYS plugin installation](https://support.qsys.com/en_US/application-notes/how-to-%7C-installing-custom-plugins-to-q-sys-designer)
2. Place **Audio Timeline** and an **Audio Player** in the design. Connect the Audio Player outputs to the existing audio path. Configure the player for individual files and turn off its **Loop** and **Auto-Play** controls.
3. Give the Audio Player a unique **Code Name**, such as `MusicPlayer`, and set **Script Access** to **Script** or **All**. Leave **Player Connection** set to **Named Component** on Audio Timeline. For pin-based integration, use the wiring below. [Q‑SYS named component access](https://help.qsys.com/Content/Control_Scripting/Using_Lua_in_Q-Sys/Component.htm)
4. Upload audio to **Core Manager → Files → Audio** or a subfolder. Run the design on the Core, open Audio Timeline and choose the player from the **Audio Player** menu at the top. Use **Refresh** after uploading or renaming files. [Q‑SYS Audio Player](https://help.qsys.com/Content/Schematic_Library/audio_file_player.htm)

**Core Files** reads the selected player's **All Files** control when available. The scan falls back to the player's root or the plugin's **Media Folder** property, which defaults to `Audio`. Folder names and file paths are relative to the Core's media directory.

## Edit and play a sequence

1. Select a file under **Core Files** and choose **Add Clip**. This opens a draft at the end of the current sequence.
2. Enter **Timeline Start**, **Start in File**, and **Duration**, then choose **Apply**. For example, a clip with `00:30`, `00:12`, and `00:20` starts 30 seconds into the sequence and plays from second 12 through second 32 of the file.
3. Select an existing clip in the **Selected Clip** menu to change its file or timing, jump to its start, or remove it. Timing fields accept seconds, `MM:SS.mmm`, or `HH:MM:SS.mmm`.
4. Use **Play**, **Pause**, **Stop**, and **Rewind**. To seek, drag **Scrub Timeline**, enter a time in **Go to Time**, or choose **Go to Clip**. A seek within the current playing clip uses the player's **Location** input. A seek to another clip loads that file and starts it at the corresponding offset. [Q‑SYS Audio Player controls](https://help.qsys.com/Content/Schematic_Library/audio_file_player.htm)

The sequence uses one player and plays one clip at a time. Gaps play as silence. The player switches files at cue boundaries, so the audible transition depends on file load and control timing. A sequence supports up to 128 clips and a 24-hour span. Minimum clip duration is 100 ms.

PCM WAV files and 32-bit float WAV files show a sampled waveform when the Core can read the media. WAV and FLAC durations prefill when their metadata is readable. Enter the duration manually for MP3s and any file whose duration is unavailable.

## Save and restore

**Apply** and **Remove Clip** save the sequence to a persistent control in the design. Playback starts on command after the design loads. Q‑SYS's normal design-state persistence applies. To transfer a sequence or keep a separate backup, open **Backup**, choose **Load Current Sequence**, and copy the JSON. Paste a saved sequence and choose **Restore Sequence** to replace the current sequence. The destination Core needs the same media paths. [Q‑SYS design-state persistence](https://help.qsys.com/Content/Q-Sys_Designer/002_Getting_Started.htm)

## Control-pin connection

Set **Player Connection** to **Control Pins** and expose the plugin's **Player Wiring** group and the matching pins on the Audio Player. This mode drives a dedicated player through the schematic wiring.

| Source | Destination |
| --- | --- |
| Audio Timeline → File Name | Audio Player → File Name |
| Audio Timeline → Location | Audio Player → Location |
| Audio Timeline → Play Trigger | Audio Player → Play Trigger |
| Audio Timeline → Stop Trigger | Audio Player → Stop Trigger |
| Audio Player → All Files | Audio Timeline → All Files |

**All Files** is optional when **Media Folder** points to the Audio Player's accessible folder. In both connection modes, expose **Play**, **Pause**, **Stop**, **Rewind**, and **Seek Seconds** as inputs for show logic. **Playing**, **Position Seconds**, and **Status** are feedback outputs.

## Verification

The plugin was syntax-checked with Lua 5.3 and exercised against a simulated Q‑SYS runtime. Hardware playback and control-panel rendering require a check in Q‑SYS Designer and on the target Core. Q‑SYS emulation can exercise control logic. Audio processing takes place on the Core. [Q‑SYS emulation limits](https://help.qsys.com/Content/Q-Sys_Designer/003_Emulate_Mode.htm)

With the design on the Core, confirm the file list matches the player's root. Add two clips with different offsets and a gap. Check that the correct audio starts, pause and resume within the first clip, seek to the gap and second clip, then confirm the clips are present after reopening the design.

To rerun the local simulation, install Lua 5.3 and `dkjson`, then run this from the plugin directory.

```sh
lua5.3 tests/simulate.lua
```

## License

The original software is licensed under the [GNU General Public License v3.0 only](LICENSE). See [NOTICE](NOTICE) for development attribution. When redistributing a version, preserve the notices and provide its corresponding source under GPLv3.
