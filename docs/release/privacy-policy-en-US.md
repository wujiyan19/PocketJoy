# PocketJoy Privacy Policy

Last updated: December 25, 2026
Effective date: Upon public release

PocketJoy (Bundle Name: `com.littlegames.collection`) is maintained by the **PocketJoy open-source project maintainers**. Public feedback and privacy inquiries: https://github.com/wujiyan19/PocketJoy/issues . Before submitting any formal commercial or app-store build, replace maintainer details with the verified legal entity name and public contact email.

This policy covers the HarmonyOS phone and tablet edition of PocketJoy featuring **60 single-player games (65 playable modes)**, including offline computer opponents for Chinese Chess and Chess. Please review how local data and system continuation are handled before using the app.

## 1. Information We Process

1. **Local records, saves, favorites, and preferences.** The app stores high scores, cumulative play time, played and recent history, recent 60-day local play dates (used for daily streaks and offline achievements), bookmarked favorites, unfinished local saves (for all 59 savable games except instant Reaction), and user settings (theme, sound, haptics, difficulty, and daily recommendations) on-device using HarmonyOS `Preferences`. There is no account system, cloud sync, or developer-operated game server; none of this data is uploaded.
2. **System continuation data.** When you explicitly initiate HarmonyOS cross-device continuation, the app provides the current page, game identifier, and resumable round snapshot to the operating system so you can continue on a nearby device signed in to the same HUAWEI ID. System-level transfer and account handling are governed by Huawei's system terms. PocketJoy does not read your HUAWEI ID profile or keep a developer cloud backup.
3. **Diagnostic information.** The app may write local error logs without gameplay content to help diagnose device issues. No advertising, analytics, payment, or third-party crash-reporting SDK is integrated, and no logs are transmitted to maintainers.

No registration or sign-in is required. The app offers no LAN or online multiplayer, does not read local IP addresses, and does not request contacts, photos, camera, microphone, or precise location permissions. If future features change how data is processed, this policy will be updated before those features ship.

## 2. Device Permissions

| Permission | Purpose | Impact if Disabled |
| --- | --- | --- |
| Vibration (`VIBRATE`) | Tactile feedback for supported controls and round completion; toggleable in Settings | Haptics stop; all gameplay rules remain unaffected |

This single-player release does not request `INTERNET` or `GET_NETWORK_INFO`. Cross-device continuation is handled solely by HarmonyOS system capabilities when initiated by the user.

## 3. Storage, Sharing, and Deletion

Local records, saves, favorites, and settings stay on your device until you clear them, wipe app data, or uninstall the app.

- **Clear Play Data** (Profile -> Settings -> Clear Play Data): removes high scores, play time, played and recent history, recent 60-day play dates, and all unfinished local saves; **preserves favorites and preferences**.
- **Reset Settings**: restores default preferences only, preserving scores, favorites, and saves.
- **Unfavorite**: tap the star icon on any game card to remove it from Favorites at any time.

Operating-system backup, migration, or device-sync behavior is controlled by your system settings, not by PocketJoy. We do not sell or share gameplay data with servers, advertisers, or analytics providers.

## 4. Security and Minors

Data collection is minimized by design, and all local data resides inside the operating system's isolated application sandbox.

PocketJoy includes no payments, social chat, or user accounts. Minors should use the app under guardian guidance and manage screen time responsibly. If future updates trigger additional minor-protection or real-name requirements, those safeguards will be completed before the features are enabled.

## 5. Your Choices and Contact

You can play all offline content without enabling system continuation, turn off haptics, remove favorites, clear play data, reset preferences, or remove app data via system settings. For questions regarding this policy or local data behavior, please open an issue at https://github.com/wujiyan19/PocketJoy/issues .
