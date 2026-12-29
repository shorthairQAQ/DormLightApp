# DormLight iOS App (BLE)

A clean Mi Home / Yeelight-style native SwiftUI Bluetooth (BLE 5.0) controller for the **DormLight** ESP32-S3 WS2812B dorm smart sunrise wake-up light.

## Features
- Direct **CoreBluetooth BLE 5.0** control without disconnecting from Wi-Fi or 5G
- **Single unified global brightness bar** across all lighting modes
- Interactive warm-to-cool Kelvin touch pad (`2700K–6500K`), 2D rainbow color pad, L-shape dual-zone / flowing gradient, and 5 ambient effects
- **L-Shape Corner LED Blackout**: selectively turn off specific LED indices at the corner without cutting power to downstream LEDs
- Configurable sunrise wake-up alarm with silent automatic RTC clock sync and bedtime fade-out timer
- Automated unsigned `.ipa` build via GitHub Actions (`macos-15`) for Sideloadly
