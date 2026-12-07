# SciVision AI

SciVision AI is a Flutter scientific calculator with a Gemini-powered learning assistant.

## Features

- Scientific calculator with DEG/RAD/GRAD modes, memory, keyboard input, and calculation history.
- Scientific functions, constants, and a local expression engine.
- Gemini-powered step-by-step help for mathematics, physics, chemistry, and other school subjects.
- Attach a photo from the gallery or take a picture of a worksheet/question; Gemini can read the image and explain the solution.
- AI-generated numerical expressions can be loaded into the calculator for local evaluation.

## Gemini setup and key safety

1. The app asks for a Gemini API key when the AI feature is first used.
2. Enter a key supplied and managed by the project owner or an authorized adult responsible for the app.
3. The key is held in app memory for the current session only. It is not embedded in the APK or saved permanently.
4. Google lists a free tier for Gemini 3.5 Flash-Lite, subject to project eligibility and rate limits. Quotas and pricing can change, so the key owner should monitor usage. On the free tier, Google may use submitted content to improve its products; do not send private or sensitive information.

This build uses Google's Gemini Developer API with the `gemini-3.5-flash-lite` model for text and image question solving. Requests are sent directly from the app using the session key. This is a bring-your-own-key setup, not a shared-key service. For a public multi-user release, move the API call behind an authenticated backend and keep any shared key only on the server.

## Build the Android APK in GitHub

1. Open the [GitHub Actions page](https://github.com/pakilino/calculator/actions).
2. Select **Build SciVision AI Android APK** and choose **Run workflow**, or let a push to `main` trigger the workflow.
3. When the run completes successfully, open it and download the `scivision-ai-release-apk` artifact.

The workflow generates the Android platform project, installs Flutter dependencies, builds a release APK, and uploads it.

## Build locally

With Flutter installed:

```bash
flutter create --platforms=android --project-name scivision_ai --org com.edtechsolutions .
flutter pub get
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.
