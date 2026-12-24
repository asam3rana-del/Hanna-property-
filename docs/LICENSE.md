# License (abhi band)

Version 1 testing ke liye hai: `LicenseService.enforced = false`, is liye trial / license ki koi pabandi nahi.
Customer ko bechne se pehle:

1. Hanna Property ki **apni** Ed25519 key-pair aur generator banayein (Hanna School wali keys yahan nahi chalti). App code `hanna_property`.
2. PUBLIC key `lib/services/license_service.dart` ke `publicKeyB64` mein; `enforced = true`.
3. PRIVATE key sirf owner ke paas — repo mein kabhi nahi.
