<p align="center"><img src="docs/icon.png" width="128" alt="Bonsai icon"></p>

# Bonsai

Menu bar app that lists every git worktree on your Mac, shows whether it's safe to delete (merged PR, no local changes) and how much space it uses, and cleans up worktrees or their build output.

<p align="center"><img src="docs/screenshot-dark.png" width="420" alt="Bonsai in dark mode"></p>

Works with any git project: build output is detected for Xcode, Gradle, Node, Rust, Python, Dart, .NET and more, and only gitignored folders are ever counted.

## Install

1. Install and sign in to the GitHub CLI: `brew install gh && gh auth login`
2. Download the latest zip from [Releases](https://github.com/bstillitano/bonsai/releases/latest) (or `gh release download --repo bstillitano/bonsai -p '*.zip'`), unzip, and move `Bonsai.app` to Applications.
3. Open it. If macOS blocks it, go to System Settings → Privacy & Security and click **Open Anyway** (one time only).

Updates install from the app itself (gear menu → Check for Updates). It also checks every 10 minutes.

## Settings

Gear menu: scan folders (defaults to your home folder, 4 levels deep), launch at login, updates.

Launch at login from the terminal: `/Applications/Bonsai.app/Contents/MacOS/Bonsai --launch-at-login` (or `--no-launch-at-login`).

## Release

```sh
./release.sh 1.2.0
```

Builds a universal app, zips it, and publishes it as a GitHub release that running copies pick up.
