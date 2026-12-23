## Main Menu 1.5.0

A controller-first game launcher for iPhone, built for landscape.

### What's new in 1.5.0
- **Shorter editor.** Y opens Change art, Rename, Launch settings and Remove. Changes to a saved game are kept when you back out.
- **Sort by recently played**, a new setting that replaces "Show launch stats".
- **Arrange your games.** With sorting off, LT and RT move the selected game on Home.

### What's new in 1.4.1
- The top bar shows the controller's own name.
- My games uses the art you chose for each game as its icon.
- The Library scrolls with the controller selection.
- App Store search shows real names and icons, with unrelated apps filtered out. Catalog entries now get their App Store icons.

### What's new in 1.4.0
- **Sharp on external displays.** The interface is now drawn at the display's own resolution instead of being stretched from phone size.
- **Editing happens on the display.** The game editor and art pickers are part of the app screen and work with the controller.
- **Built-in controller keyboard** for names, URL schemes, App Store search and the SteamGridDB key.
- **Art from your photos.** Pick any picture in your library as a game's poster. SteamGridDB still works too. The first time, allow photo access on the iPhone.

### What's new in 1.3.1
- Home tiles no longer slide under the sidebar, and the small caption under the game title is gone.

### Also in 1.3.0
- **Find URL schemes on this phone.** In a game's editor, tap the button to check a list of likely schemes (Hollow Knight, Balatro, Riot, HoYoverse and more) and see which ones your installed apps answer to. Tap one to use it, then Test launch. This gives launching without the Shortcut when a game has a hidden scheme.

### Also in 1.2.3
- **Art you pick by hand now stays.** Automatic art fetching (including "Fetch game art" and saving the API key) never overwrites it. Choose "Use automatic art" in the picker to go back.
- **My games tab fixed.** It no longer shows catalog rows.

### Also in 1.2.2
- **Touch controls.** Tap a game to launch it. Press and hold a game (on Home or in My games) for a menu with Launch, Edit and Remove.

### Also in 1.2.1
- **Shortcut setup guide** in Settings, with a one-tap install of the shared `Main Menu Launch` Shortcut, a button to build it yourself, and a test button.
- The App Store search in the Library now shows what it is doing (searching, number of results, or an error).

### What's new since 1.1
- **Console-style home.** A single row of game tiles, big poster art, and the selected game's name and launch method underneath.
- **Game art from SteamGridDB.** Paste a free API key in Settings and posters are fetched automatically. In a game's editor, "Choose game art" lets you search a title and pick a different poster.
- **Search the whole App Store** from the Library to add any game, not only the ones in the URL scheme list.
- **External display.** Plug the phone into a monitor (USB-C or AirPlay) and Main Menu fills the screen. The phone drops to a black, minimum-brightness standby and stays awake. Tap it to wake for 20 seconds, or turn this off in Settings.
- **One shared Shortcut** for games without a URL scheme, instead of one Shortcut per game.
- Each build now has its own version number, so Feather shows updates.

### Setting up the shared Shortcut (once)
1. Open Shortcuts and create a new shortcut named exactly `Main Menu Launch`.
2. Add the action **Open App** and set its app to the **Shortcut Input** variable.
3. In each game's editor, set "App name for the Shortcut" to the name under the game's icon on your Home Screen.

Games with a URL scheme, such as Genshin Impact, launch directly and don't need the Shortcut.

### Install
This is an unsigned IPA. Import it into Feather and sign it. The bundle ID is `dev.elder.mainmenu`, so it installs next to older builds that used a different ID.

### Controls
D-pad or left stick to move, A to launch or select, X and Y for the extra actions shown in the bottom bar, B or Menu to go home, LB and RB to switch tabs.
