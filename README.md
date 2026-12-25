# Hanna Property — property dealer software

**Hanna Solutions** ka software property dealer / estate agency ke liye (Android + Windows PC). English / اردو, bina internet chalta hai.
Dhancha (login, roles, backup, sync, update, PDF) Hanna School wala hai.

## Version 1
- **Home** — naye match, 7 din ke andar transfer, aaj ke rabte, is mahine munafa, baqi commission, amanat.
- **Properties** — sale / rent; plot, makan, flat, dukan, commercial, zarai; raqba marla / kanal / acre / gaz / sq ft; demand; malik; 6 tasveerein;
  malik ki aakhri qeemat (khufia: WhatsApp par kabhi nahi jati, staff ko nahi dikhti).
- **Clients** — khareedar, malik, kirayedar, dealer. Har client ki **talab**: ilaqa, raqba, budget, rabte ki tareekh.
- **Matches** — har property ke liye munasib client. Usool: `lib/services/matcher.dart` (budget se 10% upar tak, raqba 10% kam / zyada).
- **Deals** — token, bayana, qist, final; paisa malik ko mila ya daftar mein **amanat**; dono taraf ki commission; doosre dealer ka hissa;
  raseed (A5) aur sauda parchi (A4). Sauda aur raqam mitti nahi: cancel / void, wajah ke saath.
- **Reports** — munafa = mili hui commission − dealer ko diya − kharche. Property ki qeemat aur amanat aamdani nahi.
- **Staff logins** — Staff: property, client, match. Manager: + saude, raqam, kharche, reports. Owner: sab kuch + audit log.

**Backup / restore:** restore se pehle sync rukti hai aur na-bheja data bheja jata hai; restore ke baad pehle cloud se milaan (naya record jeetta hai), phir sirf
wahi upar jata hai jo cloud par nahi. Tests: `test/restore_test.dart`.

Marla ka size (225 / 272.25 sq ft) har property ke saath mehfooz hota hai; Settings sirf nayi property ke liye default hai.

## Build (GitHub Actions)
1. Naya repo, is folder ka sab kuch (`.github` samait) push karein.
2. Secrets: `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_PASSWORD` (is app ki apni key: `Hanna-Property-Keys-PRIVATE.html`), aur update ke liye `UPDATES_TOKEN`.
3. Actions > **Build**: `android-apk`, `android-aab`, `windows-build`.

App ID `com.hannasolutions.property` — kabhi na badlein. Online sync: `docs/CLOUD_SYNC_SETUP.md` (naya Firebase project, `firebase/firestore.rules` publish karein).
License: `docs/LICENSE.md`.

## Test
`flutter test` — hisaab, match, ijazatein, aur har screen (English / Urdu / PC).
