<p align="center"><img src="docs/icon.png" width="128" alt=""></p>

# HP Launcher

A Mac app for playing the PC versions of Harry Potter and the Sorcerer's Stone, Chamber of Secrets and
Prisoner of Azkaban.

<p>
  <img src="docs/screenshot-hp1.png" width="32%" alt="Sorcerer's Stone">
  <img src="docs/screenshot-hp2.png" width="32%" alt="Chamber of Secrets">
  <img src="docs/screenshot-hp3.png" width="32%" alt="Prisoner of Azkaban">
</p>

[Download the latest release](https://github.com/macprotips/hp-launcher/releases/latest) (Apple silicon,
macOS 26).

You'll need your own legally obtained copies of the games. No game files come with this repo or the app.
Point it at your installed game folder, a ZIP or a disc image and it makes its own copy to play from.
Your original files are never changed.

## Ways to play

Each game has up to three options.

Original runs the actual Windows game in [CrossOver](https://www.codeweavers.com/crossover), with
[dgVoodoo 2.79.3](http://dege.freeweb.hu/dgVoodoo2/) handling the graphics. Newer dgVoodoo versions crash
these games, so Setup links straight to the right one.

Remastered is the part I've been working on: Chamber of Secrets and Prisoner of Azkaban running natively
on Apple silicon. Both are in beta and both are built into the app. More on them below.

Custom lets you plug in someone else's engine. [OpenHP1](https://github.com/SplittyDev/openhp1) works for
Sorcerer's Stone, and the launcher sets it up for you.

## The remasters

The originals are Unreal Engine games for Windows. Instead of emulating them, the remasters are native
engines that load each game's own packages and run its UnrealScript directly. No Wine, no Rosetta.

Chamber of Secrets runs on a fork of [SurrealEngine](https://github.com/dpjudas/SurrealEngine), the open
source Unreal Engine 1 reimplementation, with the classes and natives HP2 needs added on top. It renders
through Vulkan on MoltenVK and uses SDL3 for controllers. The game's exe never runs, so disc copies with
SafeDisc work fine.

Prisoner of Azkaban is Unreal Engine 2, which SurrealEngine doesn't support. That one is its own engine,
written from scratch in C++ with its own UnrealScript VM and a Metal renderer. For now it only accepts the
North American release and there's no controller support yet.

You can play both all the way through. They're beta, so expect differences from the originals in places
and please [report them](https://github.com/macprotips/hp-launcher/issues) if possible!

## Requirements

- Apple silicon Mac on macOS 26
- Your own legally obtained PC copies of the games
- For Original: CrossOver 26 or later (or CrossOver Preview) and dgVoodoo 2.79.3

## Building

You'll need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
tools/test.sh
tools/build.sh
```

Change `DEVELOPMENT_TEAM` in `project.yml` to your own to sign it. The remaster engines aren't part of this
repo, so a build from source only has Original and Custom.

## License

MIT for the launcher code. It doesn't cover the games or the remaster engines.

Not affiliated with Warner Bros., Electronic Arts or CodeWeavers. Harry Potter is a trademark of its
owners.
