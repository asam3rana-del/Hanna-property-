import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../db/property_repo.dart';
import 'app_lock.dart';

/// Property ki tasveer: chhoti JPEG base64 ki surat mein DB mein — cloud sync ke saath doosre phone / PC par
/// bhi pohnchti hai. List mein sirf pehli tasveer, zaroorat par load (cache).
class PhotoService {
  PhotoService._();

  /// Firestore ka ek document 1 MB tak hota hai — is se bari tasveer sync ko rok deti.
  static const maxB64 = 700000;
  static const _cacheMax = 60;

  static final Map<String, Uint8List?> _cache = {};
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static Future<Uint8List?> bytesFor(String propertyId) async {
    if (_cache.containsKey(propertyId)) return _cache[propertyId];
    Uint8List? bytes;
    try {
      final b64 = await PropertyRepo.coverPhoto(propertyId);
      if (b64 != null) bytes = base64Decode(b64);
    } catch (_) {
      bytes = null;
    }
    if (_cache.length >= _cacheMax) _cache.remove(_cache.keys.first);
    _cache[propertyId] = bytes;
    return bytes;
  }

  static void invalidate(String propertyId) {
    _cache.remove(propertyId);
    changes.value++;
  }

  static void clearAll() {
    _cache.clear();
    changes.value++;
  }

  /// Camera / gallery se. Cancel / masla => null. Wapas: base64 JPEG.
  /// PC par image_picker khud chhoti nahi karta, is liye har jagah [shrink] se guzarti hai.
  static Future<String?> pick(ImageSource source, {double maxSide = 1000, int quality = 68}) async {
    final picker = ImagePicker();
    AppLock.instance.suspendLock = true;
    try {
      XFile? x = await picker.pickImage(source: source, maxWidth: maxSide, maxHeight: maxSide, imageQuality: quality);
      if (x == null && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final lost = await picker.retrieveLostData();
          if (!lost.isEmpty && lost.file != null) x = lost.file;
        } catch (_) {}
      }
      if (x == null) return null;
      final small = await compute(shrink, (await x.readAsBytes(), maxSide.round(), quality));
      if (small == null) return null;
      final b64 = base64Encode(small);
      return b64.length > maxB64 ? null : b64;
    } catch (_) {
      return null;
    } finally {
      AppLock.instance.suspendLock = false;
    }
  }

  /// (bytes, maxSide, quality) => chhoti JPEG. Tasveer na ho to null.
  static Uint8List? shrink((Uint8List, int, int) a) {
    final (bytes, side, quality) = a;
    try {
      var im = img.decodeImage(bytes);
      if (im == null) return null;
      im = img.bakeOrientation(im);
      if (im.width > side || im.height > side) {
        im = im.width >= im.height
            ? img.copyResize(im, width: side, interpolation: img.Interpolation.average)
            : img.copyResize(im, height: side, interpolation: img.Interpolation.average);
      }
      return img.encodeJpg(im, quality: quality);
    } catch (_) {
      return null;
    }
  }
}
