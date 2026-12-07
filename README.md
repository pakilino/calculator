# SciVision AI

SciVision AI is a Flutter scientific calculator with an OpenAI-powered learning assistant.

## Features

- Scientific calculator with DEG/RAD/GRAD modes, memory, keyboard input, and calculation history.
- Scientific functions, constants, and a local expression engine.
- ChatGPT-powered step-by-step help for mathematics, physics, chemistry, and other school subjects.
- Attach a photo from the gallery or take a picture of a worksheet/question; the AI can read the image and explain the solution.
- AI-generated numerical expressions can be loaded into the calculator for local evaluation.

## OpenAI setup and key safety

1. Open SciVision AI and tap the key icon.
2. Enter an OpenAI API key supplied by the app owner or an authorized adult responsible for the project.
3. The key is held in app memory for the current session only. It is not embedded in the APK or saved permanently.
4. OpenAI API usage may incur charges. The API key owner should set appropriate usage limits and monitor usage.

This build uses the OpenAI Responses API and the `gpt-4.1-mini` model for text and image question solving. The app sends requests directly to OpenAI using the key entered on that device. This is a bring-your-own-key setup, not a shared-key service. For a public multi-user release, move the API call behind an authenticated backend and keep the shared key only on the server.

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
