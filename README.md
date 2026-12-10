# Imagio

A small macOS image converter.

```sh
./build.sh             # builds build/Imagio.app
open build/Imagio.app
./test.sh              # converter tests
```

Pick an output format (PNG, JPEG, HEIC, TIFF), then drop images on the window or
click to pick them. The input type is detected from each file's contents. Each
batch goes to `~/Pictures/Imagio/<yyyy-MM-dd_HH-mm-ss>/` (destination is changeable).

Originals are untouched. Outputs do not carry EXIF data (date, GPS). Animated
images convert to a single frame. JPEG puts transparent areas on white.
Needs macOS 13+ and the Xcode Command Line Tools to build.
