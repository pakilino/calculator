# SciVision AI

SciVision AI replaces the previous basic calculator app in this repository. The Android app packages the supplied single-file web application inside a Flutter WebView.

## Included features

- Scientific calculator with DEG/RAD/GRAD modes, memory, keyboard input, and calculation history.
- Equation solver with worked steps for supported linear, quadratic, and numerical equations.
- Math image upload, drag-and-drop/paste, handwriting pad, sample equations, and OCR through Tesseract.js.
- Gemini AI question answering for typed questions and scanned images across maths, science, and other learning subjects. A user-supplied API key is stored locally on the device; it is not bundled in the APK.
- Interactive function plotter and scientific constants library.

## Notes

- An internet connection is needed to load Tesseract.js from its CDN and to use the optional Gemini service.
- Image upload, handwriting input, sample equations, calculator, graph plotter, and constants are packaged with the app.
- The HTML source uses browser camera access, which requires a secure browser context and camera permission handling. Camera capture may not be available in the packaged local-WebView build; use image upload or the drawing pad if the camera cannot start.
- Gemini is optional. No API key is bundled in the app.

## Build the Android APK in GitHub

1. Open the [Actions tab](https://github.com/pakilino/calculator/actions).
2. Select **Build Android APK** and choose **Run workflow**.
3. When the run completes successfully, open it and download the `scivision-ai-release-apk` artifact.

The workflow generates the Android platform project, installs Flutter dependencies, builds a release APK, and uploads it. Android Studio is not required on your computer.

## Build locally

With Flutter installed:

```bash
flutter create --platforms=android --project-name scivision_ai --org com.edtechsolutions .
flutter pub get
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

## AI setup

Choose **Gemini Vision AI** in the AI Scan & Solve tab, enter a Gemini API key obtained from Google AI Studio, and save it on the device. The general question solver and AI image solver use that key. The built-in local mode provides OCR and the supported local maths solver; it does not answer arbitrary school-subject questions offline.
