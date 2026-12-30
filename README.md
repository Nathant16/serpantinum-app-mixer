# App Mixer

**Per-app volume • Grouped apps • Mute all • Output routing**

App Mixer is an enhanced per-application volume mixer for
[Serpantinum](https://serpantinum.dev). It adds a **Mixer** tab directly inside
the native volume popup, built with the same controls, colours and layout as
the shell's own Outputs, Inputs and Streams tabs.

![App Mixer tab in the volume popup](preview.png)

English | [Russian](README.ru.md)

## Contents

- [Features](#features)
- [Requirements](#requirements)
- [Installation](#installation)
- [Permissions and privacy](#permissions-and-privacy)
- [How it works](#how-it-works)
- [Settings reference](#settings-reference)
- [Limitations](#limitations)
- [Troubleshooting](#troubleshooting)
- [Development](#development)
- [License and credits](#license-and-credits)

## Features

### Mixer tab in the native volume popup

- Adds a **Mixer** tab next to Outputs, Inputs and Streams; no separate window
  and no restyling of the popup.
- Lists every application that is currently playing audio through PipeWire.
- Groups multiple streams of the same application into one card and shows how
  many streams it has.
- Application icons come from Serpantinum's own `AppMatcher` (desktop entries
  and icon theme); when no icon is found, the card shows a rounded letter
  badge.
- By default, each stream has:
  - a mute button,
  - a volume slider from 0 to 150% (configurable, see settings),
  - a percentage readout,
  - a stream title (media name / window title) when **Show stream details** is
    enabled.
- **Separate controls for each stream** setting (on by default): turn it off
  to show one mute button, one volume slider and one output pill per app card
  that apply to every stream of the app (for example, all tabs of a browser).
  The stream titles stay visible above the shared slider while **Show stream
  details** is enabled.
- **Group mute** button on cards with more than one stream in separate-controls
  mode: mutes or unmutes all streams of that app at once.
- **Mute all / Unmute all** button in the header for every app at once.
- **Output routing pill**: click it to move a stream to the next available
  audio output (or every stream of the app in combined mode). The pill shows
  the current output, switches to a lavender highlight when a stream is routed
  away from the default output, and hides itself when fewer than two outputs
  are available or `pactl` is missing.
- Streams playing through Serpantinum's internal `serpantinum_sink` filter are
  displayed as using the real default output; the internal sink is never
  offered as a routing target.
- Reactive updates: streams appear and disappear as apps start or stop playing;
  volume and mute changes made in other apps (native Streams tab, `pactl`,
  `wpctl`) are reflected immediately, and routing changes made elsewhere are
  picked up by a lightweight refresh while the tab is open.
- Clean empty state when nothing is playing and a clear card when the `audio`
  permission is missing.
- English and Russian translations.

## Requirements

- Serpantinum **2.8.3** or newer (uses the native `volume.tab` addition and
  `PanelTab` API).
- PipeWire with `pipewire-pulse` (or PulseAudio compatibility layer) for the
  optional output routing. Without it, per-app volume and mute still work
  through the shell's audio API; routing pills are hidden.
- `pactl` (from `libpulse`/`pipewire-pulse`) — optional, used only for listing
  stream-to-output mappings and moving a stream to another output.

## Installation

1. Install the plugin (marketplace, folder or `serpantinum plugin link`).
2. Grant the `audio` and `exec` permissions when Serpantinum asks. `audio` is
   required for the mixer; `exec` is only used for the optional routing calls
   to `pactl`.
3. Open the volume popup (bar volume module or `serpantinum msg toggle volume`)
   and choose the **Mixer** tab.

```bash
serpantinum plugin install nathant.app-mixer
serpantinum plugin validate .
```

Directly from this repository (unchecked):

```bash
serpantinum plugin install Nathant16/serpantinum-app-mixer
```

## Permissions and privacy

| Permission | Why it is needed |
| --- | --- |
| `audio` | Lists audio streams and outputs through the shell's audio API and changes per-stream volume and mute state. |
| `exec` | Runs `pactl --format=json list sink-inputs` and `pactl move-sink-input <stream> <sink>` for the output routing pill. |

Programs used: `pactl` (optional).

- No network access, no telemetry, no background daemons.
- The plugin does not write files. Its three settings are stored by Serpantinum
  in the shell configuration under `plugins["nathant.app-mixer"].settings`.
- Volume, mute and routing changes are the same operations the native volume
  popup and `pactl` perform; nothing is written to application data or system
  configuration.

## How it works

- **Tab registration**: the manifest contributes an addition with
  `place: "volume.tab"`; `MixerTab.qml` has `PanelTab` as its root and is
  loaded by the shell's own `PluginTabs` inside `VolumePopup`.
- **Streams**: `plugin.audio.apps` returns the shell's live PipeWire stream
  nodes. The plugin groups them by `application.name` (falling back to
  `application.process.binary`, node name or media name) and reads
  `application.icon_name` / app name for icons via `AppMatcher`.
- **Volume and mute**: changes are applied directly to each node's `audio`
  object (`audio.volume`, `audio.muted`), exactly like the native Streams tab.
  Unmuting happens automatically when a slider is raised above zero. With
  `separate_streams` off, the shared app slider shows the average volume of
  the group and writes the same value to every stream in it; the shared mute
  button mutes or unmutes the whole group.
- **Outputs**: the output list comes from `plugin.audio.sinks` with
  Serpantinum's internal filter sink removed. On activation, when streams
  change and every 1.5 seconds while the tab is active, `pactl --format=json
  list sink-inputs` maps each stream serial to its current sink. Clicking the
  output pill runs `pactl move-sink-input` and refreshes the mapping. Streams
  that sit on the internal filter sink are shown as the default output, so the
  first click moves them to the next real output. In combined mode the shared
  pill shows how many outputs the group uses when they differ, and moves every
  stream of the app to the next output one after another.
- **Boost**: the slider range is `0–150%` when `allow_boost` is enabled and
  `0–100%` otherwise. Changing any setting in **Settings → Plugins** updates
  an open mixer tab live.

## Settings reference

Plugin settings are stored by Serpantinum in the shell configuration under
`plugins["nathant.app-mixer"].settings`:

| Key | Default | Meaning |
| --- | --- | --- |
| `allow_boost` | `true` | Allow volume above 100% (slider range up to 150%). When off, sliders stop at 100%. |
| `show_details` | `true` | Show stream titles and the single-stream subtitle in app cards. |
| `separate_streams` | `true` | Show separate mute, volume and output controls for every stream. When off, each app card controls all of its streams together. |

Settings are shown in **Settings → Plugins → App Mixer**.

## Limitations

- Boost above 100% relies on PipeWire's per-stream volume support; very high
  values can clip depending on the application and its output samples.
- Routing requires `pactl` and at least two user-visible outputs. When only one
  output exists, routing pills are hidden and the rest of the mixer still
  works.
- Apps are grouped by their reported application name. Two unrelated tools
  with the same `application.name` would share a card.
- Streams are shown while they are alive; there is no history or persistence
  of per-app presets beyond what PipeWire's stream restore and Serpantinum
  already provide.
- With `separate_streams` enabled, output switching acts per stream. Moving an
  app with several streams moves only the stream whose pill was clicked; turn
  the setting off to move all streams of the app together.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| "Audio permission required" card | Enable **Audio** for App Mixer in **Settings → Plugins**, or run `serpantinum plugin permissions nathant.app-mixer grant audio`. |
| No routing pills | Ensure `pactl` is installed and at least two audio outputs are available. `exec` permission is also required. Pills are intentionally hidden with a single output. |
| "Could not move the stream to another output" | The stream may have ended, or the target sink is unavailable. Restart playback and retry. |
| Output pill still shows the old output | Wait a moment: the mapping refreshes every 1.5 seconds while the tab is open. |
| Volume cannot go above 100% | Enable **Allow volume above 100%** in plugin settings. |
| Stream titles are missing | Enable **Show stream details** in plugin settings. |
| Several sliders for one app's tabs | Turn off **Separate controls for each stream** in plugin settings to get one slider per app. |

## Development

No build step is required; the plugin is plain QML plus one small bridge in
`Main.qml`:

```bash
serpantinum plugin validate .
serpantinum plugin link /path/to/app-mixer
```

Files:

- `Main.qml` — `PluginMain` bridge that queries `pactl` and moves streams
  between outputs.
- `MixerTab.qml` — `PanelTab` root with the mixer UI, built from native
  `GlassFill`, `Draggable`, `IconButton`, `ClickButton` and theme colours.
- `i18n/en.json`, `i18n/ru.json` — translations.

## License and credits

AGPL-3.0-or-later. See [LICENSE](LICENSE).
