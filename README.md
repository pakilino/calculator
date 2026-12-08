# SciVision AI

SciVision AI is a Flutter scientific calculator with a Gemini-powered learning assistant.

## Features

- Scientific calculator with DEG/RAD/GRAD modes, memory, keyboard input, and calculation history.
- Scientific functions, constants, and a local expression engine.
- Gemini-powered step-by-step help for mathematics, physics, chemistry, and other school subjects.
- Attach a photo from the gallery or take a picture of a worksheet/question; Gemini can read the image and explain the solution.
- AI-generated numerical expressions can be loaded into the calculator for local evaluation.

## Gemini setup and key safety

The Flutter app does not contain a Gemini API key and does not ask users to enter one. AI requests go to a server-side Vercel Function, which reads the private `GEMINI_API_KEY` environment variable and calls Google's Gemini Developer API.

### Server configuration

1. Open the Vercel project named `calculator-gemini-proxy`.
2. In **Settings → Environment Variables**, add `GEMINI_API_KEY` as a **Sensitive** variable for Production (and Preview if used).
3. Have the project owner or an authorized adult manage the key and monitor the Google AI usage limits.
4. Redeploy the Vercel project after adding or changing the secret.

Never put the Gemini key in Flutter source, GitHub files, APK build arguments, or a public issue. The server proxy includes basic request-size checks and best-effort per-instance rate limiting; before a wide public release, add durable rate limiting and abuse monitoring. A public proxy protects the key from APK extraction, but does not by itself prevent someone from sending requests to the public endpoint.

The backend is in `api/gemini.js`; its Vercel deployment is separate from the Flutter Android build. The current proxy deployment is:
https://calculator-gemini-proxy-twesigomweedson-9232.vercel.app

The AI model selector offers `gemini-3.1-flash-lite` and `gemini-3.5-flash` for text and image question solving. Auto mode tries Gemini 3.1 Flash-Lite first, then Gemini 3.5 Flash. Gemini 3.8 has been removed. Google model availability, quotas, and pricing can change. On eligible free tiers, submitted content may be used to improve Google's products; do not send private or sensitive information.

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
