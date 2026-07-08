# StegSecure - Hardened AES-256 Steganography Tool

StegSecure is a production-grade, cross-platform steganography application that allows you to securely hide secret text messages or arbitrary files inside the pixels of normal photographs. It combines **Hardened Cryptography** (PBKDF2-HMAC-SHA256 + AES-256-CBC + HMAC-SHA256) with **PRNG Pixel Scattering** and LSB steganography to achieve state-of-the-art "Security through Obscurity."

---

## 📱 The StegSecure Dashboard

![StegSecure Application Interface](assets/steg_secure_mockup.png)

> [!NOTE]  
> **How to update with original screenshots:**  
> When you launch the application on your physical device, emulator, or PC desktop, capture a screenshot, name it `steg_secure_mockup.png`, and overwrite the file in the `assets/` folder. It will instantly update across your GitHub repository!

---

## 🌟 Advanced Security & Feature Sets

StegSecure goes far beyond standard LSB injection by implementing industrial-grade cryptography and anti-steganalysis capabilities:

### 1. Hardened Cryptography (PBKDF2-HMAC-SHA256)
*   **The Problem:** Most steganography tools use a raw SHA-256 hash of the password as the AES key. Since SHA-256 is extremely fast to compute, it is highly vulnerable to brute-force dictionary attacks using modern GPUs.
*   **The StegSecure Solution:** StegSecure derives a 64-byte key using **PBKDF2-HMAC-SHA256** with **10,000 iterations** and a random 16-byte salt (stored inside the LSB payload). This makes brute-forcing password keys computationally infeasible.
    - **Key splitting:** The first 32 bytes (256 bits) are used as the AES-256 key, and the second 32 bytes are used as the HMAC-SHA256 key.

### 2. Authenticated Encryption (Encrypt-then-Mac)
*   **The Problem:** Standard AES-CBC mode is vulnerable to tampering, corruption crashes, and padding oracle attacks. If an adversary modifies a single bit of the stego image pixels, the ciphertext is corrupted, which can lead to app crashes during decryption.
*   **The StegSecure Solution:** We compute an **HMAC-SHA256 signature** over the salt, IV, and AES ciphertext. On extraction, the app verifies the signature using constant-time comparison *before* attempting decryption. Any tampering or wrong password immediately triggers a clean integrity exception, blocking oracle attacks.

### 3. PRNG Pixel Scattering (Anti-Steganalysis)
*   **The Problem:** Standard LSB steganography writes bits sequentially from pixel 0, 1, 2... onwards. This leaves a dense, highly localized cluster of noise at the top-left of the image. Standard steganalysis tools (like chi-square or RS steganalysis) can easily spot this sequential pattern.
*   **The StegSecure Solution:** We implement deterministic **PRNG Pixel Scattering**. We seed a Linear Congruential Generator (LCG) with a 32-bit integer derived from the password. The app then shuffles all pixel indices using a Fisher-Yates shuffle. Bits are injected only at these shuffled coordinates. The steganographic footprint is scattered uniformly across the entire image, rendering visual and statistical detection impossible.

```mermaid
graph TD
    A[Secret Text / File] --> B[Package Payload typemarker]
    B --> C[Derive 64-byte Key via PBKDF2]
    C --> D[AES-256-CBC Encryption]
    D --> E[Compute HMAC-SHA256 Signature]
    E --> F[Combine Salt + IV + HMAC + Ciphertext]
    F --> G[Generate Seeded Shuffled Pixel Coordinates]
    G --> H[Embed Bits into Shuffled Pixel LSBs]
    H --> I[Output: Lossless Stego PNG]
```

### 4. File Steganography
*   **The Specialty:** StegSecure supports hiding **any arbitrary binary file** (e.g. `.pdf`, `.zip`, `.txt`, `.png`) up to the cover image's capacity. 
*   **Packaging Format:** Before encrypting, the app packages the file data and its metadata into a compact binary block:
    ```text
    [1 byte typemarker=1] + [1 byte filename length] + [Filename (UTF-8)] + [1 byte MIME length] + [MIME (UTF-8)] + [Raw File Bytes]
    ```
    When extracted, the app identifies the typemarker, unpacks the metadata, and prompts the user to save the recovered file to disk (on PC) or share it (on mobile).

### 5. Interactive Bit-Plane Visualizer (Educational Cybersecurity Tool)
*   **The Specialty:** Features an interactive analysis tab. Users can select any image, isolate a color channel (Red, Green, Blue), and look at individual bit-planes from Bit 0 (LSB) up to Bit 7 (MSB).
*   **Visual Proof:** 
    - Isolating **Bit 7 (MSB)** highlights the actual high-contrast image outlines.
    - Isolating **Bit 0 (LSB)** displays uniform white noise.
    - Visualizing sequential stego-images shows a visible rectangular block of modified noise at the top-left, whereas scattered stego-images show completely uniform noise, proving the power of PRNG scattering.

---

## 🛠️ The Mathematics of LSB Steganography

Digital images are stored as grids of pixels, where each pixel has Red, Green, and Blue (RGB) intensity channels ranging from 0 to 255 (represented as an 8-bit byte).

In binary representation:
$$\text{255} = 11111111_2$$

If we modify the **Least Significant Bit (LSB)**—the last bit on the right—to represent our secret bit, the value becomes either:
$$\text{255} = 11111111_2 \quad \text{or} \quad \text{254} = 11111110_2$$

Because the difference in color intensity is only $0.4\%$, the human eye is physically unable to detect any visible distortion. By spreading our encrypted bits across the LSBs of the RGB channels, we achieve high-capacity covert storage.

---

## 📂 Project Architecture & Code Files

Below is the directory structure. Click on any file to inspect the source code directly:

*   [python_learning/](file:///c:/Users/aksha/Documents/Projects/steganography_tool/python_learning) - Step-by-step conceptual scripts:
    *   [step1_rgb.py](file:///c:/Users/aksha/Documents/Projects/steganography_tool/python_learning/step1_rgb.py): Reads and prints raw RGB channel intensities.
    *   [step2_binary.py](file:///c:/Users/aksha/Documents/Projects/steganography_tool/python_learning/step2_binary.py): Demonstrates binary conversions.
    *   [step3_lsb_inject.py](file:///c:/Users/aksha/Documents/Projects/steganography_tool/python_learning/step3_lsb_inject.py): Sequential LSB bit injection.
    *   [step4_lsb_extract.py](file:///c:/Users/aksha/Documents/Projects/steganography_tool/python_learning/step4_lsb_extract.py): Sequential LSB bit extraction.
    *   [step5_encrypt_hide.py](file:///c:/Users/aksha/Documents/Projects/steganography_tool/python_learning/step5_encrypt_hide.py): **[Updated]** Hardened PBKDF2 + Encrypt-then-Mac + LCG Scattering hiding script.
    *   [step5_decrypt_extract.py](file:///c:/Users/aksha/Documents/Projects/steganography_tool/python_learning/step5_decrypt_extract.py): **[Updated]** Hardened extraction and decryption script.
*   [steg_app/](file:///c:/Users/aksha/Documents/Projects/steganography_tool/steg_app) - Production Flutter application:
    *   [pubspec.yaml](file:///c:/Users/aksha/Documents/Projects/steganography_tool/steg_app/pubspec.yaml): Configures package dependencies (`image`, `image_picker`, `file_selector`, `encrypt`, `crypto`, `share_plus`, `google_fonts`).
    *   [main.dart](file:///c:/Users/aksha/Documents/Projects/steganography_tool/steg_app/lib/main.dart): Entry point. Builds dark theme system.
    *   [home_screen.dart](file:///c:/Users/aksha/Documents/Projects/steganography_tool/steg_app/lib/screens/home_screen.dart): **[Updated]** Responsive UI implementing the Hide tab (text/file), Extract tab, and Analyze tab (Bit-Plane visualizer).
    *   [steg_service.dart](file:///c:/Users/aksha/Documents/Projects/steganography_tool/steg_app/lib/services/steg_service.dart): **[Updated]** Core steganography engine containing key derivations, Encrypt-then-Mac pipelines, scattering algorithms, and bit isolation routines.
    *   [steg_service_test.dart](file:///c:/Users/aksha/Documents/Projects/steganography_tool/steg_app/test/steg_service_test.dart): **[Updated]** Unit test suite verifying sequential/scattered encryption, file steganography, and cross-compatibility with the Python scripts.
    *   [widget_test.dart](file:///c:/Users/aksha/Documents/Projects/steganography_tool/steg_app/test/widget_test.dart): Smoke test checking layout rendering.

---

## 🚀 Getting Started

### 1. Running the Python Concept Scripts

Install standard cryptographic and image processing libraries:
```bash
pip install Pillow cryptography
```

Navigate to [python_learning/](file:///c:/Users/aksha/Documents/Projects/steganography_tool/python_learning) and run the scripts in sequence:
```bash
cd python_learning

# 1. Generate cover image and print color intensities
python step1_rgb.py

# 2. Encrypt with PBKDF2 + AES + HMAC and hide using scattered LSB
python step5_encrypt_hide.py

# 3. Extract and decrypt
python step5_decrypt_extract.py
```

### 2. Running & Building the Flutter App

Ensure you have Flutter installed and configured. Navigate to [steg_app/](file:///c:/Users/aksha/Documents/Projects/steganography_tool/steg_app) and download dependencies:
```bash
cd steg_app
flutter pub get
```

Run the automated unit and widget test suite:
```bash
flutter test
```

Run static analysis check:
```bash
flutter analyze
```

#### Run in Debug Mode
Launch the application locally on your connected device/simulator:
```bash
flutter run
```
*   **On PC (Windows/macOS/Linux):** Launches as a sleek native desktop application. Hides mobile-only features (e.g. camera capture) and opens native desktop file selectors for saving.
*   **On Mobile (Android/iOS):** Launches as a mobile application. Supports Camera capture and utilizes the native share sheet overlay.

#### Build Production Release Packages
You can build verified optimized production release bundles for all supported platforms:

1.  **Windows Desktop (x64 Native Executable)**
    ```bash
    flutter build windows
    ```
    *   **Output Path:** `steg_app/build/windows/x64/runner/Release/`
    *   **Main Executable:** `steg_app.exe`
    *   *Note: Ship the entire folder contents (which include `flutter_windows.dll` and necessary plugin DLLs) to run on another Windows machine.*

2.  **Android (Release APK)**
    ```bash
    flutter build apk --release
    ```
    *   **Output Path:** `steg_app/build/app/outputs/flutter-apk/`
    *   **Artifact:** `app-release.apk` (approx. 55MB)
    *   *Note: Installs directly on any Android 5.0+ device.*

3.  **Web App (HTML/JS Production Package)**
    ```bash
    flutter build web --release
    ```
    *   **Output Path:** `steg_app/build/web/`
    *   *Note: Host the contents of this folder on any web hosting provider (GitHub Pages, Vercel, Firebase Hosting, Netlify) to deploy StegSecure online.*

4.  **iOS App (On macOS only)**
    ```bash
    flutter build ipa
    ```
    *   *Note: Requires macOS and Xcode. Generates the IPA package for the Apple App Store / TestFlight distribution.*

