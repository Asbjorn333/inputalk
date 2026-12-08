# Inputalk

Free, open-source dictation for macOS. Hold your shortcut key, speak, release — text appears wherever your cursor is.

This fork of [Inputalk](https://github.com/sebi75/inputalk) adds NVIDIA Parakeet TDT 0.6B v3 on Apple Silicon and keeps the existing OpenAI Whisper models.

No cloud. No API keys. No cost. Transcription runs entirely on your Mac via [WhisperKit](https://github.com/argmaxinc/WhisperKit) or [FluidAudio](https://github.com/FluidInference/FluidAudio).

<p align="center">
  <img src="assets/demo.gif" alt="Inputalk demo" width="720" />
</p>

## How it works

- **Hold the shortcut** (Right Option by default, Fn for existing users) — push-to-talk dictation. Release to transcribe and paste.
- **Tap the shortcut** — hands-free dictation. Tap again to stop. Keys, tap vs. double-tap, and hold are configurable in Settings → Dictation.
- **Microphone picker** in Settings and the menu bar; **History** keeps past transcripts locally (Settings → History).
- Works in any app — Slack, VS Code, Terminal, Messages, browser, email, anything with a text field.

## Install

On Apple Silicon, download this fork’s app ZIP from GitHub Releases, unzip it, and drag Inputalk.app to Applications. To build it yourself or use Whisper on Intel, follow the build instructions below.

The app ZIP is ad-hoc signed. On first launch, grant Microphone and Accessibility access to the installed copy. macOS may ask for a fresh grant when you replace a differently signed version of Inputalk.

## Models

Models download on first use and run offline once cached. Inputalk sends no audio or transcripts to the model host. Parakeet v3 uses the [FluidInference Core ML conversion](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml) of NVIDIA’s model on Apple Silicon and supports English, Danish, and 23 other languages.

| Model | Size | Speed | Quality |
|-------|------|-------|---------|
| OpenAI Whisper Tiny | 75 MB | ~10x realtime | Basic |
| **OpenAI Whisper Base** | **142 MB** | **~7x realtime** | **Good (default)** |
| OpenAI Whisper Small | 466 MB | ~4x realtime | Very good |
| OpenAI Whisper Medium | 1.5 GB | ~2x realtime | Excellent |
| NVIDIA Parakeet TDT 0.6B v3 | ~485 MB | — | Multilingual, Apple Silicon |

Switch models in Settings. Model data is stored in `~/Library/Application Support/com.inputalk.app/Models/` and removed on uninstall.

## Requirements

- macOS 14+
- Apple Silicon or Intel

## Build from source

Builds require Swift 6.2 or newer.

```bash
cd macos
./scripts/run-dev.sh
```

That wraps the debug binary in **Inputalk Dev** (`com.inputalk.app.dev`), a separate app from the copy in `/Applications`. macOS otherwise attributes microphone and accessibility permission to the installed app, so the local binary cannot record. Grant those permissions to **Inputalk Dev** when prompted.

`swift run` still compiles, but it launches a raw executable with no bundle identity. Do not use it when you need the microphone or global shortcut.

To build a local app with update checks disabled, run `./scripts/build-app.sh --local` from `macos/`. Quit the installed copy before opening `macos/dist-local/Inputalk.app` so the two apps do not compete for the global shortcut.

### Release build (signed + notarized)

```bash
# Set up .env with CODE_SIGN_IDENTITY
cd macos
./scripts/release.sh          # build + sign + notarize + DMG
./scripts/publish-release.sh  # publish to GitHub Releases (DMG + latest.json + appcast.xml)
```

### Optional Sparkle updates

This fork ships with update checks disabled. To provide updates for a signed distribution, configure your own [Sparkle](https://sparkle-project.org/) feed and publish the DMG, `appcast.xml`, and `latest.json` with the [`gh`](https://cli.github.com/) CLI.

Before publishing Sparkle updates, the maintainer must generate a Sparkle EdDSA key pair:

```bash
generate_keys
```

Add the printed public key to `macos/Resources/Info.plist` as `SUPublicEDKey`, and set `SUFeedURL` to your own appcast. Keep the private key in your keychain for Sparkle’s `sign_update` tool.

`publish-release.sh` expects `sign_update` on `PATH`. If it lives elsewhere, set:

```bash
SPARKLE_SIGN_UPDATE=/path/to/sign_update ./scripts/publish-release.sh
```

`build-app.sh` uses the Git commit count for release builds and the version in Info.plist for local builds.

## Project structure

```
macos/          Swift app (SPM, macOS 14+)
  Sources/      AppDelegate, services, views
  Resources/    Info.plist, entitlements, icons
  scripts/      build, release, publish
web/            Landing page (Next.js 15 + Tailwind)
video/          Launch video (Remotion)
```

## Tech

- [WhisperKit](https://github.com/argmaxinc/WhisperKit) — on-device speech-to-text via CoreML
- Swift 6, Swift Package Manager
- CGEvent tap for global Fn key capture
- Clipboard + simulated Cmd+V for text insertion
- Liquid Glass floating indicator (macOS Tahoe)

## License

[MIT](LICENSE)
