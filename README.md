# EarDesk — Universal Earphone Companion for macOS

A native macOS standalone app built with **SwiftUI, AppKit, IOBluetooth, CoreBluetooth, CoreAudio, and AVFoundation**, inspired by Apple's macOS System Settings and AirPods Control Center design signature.

EarDesk inspects and controls your Bluetooth earphones right from your MacBook — showing every supported feature (Active Noise Cancellation, Transparency Mode, Adaptive Audio, ANC Depth, Equalizer/DeepX presets, Low Latency / Game Mode, Spatial / 3D Audio, In-Ear Detection, Multipoint, IP rating, Codecs, and Touch Controls) in a native macOS window and Menu Bar popover.

## Supported Brands & Live Protocol Drivers

EarDesk combines **live Bluetooth hardware probing** (Classic SDP service UUIDs, BLE GATT characteristics, IOKit battery telemetry, and CoreAudio output streams) with **dedicated vendor protocol drivers** and a **30+ model built-in database**:

| Brand Ecosystem | Transport & Driver | Highlighted Features |
| :--- | :--- | :--- |
| **iQOO & vivo** (`iQOO TWS 1e`, `TWS 1`, `TWS 2`, `TWS Air`, `vivo TWS 3e/3/4`) | Classic RFCOMM GAIA (`00000837-d102-11e1-9b23-00025b00a5a5`, Vendor `0x001B`) + BLE | ANC / Off / Transparency, ANC Depth, L/R/Case Battery, DeepX 3.0 EQ, Monster Sound Game Mode (88ms), 3D Panoramic Audio, In-Ear Detection |
| **OnePlus, OPPO & realme** (`OnePlus Nord Buds 2`, `Buds 3`, `Pro 3`, `OPPO Enco`, `realme Buds Air`) | BLE GATT OPOv1 (`0000079A-D102-11E1-9B23-00025B00A5A5`) + RFCOMM | ANC / Off / Transparency, Battery, Sound Master EQ (BassWave, Serenade, Bold), Game Mode |
| **Apple & Beats** (`AirPods Pro`, `AirPods 4 ANC`, `AirPods Max`, `Beats Studio Pro`) | CoreAudio + IOKit System Battery | Live L/R/Case battery, Spatial Audio, Volume & Balance, macOS Audio Output routing |
| **Nothing & CMF** (`Nothing Ear`, `Ear (a)`, `CMF Buds Pro 2`) | Classic RFCOMM (`aeac4a03-dff5-498f-843a-34487cf133eb`) | ANC / Transparency / Adaptive, EQ Presets, Low Lag Mode |
| **Sony** (`WH-1000XM5/XM4`, `WF-1000XM5/XM4`, `LinkBuds`) | Classic RFCOMM MDR (`96cc203e-5068-46ad-b32d-e316f5e069ba`) | Noise Canceling / Ambient Sound, Battery, Clear Bass / EQ |
| **Samsung** (`Galaxy Buds2 / Buds3 Pro`) | Classic RFCOMM (`2e73a4ad-332d-41fc-90e2-16bef06523f2`) | ANC / Ambient, EQ, Gaming Mode, Battery |
| **Anker Soundcore** (`Liberty 4 / 4 NC`, `Space Q45`, `Life Q30`) | Classic RFCOMM / BLE (`011cf5da-0000-1000-8000-00805f9b34fb`) | ANC / Transparency / Normal, Soundcore EQ |
| **Bose, Sennheiser, JBL, HUAWEI, Xiaomi & Any Generic Bluetooth Earphone** | SDP / BLE BAS (`0x180F`) / CoreAudio | Works with *any* Bluetooth earphone + customizable capability profiles |

## Key Features

- **Native Apple macOS Experience**: Translucent `NavigationSplitView` sidebar, Control Center-inspired Menu Bar popover (`MenuBarExtra`), circular battery progress rings, animated Noise Control capsule, and full Light/Dark Mode support.
- **Complete Feature Capabilities Matrix**: Instantly see what your earphone supports (`Live Control`, `Supported`, `macOS Audio`, or `Not Supported`) across Noise Control, Audio & Acoustics, Smart Features, and Connectivity.
- **Live CoreAudio Integration**: Adjust volume, mute, L/R stereo balance, switch default Mac output, and view real-time sample rate & channels.
- **Find My Earphones**: Directional stereo chime generator (`AVAudioEngine`) targeting Left Bud, Right Bud, or Both.
- **Hardware & Protocol Inspector**: View discovered Classic SDP UUIDs, BLE GATT services, Bluetooth RSSI signal strength, and live TX/RX hex protocol packets.
- **Catalog Preview & Custom Profiles**: Browse and preview any supported earphone model, or customize/add profiles for unlisted earphones (saved in `~/Library/Application Support/EarDesk/custom_profiles.json`).

## Building & Running the Standalone App

```bash
# Build the standalone EarDesk.app bundle (includes custom AppIcon.icns & local ad-hoc signature)
./Scripts/build_app.sh

# Launch the standalone app
open dist/EarDesk.app

# Optional: Install into /Applications
cp -R dist/EarDesk.app /Applications/
```

## Running Unit Tests

```bash
SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --disable-xctest
```

> **Note:** `./Scripts/build_app.sh` automatically selects `MacOSX26.5.sdk` when Xcode.app isn't installed, so building the standalone `.app` requires no flags.

## Requirements

- macOS 14.0 (Sonoma) or later (Apple Silicon or Intel)
- Swift 5.10+ / Xcode Command Line Tools
- Grant **Bluetooth** permission when macOS prompts on first launch (`System Settings → Privacy & Security → Bluetooth`).
