# Pixel Sortium video patch for Windows

## Launch

Open `PixelSortium-Windows-x64\PixelSortium.exe`. If you have the ZIP bundle, extract the full folder first. Keep `data` and the DLLs beside the executable. The bundle includes the x64 C++ runtime, OpenCV, and its FFmpeg codec plugin. It uses the system graphics driver for the OpenGL 4.3 preview.

Copy videos to `data\images` inside the application folder. Select the input in the file list, adjust the existing controls, and click **Sort**. Pixel Sortium saves a timestamped MP4 in the same folder. **Stop** and a normal window close finalize the frames written so far. Clicking **Sort** again processes the selected file from its first frame.

## Cause and fix

The original Windows release reported 52 frames for `Main_3.mp4`, which has 51 decodable frames. The export loop used equality with the reported total to stop. After writing frame 51, it tried to convert the empty result of the next read. OpenCV raised `!_src.empty()` in `cvtColor`, and the MP4 was left without its index.

The loop now checks every read. Frame count metadata drives progress and helps flag an early stop. The decoder and encoder run in order, and the MP4 closes at end of stream. The patch also validates the first frame, output geometry, frame rate, and writer startup. It uses OpenCV's FFmpeg backend explicitly for consistent Windows video I/O.

The sort and encoder reuse one BGR frame buffer. Rotation and encoding wrap existing pixels in non-owning OpenCV views. The patch removes redundant full-frame resizes and colour conversions and waits for row workers before replacing the sort buffer. The original sorting code, thresholds, mask controls, and interpolation settings remain in use.

The backup branch is `backup/pixel-sortium-before-video-fix` at `4848ea6`.

## Windows validation

| Test | Result |
|---|---|
| `Main_3.mp4` through the portable app's **Sort** button | 51 of 51 frames at 1920×1080 and 25 fps. FFmpeg decoded the export without errors. |
| Six consecutive copies of `Main_3.mp4` in one input | 306 of 306 frames at 1920×1080 and 25 fps, with a successful process exit. In the repeat run, private memory peaked at 719 MiB during warm-up, held at 635 MiB near the end, and fell to 467 MiB after export. |
| Truncated copy advertising 51 frames with only 32 available | The original pipeline reached the empty-frame OpenCV assertion. The patch saved a playable 32-frame MP4 that matched the first 32 frames of the full export. |
| Visual comparison against the backed-up sorting code | FFmpeg RGB frame hashes and timestamps matched for 51 of 51 output frames at 0° and 51 of 51 at 45°. Both builds used the same OpenCV and FFmpeg versions, the default Brightness thresholds of 0.25–0.80, and 100% falloff. |
| Stop, restart, and close during export | Stop saved 22 frames. Restart began at frame one, and closing the window saved 23 frames from that run. Both files decoded and matched the corresponding start of the full export. |

## Build from source

Use an isolated [openFrameworks 0.12.1 Windows x64 SDK](https://github.com/openframeworks/openFrameworks/releases/tag/0.12.1), [Visual Studio 2022 Build Tools](https://visualstudio.microsoft.com/downloads/#build-tools-for-visual-studio-2022) with the x64 C++ tools and Windows 11 SDK, and the [OpenCV 4.11.0 Windows package](https://github.com/opencv/opencv/releases/tag/4.11.0). Extract the OpenCV package and keep its licenses alongside its `build` directory. Clone [ofxDatGui](https://github.com/braitsch/ofxDatGui) at commit `21dadfe612c16bf364d9bcdfe5a6055ab4eb2891` into `addons\ofxDatGui` under the openFrameworks SDK.

Run this from the source directory with the paths to those packages. The script applies a small ofxDatGui compatibility patch and generates the missing Visual Studio project under the SDK.

```powershell
.\tools\build-windows.ps1 -OpenFrameworksRoot 'D:\path\to\of_v0.12.1_vs_64_release' -OpenCvBuild 'D:\path\to\opencv\build'
```

## Export limits

The legacy `mp4v` export is lossy and uses 8-bit video at a constant nominal frame rate. Audio, variable frame timestamps, and source colour metadata are outside that export path. The app requires even frame dimensions and a fixed resolution throughout the clip. A forced process termination can still leave an unfinished MP4.
