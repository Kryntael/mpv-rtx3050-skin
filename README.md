# CineAnime RTX 3050 6GB — Custom mpv Skin & Config (Windows 11)

A lean, tuned, ready-to-drop-in `portable_config` (~28 MB) built specifically for:
- **CPU**: Intel Core i5-13450HX (10C / 16T)
- **GPU**: NVIDIA GeForce RTX 3050 6GB Laptop GPU (`Vulkan` + `NVDEC` + `AV1` + `dp4a`)
- **iGPU**: Intel UHD Graphics (Optimus dual-GPU laptop)
- **OS**: Windows 11
- **Skin**: `uosc 5.13.0` — **Glass Cinema Dark** (with 1-command theme switcher for **Nord Minimal** & **RTX Emerald**)

Built using the best ideas and verified components from:
- [Chinna95P/mpv-anime-build](https://github.com/Chinna95P/mpv-anime-build) — Glass `uosc` styling, OP/ED chapter regexes (EN/JP), Anime4K/ArtCNN pipeline & `skip_intro` + `subtitle-lines`
- [PopeyeURS/ulyssescaballes-mpv.config](https://github.com/PopeyeURS/ulyssescaballes-mpv.config) — `dp4a`-quantized `CuNNy` shaders (fast on RTX 3050 Ampere!)
- [noelsimbolon/mpv-config](https://github.com/noelsimbolon/mpv-config) — Clean scaling/debanding defaults & minimalist philosophy
- [Zabooby/mpv-config](https://github.com/Zabooby/mpv-config) — Lean `uosc 5.13.0`, structured `#!` right-click menus, `evafast` + `inputevent`, `afilter` + SOFA 3D audio, `memo`, `thumbfast`, `autoload`, `autodeint`

---

## Quick Install (Windows 11)

1. Download the latest **64-bit** (or `x86_64-v3` for your 13th Gen i5-13450HX) Windows build of mpv by **shinchiro**:
   <https://github.com/shinchiro/mpv-winbuild-cmake/releases>
2. Extract mpv to a folder like `C:\mpv\`.
3. Copy the entire `portable_config` folder from this repo into `C:\mpv\portable_config`.
4. **Important (Optimus Laptop GPU Pinning):**
   Open **Windows 11 Settings → System → Display → Graphics**, add `C:\mpv\mpv.exe`, click **Options**, and choose **High performance (NVIDIA GeForce RTX 3050 6GB Laptop GPU)**.
   *(Check in mpv with `Shift+I` — it should show `Vulkan` + `nvdec` on your RTX 3050.)*
5. *(Optional)* Run `C:\mpv\installer\mpv-install.bat` as Administrator to associate video files with mpv.

---

## What Happens Automatically (`scripts/smart_profiles.lua`)

| Content Type | Resolution | Active RTX 3050 Pipeline |
|---|---|---|
| **Anime** | SD (`< 576p`) | `AniSD ArtCNN` + `SSimDownscaler` + Deband |
| **Anime** | HD (`576p–899p`) | `Ani4Kv2 ArtCNN` + `SSimDownscaler` + Deband |
| **Anime** | FHD (`900p–1439p`) | `KrigBilateral` + `Anime4K Restore Soft M` + `SSimDS` + Deband |
| **Anime** | 4K (`≥ 1800p`) | `SSimDownscaler` + Light Deband |
| **Movies / TV** | SD (`< 576p`) | `NNEDI3 32` + `KrigBilateral` + `SSimDownscaler` |
| **Movies / TV** | HD / FHD (`576p–1439p`) | **`CuNNy 4x24 DS dp4a`** + `KrigBilateral` + `SSimDS` |
| **Movies / TV** | 4K (`≥ 1800p`) | `SSimSuperRes` + `SSimDownscaler` |
| **Any Video** | 8K (`> 2160p`) | **Hardware bypass** (zero shaders, protects 6 GB VRAM) |
| **HDR (PQ/HLG)** | Any | Auto `spline` tone-mapping + `hdr-compute-peak=yes` + `target-colorspace-hint=yes` |
| **Audio-Only** | — | Zero video shaders, embedded album cover |

> **Anime vs Movies/TV Detection:** Checks folder/filename keywords (`Anime`, `SubsPlease`, `Erai-raws`, `Judas`, `Movies`, `TV`, `REMUX`, etc.) AND track heuristics (**Japanese audio + ASS/SSA subtitles → Anime**). Live-action is always the safe fallback so faces/film grain are never over-smoothed.

---

## Key Hotkeys

| Key | Action |
|---|---|
| `Ctrl+E` (or sparkle button) | Open **Interactive Glass Control Panel** (modes, presets & live toggles) |
| `SPACE` (tap / hold) | Pause / **Hold for 2× fast-forward** (`evafast`) |
| `Right Click` | Open **uosc Glass Menu** (clean, high-contrast, every preset & toggle) |
| `Ctrl+A` / `Ctrl+N` / `Ctrl+M` | Smart Mode: **Auto** / Force **Anime** / Force **Cinema (Movies/TV)** |
| `Ctrl+P` | Toggle **Eco / Battery Saver** mode (zero shaders, cool & quiet on battery) |
| `K` | Show active mode, resolution, codec, HWDEC & shader chain |
| `Ctrl+1` … `Ctrl+5` | Anime presets (`Ani4Kv2`, `AniSD`, `A4K Restore`, `A4K Mode A`, `A4K Mode B`) |
| `Ctrl+6` … `Ctrl+0` | Cinema/Universal presets (`CuNNy 4x24`, `CuNNy 8x32 HQ`, `CuNNy Soft`, `FSRCNNX`, `NNEDI3`) |
| `C` | Clear all GLSL shaders |
| `Shift+G` | Toggle **Smooth-Motion** (`display-resample` + `interpolation`, great on 120–165 Hz!) |
| `D` / `Shift+D` | Toggle Deband / Auto-Deinterlace |
| `Ctrl+F` | Searchable subtitle dialogue list (`subtitle-lines`) |
| `Shift+T` | Cycle ASS subtitle override (`no` / `yes` / `force`) |
| `H` | Recently played history (`memo`) |
| `L` / `Shift+L` | A-B Loop / Toggle Loop File |
| `Enter` | Skip OP / ED / Intro / Recap when the glass prompt appears |
| `Shift+Up` / `Shift+Down` | Jump `+85s` / `-85s` (quick manual OP/ED skip) |
| `U` | Cycle HWDEC (`nvdec,auto-safe` → `auto-safe` → `no`) |
| `I` / `Shift+I` | Toggle playback & GPU stats |
| `1`–`8` / `Backspace` | Adjust contrast/brightness/gamma/saturation / Reset to reference |
| `Q` | Save position & quit |

---

## Swapping UI Skin Themes

Three built-in high-contrast Glass themes live in `portable_config\themes\`:
- `glass-cinema-dark` *(default — translucent slate + warm amber `#fb8c00`)*
- `nord-minimal` *(cool arctic slate blue-gray)*
- `rtx-emerald` *(charcoal glass + NVIDIA green `#76b900`)*

Switch from PowerShell inside `portable_config`:
```powershell
.\switch-theme.ps1 -Theme nord-minimal
```

---

## Custom Fonts (Subtitle & UI)

A curated ~1.8 MB font pack is bundled in `portable_config\fonts\`, with **`Netflix Sans`** as the default UI & SRT subtitle font. Live-switch anytime from **Control Panel (`Ctrl+E`) → Custom Fonts** or **Right-Click → Subtitles → Font / Miscellaneous → UI Font** — your choice automatically persists in `script-opts\custom-fonts.conf` across restarts!

| Font | Best For |
|---|---|
| `Netflix Sans` *(default — Light/Medium/Bold)* | Movies, TV shows & sleek UI |
| `Clear Sans` | Clean balanced subtitles & UI |
| `Futura PT Medium` | Geometric cinema look |
| `Roboto` | Minimal neutral readability |
| `MADE TOMMY` | Modern bold UI / subtitles |
| `Rosario` | Crisp anime fansub style |
| `Anime Ace 2.0 BB` *(Regular/Bold/Italic)* | Classic manga / anime lettering |
| `Hey Comic` | Playful anime subtitles |
| `JetBrains Mono` | Monospace UI / console / stats |

> **Use any font of your own:** Drop a `.ttf` or `.otf` into `portable_config\fonts\` and set `sub-font="..."` or `osd-font="..."` in `mpv.conf` (using the font's family name). Styled anime `.ass` subtitles keep their original typesetting unless you press `Shift+T`.

---

## Tuning Tips for Your Laptop

1. **Panel Refresh Rate (120–165 Hz):** If you want Smooth-Motion on by default, uncomment `display-fps-override=144` (use your exact Hz), `video-sync=display-resample`, and `interpolation=yes` in `mpv.conf`.
2. **HDR Peak Brightness:** If you know your laptop screen's peak nits (e.g. `300`, `400`, or `500`), uncomment `#target-peak=350` in `profiles.conf` under `[HDR]`.
3. **NVIDIA RTX Video Super Resolution (VSR):** Select **Video → Presets → NVIDIA RTX VSR (D3D11)** from the right-click menu after enabling RTX Video Super Resolution in the NVIDIA App / Control Panel.
4. **If Windows picks Intel UHD instead of RTX 3050:** Uncomment `#vulkan-device="NVIDIA GeForce RTX 3050 6GB Laptop GPU"` in `mpv.conf`.
5. **First-time Shader Compile:** The first time a shader runs (e.g. `Ani4Kv2` or `CuNNy`), there may be a 1–3 second pause while Vulkan compiles and caches it into `cache/shaders_cache/`. Every launch after that is instant!
