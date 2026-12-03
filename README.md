<div align="center">

# 💬 RandomChat

**Chat instantly with random people who share your interests. No feeds, no followers, just conversation.**

[Features](#-features) • [Tech Stack](#-tech-stack) • [Preview](#-preview) • [Source Layout](#source-layout)

</div>

---

## ✨ Features

- **Interest-based matching** — choose your interest tags and get paired with online people who share them
- **Live presence and typing indicators** — see who is online right now and when they are typing, powered by heartbeat-based presence
- **Full chat experience** — text and voice messages, message editing (within one hour), delivery states, and retry-safe sending with idempotency
- **Chat mini-games** — play question games together, in English or Arabic, with no repeated questions until the pool runs out
- **Make it yours** — light and dark themes, accent colors, adjustable text size, and custom chat wallpapers
- **Streaks and daily bonus** — keep your daily streak alive and earn rewards
- **Friendly errors** — actionable messages with retry states instead of raw exception text

## 🛠 Tech Stack

- **Flutter / Dart** — cross-platform app
- **Firebase Authentication** — sign-in and account management
- **Cloud Firestore** — real-time messaging, presence, and matching, secured by Firestore security rules

## 📱 Preview

Screenshots and a short write-up: [RandomChat on Mostaql](https://mostaql.com/portfolio/3945695-randomchat-%D8%AA%D8%B7%D8%A8%D9%8A%D9%82-%D8%AF%D8%B1%D8%AF%D8%B4%D8%A9-%D9%81%D9%88%D8%B1%D9%8A%D8%A9-%D8%A8%D9%80-flutter-%D9%88firebase)

<p align="center">
  <img src="docs/screenshots/sign-in.svg" alt="Sign in" width="200">
  <img src="docs/screenshots/discover.svg" alt="Discover" width="200">
  <img src="docs/screenshots/profile.svg" alt="Profile" width="200">
  <img src="docs/screenshots/chat.svg" alt="Chat" width="200">
</p>

## Source layout

```text
lib/
  core/          App setup, providers, routing, theme, shared services, presence rules
  data/          Firestore repositories
  features/      Auth, chat, discover, and profile presentation code
  shared/        Reusable UI shared across features
  main.dart      Flutter entry point
```

Feature-specific screens and widgets stay together under `features/<feature>/presentation`; shared infrastructure and reusable UI live in `core` and `shared`.

## Presence behavior

- Online state is based on `lastActiveAt` being less than two minutes old.
- The app writes a heartbeat once a minute and marks the timestamp offline after the background grace period.
- Presence-dependent UI refreshes every 15 seconds so an idle user is not kept online indefinitely.
- Typing status is refreshed every four seconds while actively composing, cleared after three seconds of inactivity or when leaving the chat, and ignored after its eight-second timestamp expires.

## Appearance and request errors

The default appearance uses a warm ivory/gray base with a soft indigo accent; saved appearance presets apply their colors across the app, with mode-appropriate palettes for light and dark mode. Accent and text size remain customizable, and text-size preferences preserve device accessibility scaling. A selected chat wallpaper is copied to the app's local support directory; it is not uploaded and is not available in the web build.

Chat mini-games let users choose English or Arabic before selecting a game. Questions are randomly mixed from shared and language-specific prompts, with no repeats until that game's available prompts have been used.

Chat and Discover favor short labels, simple profile cards, and muted colors. Network and Firebase failures use actionable messages instead of raw exception text, with retry states for chat loading and message sending. Message retries keep a stable ID to prevent duplicates.

## Validation and capacity

Run `flutter analyze` and `flutter test` from the project root.

The matching query currently considers at most 100 online-user documents per lookup. This is an application-level candidate scan limit, not a limit on simultaneous online users. A reliable maximum concurrent-user figure requires a load test against an isolated Firebase Emulator or a dedicated Firebase test project; local unit tests do not establish production capacity.

As a rough workload baseline, heartbeats alone produce about `online users / 60` writes per second (1,000 online users is about 17 writes/second). Each text or voice message uses an idempotency transaction with one message-document read and, on first delivery, two document writes; retries under contention and stream fan-out add load. These figures are operation estimates, not a supported-user limit.
