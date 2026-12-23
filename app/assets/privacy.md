# RoboRef Privacy Policy

**Last Updated:** December 2026

RoboRef ("we", "our", or "the app") is an independent, offline-first match anomaly log and referee companion designed for Head Referees and tournament staff at robotics competitions. We believe your data belongs to you, and we design our software with privacy, minimal data collection, and local-first principles.

---

### 1. Offline-First by Design
* **Local Storage:** RoboRef operates offline-first. All competition data—including match schedules, team incident notes, anomaly logs, referee entries, and optional incident photos—is stored locally on your device in a local database.
* **No Account Required:** You do not need to register, create an account, or log in with an email address or password to use RoboRef.
* **No Cloud Transmission in Offline Mode:** If you do not explicitly enable event synchronization, your notes, incident logs, and attached photos never leave your physical device.

---

### 2. Data Synchronization & Incident Photos (When Enabled)
RoboRef offers optional multi-device peer synchronization to allow tournament referees to coordinate incident notes and attached photos during an active event:

* **Local Venue LAN Mode (`roboref.local`):**  
  When connected to a tournament's local field server (such as a venue Raspberry Pi), data and photos synchronize entirely within the local venue network. No event data, notes, or photos transit over the public internet.
* **Cloud Sync Mode (`roboref.app`):**  
  When cloud synchronization is selected, event anomaly logs, field notes, compressed incident photos, and a locally generated random device identifier (used solely to coordinate sync participants and note attribution) are transmitted using industry-standard TLS encryption (HTTPS) and stored in secured cloud database and object storage instances.
* **Photo Compression & Metadata Stripping:**  
  Before an attached photo is stored or synchronized, RoboRef downscales and compresses it into a low-resolution JPEG and strips embedded EXIF metadata (this removes GPS location and camera details from the photo).
* **Access Isolation:** Data and photos synchronized for a specific event are segregated by event code and share session tokens; only participants actively joined to that event share session can upload, view, or receive that session's notes and photos.

---

### 3. What We Do NOT Collect & Device Permissions
* **No Personal Identifiable Information (PII):** We do not collect names, email addresses, phone numbers, or physical addresses. An optional referee display name or initials can be entered strictly for attribution on the field; this name is stored locally and shared only with referees on the same event sync session.
* **No Advertising or Tracking:** RoboRef contains zero third-party advertising SDKs, ad trackers, telemetry beacons, or commercial data brokers.
* **Minimal, Optional Device Permissions:** RoboRef does **not** access your location, microphone, contacts, or SMS. Standard network access (`INTERNET`) is used to fetch public match schedules and provide optional peer synchronization; **Local Network** access is requested only if you choose to connect to a tournament venue's local sync server. **Camera** and **Photo Library** access are strictly optional and requested only when you choose to take or attach a photo to an incident note; RoboRef accesses only the specific photos you capture or select.

---

### 4. Data Retention & Deletion
* **On Your Device:** You retain complete control over your local data. You can delete individual incident entries or attached photos, clear entire event workspaces, or erase all stored data at any time by clearing the app's storage or uninstalling the application.
* **On Sync Servers (Notes & Photos):** Synced event records and photos on RoboRef cloud servers or local venue servers are temporary operational logs created to facilitate the tournament. Uploaded photos are **automatically purged from sync servers after 60 days** and are also **immediately deleted from the server** when the last participant leaves a share session (or if a referee removes the photo or note). Local copies already downloaded to a referee's device remain stored offline until deleted by that user.

---

### 5. Third-Party Services & Public APIs
* **Competition APIs:** When importing tournament schedules and team lists, RoboRef queries public competition endpoints (such as RobotEvents / VEX Events APIs) to populate match and team numbers. These requests do not transmit personal user data.
* **Infrastructure Providers:** Cloud synchronization and temporary photo storage are hosted on secure RoboRef cloud infrastructure, adhering to rigorous data security and encryption-at-rest standards.

---

### 6. Children’s Privacy
RoboRef is designed as an operational tool for tournament Head Referees, Event Partners, and adult competition staff (intended for users aged 13 and older). We do not knowingly collect or solicit personal information from children under the age of 13. Referees using incident photo attachments are encouraged to photograph robot mechanisms, field elements, and game state rather than personally identifiable images of students whenever possible.

---

### 7. Trademark Disclaimer
RoboRef is an independent tool and is not affiliated with, sponsored by, or endorsed by VEX Robotics, Inc. or the Global Robotics & Science Foundation. VEX is a registered trademark of Innovation First International, Inc.

---

### 8. Contact & Inquiries
If you have questions, concerns, or requests regarding this Privacy Policy or your data, please contact the developer via email at:  
[dev@roboref.app](mailto:dev@roboref.app)
