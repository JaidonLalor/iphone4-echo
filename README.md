<img src="resources/Icon@2x.png" width="57" alt="echo icon">

# echo

A double exposure camera for a jailbroken iPhone 4 on iOS 4.2.

Take one shot, line up the second through a ghost of the first, then pick how they blend: Screen, Lighten, Add, Mix, Multiply, Darken, Overlay, Soft light, Hard light, Difference or Exclusion. Saved photos go to the camera roll and to the app's gallery, which keeps both shots so any photo can be edited again.

- Tap the picture to focus. Slide a finger across it to fade the ghost. The button at its top left switches to the front camera; the X at its top right drops the first shot.
- After the first shot it shrinks into the middle of the shutter, so the shutter shows what the next shot goes on top of.
- The bolt to the right of the shutter turns the flash on or off. The app remembers which.
- Hold the phone sideways for a wide photo. The ghost turns to match.
- The landscape at the picture's bottom left uses a photo already on the phone as the next shot. A photo comes out wide only if both shots are.
- On the blend screen, tap either shot at the top to edit just that one: brightness, contrast, color and opacity on the slider (two taps on it reset), pinch to zoom, drag to move, two taps on the photo to put it back. Replace takes or uploads another in its place. Done takes its color from the photo. Edit on a saved photo opens the same screen with its last edits, and Save replaces it in the gallery and adds a copy to the camera roll.
- Slide the row of blends and let go: it settles with one in the middle and uses that. Swiping the photo moves one along. Swap, shown only for Overlay, Soft light and Hard light, puts the other shot on top.

The app is gray apart from the Done button while editing and two things in Rose (pink, peach, coral and mauve, smoothed together): the badge and the gallery's title. See [Palette.h](src/Palette.h). The few words that matter are set in Blur, everything small in Geist.

## Build

Same setup as [Looper](https://github.com/JaidonLalor/iphone4-looper): a `../toolchain` folder, `ldid`, `dpkg` and `iproxy`.

```
iproxy -s 127.0.0.1 2222:22
make install
```

`uiopen echo:shoot` over SSH presses the shutter and `uiopen echo:gallery` opens the gallery, for testing without touching the phone. Wait several seconds after a first install before using them, or the phone shows an "Unsupported URL" alert.

`make icon` redraws the icon from [tools/icon.html](tools/icon.html) with headless Chrome and ImageMagick.

Geist is under the [SIL Open Font License](resources/fonts/OFL.txt). Blur is FF Blur, a commercial typeface, so it is not in the repo: put your copy at `resources/fonts/Blur.ttf` before building.
