# iOS App Store Connect — App Privacy Configuration

This document is the source of truth for **App Store Connect → App Privacy** nutrition label responses for **RoboRef** on iOS, aligned 1-to-1 with [`Runner/PrivacyInfo.xcprivacy`](Runner/PrivacyInfo.xcprivacy) and [`app/assets/privacy.md`](../assets/privacy.md) for **App Store Review Guideline 5.1.1** compliance.

> **Important:** Do **not** select **"No, we do not collect data from this app"** in App Store Connect. Under Apple's App Privacy definitions, *"collect"* includes any data transmitted off-device to a server—even when the feature is optional, temporary, and non-PII. When a user enables **Cloud Sync** (`roboref.app`), RoboRef transmits sync payloads off-device, so App Store Connect must declare the collected data types below.

---

## 1. Privacy Policy URL

- **Privacy Policy URL:** `https://roboref.app/privacy`
- **Source of Truth:** `app/assets/privacy.md` (rendered at `/privacy` by the Cloudflare Worker in `worker/privacy.ts` and displayed in-app via `PrivacyPolicyScreen`).

---

## 2. Top-Level App Store Connect Answer

- **Do you or your third-party partners collect data from this app?**
  - **Yes, we collect data from this app**

---

## 3. Data Types Collected (Exact App Store Connect Selections)

Select **only** the following three data types in App Store Connect. Leave all other categories (Location, Financial Info, Health & Fitness, Sensitive Info, Contacts, Browsing History, Search History, Usage Data, Diagnostics, etc.) **unchecked**.

| App Store Connect Category | Data Type | `PrivacyInfo.xcprivacy` Key | Purpose | Linked to User? | Used for Tracking? | RoboRef Cloud Sync Payload |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Identifiers** | **Device ID** | `NSPrivacyCollectedDataTypeDeviceID` | **App Functionality** | **No** (`false`) | **No** (`false`) | Locally generated random UUIDv4 (`deviceId` / `adminDeviceId` / `targetDeviceId`) sent to `/api/sync/*`, `/api/share/*`, and `/api/photos/*` to coordinate session participants and note authorship. |
| **User Content** | **Other User Content** | `NSPrivacyCollectedDataTypeOtherUserContent` | **App Functionality** | **No** (`false`) | **No** (`false`) | Incident notes (`notes`, `ruleCodes`, `severity`, `editHistory`, `teamNumber`, `matchId`) and optional free-text referee display label/initials (`refereeName`, default `"Head Referee"`) sent to `/api/sync/push` and `/api/share/*`. |
| **User Content** | **Photos or Videos** | `NSPrivacyCollectedDataTypePhotosorVideos` | **App Functionality** | **No** (`false`) | **No** (`false`) | Compressed, EXIF-stripped incident photo JPEGs uploaded to `/api/photos/upload` when attached to a synced note. |

### Exact Questionnaire Steps for Each Selected Data Type

For **each** of the three data types above (**Device ID**, **Other User Content**, and **Photos or Videos**):

1. **How will this data be used?**
   - Check **App Functionality** only.
   - Leave *Third-Party Advertising*, *Developer's Advertising or Marketing*, *Analytics*, *Product Personalization*, and *Other Purposes* **unchecked**.
2. **Is this data linked to the user's identity?**
   - Select **No, [data type] collected from this app is not linked to the user's identity**.
3. **Do you or your third-party partners use this data for tracking purposes?**
   - Select **No, we do not use [data type] for tracking purposes**.

### Resulting App Store Nutrition Label

On the App Store product page, this produces a single section:

- **Data Not Linked to You**
  - **User Content:** Photos or Videos, Other User Content
  - **Identifiers:** Device ID

---

## 4. Classification & Compliance Rationale

### Why "Data Not Linked to You" (`NSPrivacyCollectedDataTypeLinked = false`)
- **No Accounts or Login:** RoboRef requires no registration, email address, phone number, or user account.
- **Random, Ephemeral Identifier:** `deviceId` is a random UUIDv4 generated on-device in `SharedPreferences` (not IDFA, IDFV, or a hardware serial) and is wiped when app storage is cleared or the app is uninstalled.
- **Temporary Event-Scoped Storage:** Cloud Sync data is segregated by event SKU and share session token. Uploaded photos are automatically purged after 60 days and immediately deleted when the last participant leaves a share session or removes the note/photo.

### Why "Not Used for Tracking" (`NSPrivacyCollectedDataTypeTracking = false`)
- `NSPrivacyTracking` is `false` and `NSPrivacyTrackingDomains` is empty in `PrivacyInfo.xcprivacy`.
- RoboRef contains zero advertising SDKs, analytics trackers, or data-broker integrations and never links data with third-party apps or websites. No App Tracking Transparency (ATT) prompt is required.

### Classification of Optional `refereeName`
- `refereeName` is an optional free-text display label or initials (defaulting to `"Head Referee"`) entered solely for on-field attribution among referees in the same share session. Because RoboRef does not collect personal contact information or real names for accounts, it is classified under **User Content → Other User Content** (`NSPrivacyCollectedDataTypeOtherUserContent`).
- If Apple App Review ever specifically requests declaring `refereeName` under **Contact Info → Name**, enable **Contact Info → Name** (App Functionality, Not Linked, Not Tracking) in App Store Connect and add a matching `NSPrivacyCollectedDataTypeName` entry to `app/ios/Runner/PrivacyInfo.xcprivacy` so both declarations remain identical.

### Data Not Transmitted to RoboRef Servers
- **Offline Mode:** Notes, logs, and photos never leave the device.
- **Local Venue LAN Mode (`roboref.local`):** Data syncs exclusively over the local venue network and does not transit over the public internet.
- **Public Competition APIs (VEX Events / RobotEvents):** Queries fetch public tournament schedules and team lists without sending user or device data.

---

## 5. Companion iOS Privacy & Permission Declarations

These declarations in the iOS bundle support the same privacy posture:

- **Required Reason APIs (`Runner/PrivacyInfo.xcprivacy`):**
  - `NSPrivacyAccessedAPICategoryUserDefaults` — `CA92.1` (app-local preferences via `shared_preferences`)
  - `NSPrivacyAccessedAPICategoryFileTimestamp` — `C617.1` (app-container file timestamps for Drift/SQLite and local photo storage)
- **Permission Usage Descriptions (`Runner/Info.plist`):**
  - `NSCameraUsageDescription` — optional incident photo capture
  - `NSPhotoLibraryUsageDescription` — optional incident photo attachment
  - `NSLocalNetworkUsageDescription` — optional connection to a venue local sync server (`roboref.local`)
- **Export Compliance (`Runner/Info.plist`):**
  - `ITSAppUsesNonExemptEncryption` = `false` (standard HTTPS/TLS only)

---

## 6. Maintenance Checklist

Whenever Cloud Sync payloads or third-party SDKs change:

1. Update `NSPrivacyCollectedDataTypes` in `app/ios/Runner/PrivacyInfo.xcprivacy`.
2. Update Section 3 of this document (`app/ios/APP_STORE_PRIVACY.md`).
3. Update `app/assets/privacy.md` if user-facing privacy disclosures change.
4. Update the published **App Privacy** answers in App Store Connect before submitting the next iOS build.
5. Run `flutter test test/suites/privacy_policy_suite.dart` in `app/` to verify manifest and documentation alignment.
