# Firebase Auth + Firestore Setup Guide (RaceBall)

RaceBall uses **Firebase Authentication (Email/Password)** and **Cloud Firestore** via REST APIs so the exact same code works on **Windows Desktop** and **Android** with zero extra native SDK plugins.

---

## 1. Create a Firebase Project
1. Go to [Firebase Console](https://console.firebase.google.com/) and click **Add Project** (e.g., `raceball-game`).
2. Add a **Web App** (`</>` icon) inside **Project Settings → General**.
3. Copy your public Web App values (`projectId`, `apiKey`, `authDomain`, `appId`) into [`firebase_config.json`](firebase_config.json):
   ```json
   {
     "configured": true,
     "project_id": "your-project-id",
     "api_key": "YOUR_WEB_API_KEY",
     "auth_domain": "your-project-id.firebaseapp.com",
     "app_id": "1:123456789:web:abcdef"
   }
   ```
   > Note: Firebase Web App config values are public client identifiers — security is enforced server-side by `firestore.rules`.

---

## 2. Enable Authentication
1. Open **Build → Authentication → Sign-in method**.
2. Enable **Email/Password**.

---

## 3. Create Cloud Firestore & Deploy Rules
1. Open **Build → Firestore Database → Create database** (choose your nearest region, e.g., `asia-south1`).
2. Deploy [`firestore.rules`](firestore.rules) using Firebase CLI:
   ```powershell
   npx -y firebase-tools@latest login
   npx -y firebase-tools@latest use your-project-id
   npx -y firebase-tools@latest deploy --only firestore:rules
   ```
   *(Or copy-paste `firestore.rules` into **Firestore Database → Rules → Publish**.)*

---

## 4. Grant Yourself Admin Access (Developer / Sidharth Prem)
1. Launch RaceBall, open **Account → Create Account**, and register your developer account.
2. In **Firebase Console → Authentication → Users**, copy your account's **User UID**.
3. In **Firestore Database → Data**, click **Start collection**:
   - **Collection ID:** `admins`
   - **Document ID:** `<YOUR_USER_UID>`
   - Add field: `role` = `"owner"` (string), `name` = `"Sidharth Prem"` (string)
4. Restart or click **Refresh Ban Status** inside RaceBall — the **`Admin Panel`** button will unlock automatically **only for your account**!

Nobody else can ever grant themselves admin rights because `firestore.rules` denies all client writes to `admins/{uid}`.

---

## 5. Collections Overview
| Collection | Purpose | Access |
| --- | --- | --- |
| `admins/{uid}` | Lists authorized admins | Owner read only; **no client writes** |
| `players/{uid}` | Private player stats, achievements, upgrades, email & ban status | Owner read/update (non-banned, bounded anti-cheat XP/pts); **Admin read/list/ban/unban** |
| `public_profiles/{uid}` | Public card (`friendCode`, `displayName`, `level`, `xp`) | Authenticated read; owner update |
| `ban_appeals/{appealId}` | Player unban requests ("Request Admin to Revoke Ban") | Owner create/read own; **Admin read/list/approve/reject** |
