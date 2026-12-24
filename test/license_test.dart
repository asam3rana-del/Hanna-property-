import 'package:flutter_test/flutter_test.dart';

import 'package:hanna_property/services/license_service.dart';

// Test keys: device 'HF-TEST-ONLY' — 'O' Device ID ke huroof mein nahi, is liye kisi asli device par nahi chalti.
const _propertyKey = 'HF1.eyJ2IjoxLCJhcHAiOiJoYW5uYV9wcm9wZXJ0eSIsImRldiI6IkhGLVRFU1QtT05MWSIsImd5bSI6IlRlc3QgQWdlbmN5IiwicGxhbiI6InllYXJseSIsImV4cCI6IjIwOTktMTItMzAiLCJpc3MiOiIyMDk4LTEyLTMxIn0.xrOE7oG9gXdLJ2OdC0XbTXRLVAp0JdoHAiRCnp5OF8t7AKwGsCfw9qlcqKQc1cqKyFwp4bbeL_YmiLFAppDoBw';
const _schoolKey = 'HF1.eyJ2IjoxLCJhcHAiOiJoYW5uYV9zY2hvb2wiLCJkZXYiOiJIRi1URVNULU9OTFkiLCJneW0iOiJUZXN0IFNjaG9vbCIsInBsYW4iOiJ5ZWFybHkiLCJleHAiOiIyMDk5LTEyLTMxIiwiaXNzIjoiMjAyNi0xMi0xNyJ9.ZTBdQsr51rotrsQufSRY8WPF2EQsz97ZPrx6vh4lYIrbEH6Y9Dfr-a4vWaPQoC-qWW0DWubFNF7ej7h-MQvoCA';
const _fitnessKey = 'HF1.eyJ2IjoxLCJhcHAiOiJoYW5uYV9maXRuZXNzIiwiZGV2IjoiSEYtVEVTVC1PTkxZIiwiZ3ltIjoiVGVzdCBHeW0iLCJwbGFuIjoieWVhcmx5IiwiZXhwIjoiMjA5OS0xMi0zMSIsImlzcyI6IjIwMjYtMTEtMjMifQ.bOqJrzrO7Wx2T1hkFfPbmIFWdqRcMT0kfeW8WCHpmxPIp3wKd2eH2DAKGPUcXJ_V2jjGq_5gRRHFTn5ozt_1DA';
const _otherApp = 'HF1.eyJ2IjoxLCJhcHAiOiJoYW5uYV9wb3MiLCJkZXYiOiJIRi1URVNULU9OTFkiLCJneW0iOiJUZXN0IEd5bSIsInBsYW4iOiJ5ZWFybHkiLCJleHAiOiIyMDk5LTEyLTMxIiwiaXNzIjoiMjAyNi0xMS0yMyJ9.RKuY2WNJkjJSNgXmDzVFl-4xa8uUoMKK4EP9LOUIm9nGoEKQdnD-LPwuopXsLcyLXbgNlKIJpxn2qJ3GqVXhBQ';

LicensePayload _p(String plan, String exp) =>
    LicensePayload(app: 'hanna_property', device: '*', gym: 'G', plan: plan, expiry: exp, issued: '2026-01-01');

void main() {
  test('a key from the Hanna Property generator verifies, only on its device', () async {
    LicenseService.deviceId = 'HF-TEST-ONLY';
    final p = await LicenseService.verify(_propertyKey);
    expect([p?.app, p?.gym, p?.plan, p?.expiry], ['hanna_property', 'Test Agency', 'yearly', '2099-12-30']);
    LicenseService.deviceId = 'HF-OTHR-DEVC';
    expect(await LicenseService.verify(_propertyKey), isNull);
  });

  test('keys of other Hanna apps are rejected', () async {
    LicenseService.deviceId = 'HF-TEST-ONLY';
    expect(LicenseService.appCode, 'hanna_property');
    // Hanna School, Fitness aur POS ki asli dastakhat wali keys yahan nahi chalti.
    expect(await LicenseService.verify(_schoolKey), isNull);
    expect(await LicenseService.verify(_fitnessKey), isNull);
    expect(await LicenseService.verify(_otherApp), isNull);
  });

  test('tampered key is rejected', () async {
    LicenseService.deviceId = 'HF-TEST-ONLY';
    final parts = _propertyKey.split('.');
    final body = parts[1];
    final tampered = '${parts[0]}.${body.substring(0, body.length - 4)}AAAA.${parts[2]}';
    expect(await LicenseService.verify(tampered), isNull);
    expect(await LicenseService.verify('garbage'), isNull);
  });

  test('status: active, expiring, grace, expired, lifetime', () {
    final today = DateTime.utc(2026, 11, 23);
    expect(LicenseService.statusFor(_p('yearly', '2027-11-22'), today).kind, LicenseKind.active);
    expect(LicenseService.statusFor(_p('monthly', '2026-11-28'), today).kind, LicenseKind.expiring);
    expect(LicenseService.statusFor(_p('monthly', '2026-11-21'), today).kind, LicenseKind.grace);
    expect(LicenseService.statusFor(_p('monthly', '2026-11-01'), today).kind, LicenseKind.expired);
    expect(LicenseService.statusFor(_p('monthly', '2026-11-01'), today).blocked, isTrue);
    expect(LicenseService.statusFor(_p('lifetime', '9999-12-31'), today).kind, LicenseKind.active);
  });

  test('trial lasts 14 days, then blocks', () {
    final start = DateTime.utc(2026, 11, 1);
    expect(LicenseService.trialStatus(start, DateTime.utc(2026, 11, 1)).kind, LicenseKind.trial);
    expect(LicenseService.trialStatus(start, DateTime.utc(2026, 11, 14)).kind, LicenseKind.trial);
    expect(LicenseService.trialStatus(start, DateTime.utc(2026, 11, 15)).kind, LicenseKind.expired);
  });
}
