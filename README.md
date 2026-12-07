# Calculator Flutter app

A Flutter conversion of the supplied calculator design. It includes a dark interface, orange operation keys, decimal input, clear and delete controls, and the four basic arithmetic operations.

## Build an Android APK in GitHub

1. Open the **Actions** tab in this repository.
2. Select **Build Android APK**.
3. Choose **Run workflow**.
4. When the run completes successfully, open it and download the `calculator-release-apk` artifact.

The workflow creates the Android platform project, installs Flutter dependencies, builds a release APK, and uploads the APK as a downloadable artifact. Android Studio is not required on your computer.

## Build locally

With Flutter installed:

```bash
flutter create --platforms=android --project-name calculator_app --org com.example .
flutter pub get
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.
