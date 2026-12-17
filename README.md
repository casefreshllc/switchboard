# Switchboard

A small macOS menu bar app that opens files in different programs based on their **file name**. Built for 3D printing: send `Benchy (PrusaXL).3mf` to one slicer and `Benchy (U1).3mf` to another, and let everything else open in your normal default app.

Switchboard sits in the menu bar (not the Dock) and stays running, so files are handed off instantly. It only touches the file types you list. Every other file type is ignored completely.

## Download

Get **Switchboard.zip** from the [latest release](../../releases/latest), unzip it, and drag **Switchboard.app** into Applications.

The first time, right-click the app and choose **Open**, because it isn't notarized by Apple.

## Set up

On first launch, Switchboard turns on **Open at Login**, takes over `.3mf` files, and opens its settings.

1. **File types Switchboard handles:** type the file types you want, like `3mf` or `3mf, stl, gcode`, and click **Add**. Switchboard becomes the app that opens those types and remembers your previous app for each one. Each type shows **Active** when macOS is sending it to Switchboard.
   - If a type shows **Not active**, click **Fix**. If that doesn't work, in Finder select a file of that type → **Get Info** → **Open with** → **Switchboard** → **Change All**.
2. Next to each type, check the app to use when no rule matches (usually your everyday slicer).
3. **Rules:** enter text to look for in the file name, like `(PrusaXL)`, and pick the app that should open those files.
4. **Try a file name:** type a name to see where it would go.

Close the window when you're done. Switchboard keeps running in the menu bar. Click its icon for **Settings…**, **Open at Login**, or **Quit**.

## How the matching works

- Only listed file types go through Switchboard. Removing a type gives it back to its previous app.
- Rules are checked top to bottom, and the **first** match wins. Use a rule's **⋯** menu to move it up or down, or to delete it.
- Matching ignores upper/lower case unless you turn on **Match upper/lower case exactly**.
- If no rule matches, the file opens in that type's default app. If none is set, Switchboard asks once and remembers.
- Uncheck a rule to pause it without deleting it.
- If you quit Switchboard, double-clicking a listed file type starts it again automatically.

## Build from source

Requires macOS 13 or later with Xcode command-line tools:

```bash
./build.sh   # outputs build/Switchboard.zip
```

GitHub Actions builds on every push. Pushing a tag like `v1.0.0` publishes a release.
