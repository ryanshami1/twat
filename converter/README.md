# Converter

Makes the tw@ website out of your own copy of GTA IV. It reads the game's web pages, pictures, font, sounds and emails, plays the pages' scripts, and writes it all as plain HTML.

It only reads the game and never changes it. The game's files and its archive key are not part of this code: the key is found in your own `GTAIV.exe` each time.

## What you need

- A Mac with macOS 14 or later
- Apple's command line tools (`xcode-select --install`)
- GTA IV for PC

## How to use it

In this folder, with your own paths:

```
swift run -c release converter "/path/to/Grand Theft Auto IV/GTAIV" ~/twat-site
```

The first path is the folder that has `GTAIV.exe` in it. The second is a new folder for the website; it can't be inside the game. If you add the path of a saved game at the end, the pages show what they would show at that point in the story.

If your game has The Lost and Damned and The Ballad of Gay Tony, their websites are included too.

Then open `index.html` in the new folder.

For music, put a song at `music/523.m4a` in the new folder. For the tab icon, put a picture at `icon.png`. Without them the site works too.

The code comes from [MacIV](https://github.com/ryanshami1/MacIV).
