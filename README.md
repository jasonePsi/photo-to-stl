# ScanToCAD

iOS app that scans small physical objects with the iPhone Pro's LiDAR + cameras and exports:

- A **3D model** as `.stl` (for 3D printing or CAD import).
- A **technical drawing** as `.pdf` with top / front / side orthographic views and bounding-box dimensions.

Built with Apple's on-device **Object Capture** (`ObjectCaptureSession` + `PhotogrammetrySession`, iOS 17+).

---

## Requirements

- **iPhone** with LiDAR: iPhone 12 Pro / 13 Pro / 14 Pro / 15 Pro / 16 Pro (any variant, including Max).
- **iOS 17.0** or later on the phone.
- **Mac** with Xcode 15 or later (Xcode is macOS-only).
- Apple ID (free tier is enough for installing on your own device).

---

## First-time setup on the Mac

Move the entire `ScanToCAD/` folder from Windows to your Mac (AirDrop, iCloud Drive, USB, or a git repo).

```bash
# Install XcodeGen once
brew install xcodegen

# Inside the ScanToCAD folder:
cd ScanToCAD
xcodegen generate       # creates ScanToCAD.xcodeproj from project.yml
open ScanToCAD.xcodeproj
```

In Xcode:
1. Select the `ScanToCAD` target → **Signing & Capabilities**.
2. Team: pick your personal Apple ID team.
3. Bundle Identifier: change `com.yourname.ScanToCAD` to something unique under your team.
4. Connect your iPhone, select it as the run destination.
5. Press **⌘R**.

---

## Using the app

1. Tap the **+** button.
2. Place the object on a flat, well-lit surface with contrasting background.
3. Follow the on-screen prompts from Apple's capture UI:
   - Adjust the bounding box around the object.
   - Walk slowly around, keeping the reticle on the object.
   - Flip the object and do a second pass for a fully closed mesh.
4. Tap **Finish** when you have 20+ images per pass.
5. Wait for on-device reconstruction (1–5 min for small objects).
6. Name and save the scan.
7. From the scan's detail screen, tap **Export STL** or **Export PDF** → share via AirDrop / Files / email.

---

## Project layout

```
ScanToCAD/
├── project.yml                    # XcodeGen project definition
├── README.md
└── ScanToCAD/
    ├── ScanToCADApp.swift         # @main
    ├── ContentView.swift          # Scans list + new-scan button
    ├── ScanDetailView.swift       # Preview + export buttons
    ├── Info.plist
    ├── ScanToCAD.entitlements
    ├── Model/
    │   └── Scan.swift             # Scan record + on-disk library
    ├── Scanning/
    │   ├── CaptureFlowView.swift  # Scan → reconstruct → save UX
    │   └── CaptureCoordinator.swift  # ObjectCaptureSession + PhotogrammetrySession
    └── Export/
        ├── STLExporter.swift         # Hand-rolled binary STL writer (robust)
        ├── OrthographicRenderer.swift # SceneKit orthographic snapshots × 3
        └── TechnicalDrawingPDF.swift  # A4 landscape PDF w/ title block & dims
```

---

## Known limits (v1)

| Limit | Reason |
|---|---|
| Only bounding-box dimensions in the PDF | True per-feature dimensioning requires feature recognition (not in v1). |
| Reflective, transparent, or very dark objects fail | Inherent to photogrammetry. |
| Objects smaller than ~3 cm give poor results | Camera focus + parallax limits. |
| On-device reconstruction uses `.reduced` detail | `.medium` / `.full` require a Mac. |
| STL meshes may not be watertight | Run through Bambu Studio / PrusaSlicer / Meshmixer auto-repair before printing. |

---

## Troubleshooting

**"This iPhone doesn't support on-device Object Capture"**  
You need a LiDAR-equipped iPhone Pro running iOS 17+. Check Settings → General → About.

**Reconstruction takes forever or fails**  
Memory pressure. Close other apps. Try scanning in two short passes rather than one long one.

**STL looks hollow / has holes**  
Photogrammetry misses under-sides. Flip the object mid-scan so the algorithm sees every surface, or run a repair pass in Bambu Studio / Meshmixer.

**Dimensions in the PDF look wrong**  
Object Capture auto-scales using LiDAR depth, but if you scanned without enough LiDAR hints (e.g., a tiny object filling the frame at < 10 cm distance) the scale can drift. Back up to ~30 cm viewing distance and retry.

---

## License

Personal use. Feel free to modify.
