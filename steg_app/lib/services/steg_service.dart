// ==============================================================================
// Steganography and Encryption Service (steg_service.dart)
// ==============================================================================
// This file contains the complete business logic for the app.
// It implements:
// 1. Cryptography Hardening (PBKDF2-HMAC-SHA256 + AES-256-CBC + HMAC-SHA256).
// 2. PRNG Pixel Scattering (deterministic pixel index shuffling using LCG).
// 3. Binary Payload Packaging (handles both raw text and arbitrary files).
// 4. LSB Injection & Extraction loops.
// 5. Bit-plane Isolation (R/G/B channel bit analyzer).
// ==============================================================================

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:image/image.dart' as img_lib;

/// Seeded pseudo-random number generator utilizing a Linear Congruential Generator (LCG).
/// This provides simple, fast, and 100% platform-independent deterministic index shuffles.
class SeededRandom {
  int _state;
  SeededRandom(int seed) : _state = seed & 0xFFFFFFFF;

  /// Generates next 32-bit LCG unsigned integer.
  int nextInt() {
    _state = (1664525 * _state + 1013904223) & 0xFFFFFFFF;
    return _state;
  }

  /// Returns random integer in range [0, max).
  int next(int max) {
    if (max <= 0) return 0;
    return nextInt() % max;
  }
}

/// Container representing the unpacked hidden payload.
/// Supports both simple UTF-8 text messages and arbitrary binary files.
class StegPayload {
  final bool isFile;
  final String? text;
  final String? filename;
  final String? mimeType;
  final Uint8List? fileBytes;

  StegPayload.text(this.text)
      : isFile = false,
        filename = null,
        mimeType = null,
        fileBytes = null;

  StegPayload.file(this.filename, this.mimeType, this.fileBytes)
      : isFile = true,
        text = null;
}

class StegService {
  
  // ============================================================================
  // Part 1: Cryptography (PBKDF2 & Encrypt-then-Mac)
  // ============================================================================

  /// Derives a 64-byte (512-bit) key from a password and salt using PBKDF2-HMAC-SHA256.
  /// - First 32 bytes (256 bits): Used for AES-256 encryption.
  /// - Second 32 bytes (256 bits): Used for HMAC-SHA256 authentication.
  Uint8List _pbkdf2(String password, Uint8List salt, int iterations, int keyLength) {
    final passwordBytes = utf8.encode(password);
    final hmac = Hmac(sha256, passwordBytes);
    final keyBytes = Uint8List(keyLength);
    
    // SHA-256 yields 32 bytes blocks
    final int blockCount = (keyLength + 31) ~/ 32;
    
    for (int i = 1; i <= blockCount; i++) {
      // INT_32_BE(i)
      final indexBytes = ByteData(4)..setUint32(0, i, Endian.big);
      final saltAndIndex = Uint8List(salt.length + 4);
      saltAndIndex.setRange(0, salt.length, salt);
      saltAndIndex.setRange(salt.length, salt.length + 4, indexBytes.buffer.asUint8List());
      
      // First iteration: U_1 = HMAC(P, S || i)
      Digest u = hmac.convert(saltAndIndex);
      Uint8List uBytes = Uint8List.fromList(u.bytes);
      final Uint8List t = Uint8List.fromList(uBytes);
      
      // Remaining iterations: U_j = HMAC(P, U_{j-1})
      for (int j = 2; j <= iterations; j++) {
        u = hmac.convert(uBytes);
        uBytes = Uint8List.fromList(u.bytes);
        for (int k = 0; k < 32; k++) {
          t[k] ^= uBytes[k];
        }
      }
      
      // Copy block into keyBytes
      final int offset = (i - 1) * 32;
      final int length = (i == blockCount) ? (keyLength - offset) : 32;
      keyBytes.setRange(offset, offset + length, t);
    }
    return keyBytes;
  }

  /// Encrypts the raw [plainPayload] bytes using AES-256-CBC.
  /// Signs the payload using HMAC-SHA256 to ensure authenticated integrity (Encrypt-then-Mac).
  /// Output format: [16-byte Salt] + [16-byte IV] + [32-byte HMAC] + [Ciphertext]
  Uint8List encryptBytes(Uint8List plainPayload, String password) {
    // 1. Generate a random 16-byte salt
    final random = Random.secure();
    final salt = Uint8List.fromList(List.generate(16, (_) => random.nextInt(256)));
    
    // 2. Derive 64-byte key using 10,000 iterations of PBKDF2
    final derivedKey = _pbkdf2(password, salt, 10000, 64);
    final aesKeyBytes = derivedKey.sublist(0, 32);
    final hmacKeyBytes = derivedKey.sublist(32, 64);
    
    // 3. Generate a random 16-byte IV
    final iv = enc.IV.fromSecureRandom(16);
    
    // 4. Encrypt using AES-256-CBC
    final encrypter = enc.Encrypter(enc.AES(enc.Key(aesKeyBytes), mode: enc.AESMode.cbc));
    final encrypted = encrypter.encryptBytes(plainPayload, iv: iv);
    final cipherBytes = encrypted.bytes;
    
    // 5. Compute HMAC-SHA256 signature over [Salt] + [IV] + [Ciphertext]
    final hmacInput = BytesBuilder()
      ..add(salt)
      ..add(iv.bytes)
      ..add(cipherBytes);
    final macDigest = Hmac(sha256, hmacKeyBytes).convert(hmacInput.toBytes());
    final macBytes = Uint8List.fromList(macDigest.bytes);
    
    // 6. Assemble output payload
    final combined = BytesBuilder()
      ..add(salt)
      ..add(iv.bytes)
      ..add(macBytes)
      ..add(cipherBytes);
      
    return combined.toBytes();
  }

  /// Decrypts the combined payload and verifies its HMAC signature.
  /// Throws [ArgumentError] if the signature doesn't match, identifying wrong password/corruption.
  Uint8List decryptBytes(Uint8List encryptedPayload, String password) {
    if (encryptedPayload.length < 64) {
      throw ArgumentError("Payload is too short to be a valid encrypted block.");
    }
    
    // 1. Split headers
    final salt = encryptedPayload.sublist(0, 16);
    final ivBytes = encryptedPayload.sublist(16, 32);
    final macBytes = encryptedPayload.sublist(32, 64);
    final cipherBytes = encryptedPayload.sublist(64);
    
    // 2. Derive key from salt
    final derivedKey = _pbkdf2(password, salt, 10000, 64);
    final aesKeyBytes = derivedKey.sublist(0, 32);
    final hmacKeyBytes = derivedKey.sublist(32, 64);
    
    // 3. Verify HMAC signature (Encrypt-then-Mac verification)
    final hmacInput = BytesBuilder()
      ..add(salt)
      ..add(ivBytes)
      ..add(cipherBytes);
    final expectedMacDigest = Hmac(sha256, hmacKeyBytes).convert(hmacInput.toBytes());
    final expectedMacBytes = expectedMacDigest.bytes;
    
    // Constant-time comparison to prevent timing side-channel attacks
    bool signatureValid = true;
    for (int i = 0; i < 32; i++) {
      if (macBytes[i] != expectedMacBytes[i]) {
        signatureValid = false;
      }
    }
    
    if (!signatureValid) {
      throw ArgumentError("Integrity check failed! Incorrect password or corrupted payload.");
    }
    
    // 4. Decrypt
    final encrypter = enc.Encrypter(enc.AES(enc.Key(aesKeyBytes), mode: enc.AESMode.cbc));
    final decrypted = encrypter.decryptBytes(enc.Encrypted(cipherBytes), iv: enc.IV(ivBytes));
    
    return Uint8List.fromList(decrypted);
  }

  // ============================================================================
  // Part 2: Payload Binary Packaging
  // ============================================================================

  /// Serializes a plain text message into our standard stego payload byte block.
  /// Format: [1 byte typemarker=0] + [UTF-8 String bytes]
  Uint8List packageText(String text) {
    final textBytes = utf8.encode(text);
    final builder = BytesBuilder()
      ..addByte(0) // Text typemarker
      ..add(textBytes);
    return builder.toBytes();
  }

  /// Serializes a binary file and its metadata into our stego payload byte block.
  /// Format: [1 byte typemarker=1] + [1 byte nameLength] + [Name bytes] + [1 byte mimeLength] + [MIME bytes] + [File bytes]
  Uint8List packageFile(String filename, String mimeType, Uint8List fileBytes) {
    final filenameBytes = utf8.encode(filename);
    final mimeBytes = utf8.encode(mimeType);
    
    if (filenameBytes.length > 255 || mimeBytes.length > 255) {
      throw ArgumentError("Filename or MIME type description is too long (max 255 characters).");
    }
    
    final builder = BytesBuilder()
      ..addByte(1) // File typemarker
      ..addByte(filenameBytes.length)
      ..add(filenameBytes)
      ..addByte(mimeBytes.length)
      ..add(mimeBytes)
      ..add(fileBytes);
      
    return builder.toBytes();
  }

  /// Deserializes a raw stego payload byte block back into text or file structures.
  StegPayload unpackagePayload(Uint8List payloadBytes) {
    if (payloadBytes.isEmpty) {
      throw ArgumentError("Payload package is empty.");
    }
    
    final type = payloadBytes[0];
    if (type == 0) {
      // Text
      final text = utf8.decode(payloadBytes.sublist(1));
      return StegPayload.text(text);
    } else if (type == 1) {
      // File
      int offset = 1;
      if (offset >= payloadBytes.length) throw ArgumentError("Corrupted file payload package.");
      
      final filenameLen = payloadBytes[offset];
      offset += 1;
      if (offset + filenameLen > payloadBytes.length) throw ArgumentError("Corrupted file payload package.");
      final filename = utf8.decode(payloadBytes.sublist(offset, offset + filenameLen));
      offset += filenameLen;
      
      if (offset >= payloadBytes.length) throw ArgumentError("Corrupted file payload package.");
      final mimeLen = payloadBytes[offset];
      offset += 1;
      if (offset + mimeLen > payloadBytes.length) throw ArgumentError("Corrupted file payload package.");
      final mimeType = utf8.decode(payloadBytes.sublist(offset, offset + mimeLen));
      offset += mimeLen;
      
      final fileBytes = payloadBytes.sublist(offset);
      return StegPayload.file(filename, mimeType, fileBytes);
    } else {
      throw ArgumentError("Unknown binary payload typemarker ($type).");
    }
  }

  // ============================================================================
  // Part 3: Steganography Loops (LSB & PRNG Scattering)
  // ============================================================================

  /// Calculates maximum byte capacity of the image.
  int getMaxByteCapacity(int width, int height) {
    final totalBits = width * height * 3;
    return totalBits ~/ 8;
  }

  int _modifyLsb(int colorVal, int bit) {
    return (colorVal & ~1) | bit;
  }

  /// Injects [secretBytes] into the LSBs of [coverImageBytes].
  /// If [useScattering] is true, seeds LCG with a SHA-256 hash of [password] to scatter bits.
  Uint8List hideBytesInImage(
    Uint8List coverImageBytes, 
    Uint8List secretBytes, {
    required bool useScattering,
    required String password,
  }) {
    final image = img_lib.decodeImage(coverImageBytes);
    if (image == null) {
      throw ArgumentError("Failed to decode cover image.");
    }
    
    final width = image.width;
    final height = image.height;
    final totalPixels = width * height;
    
    // 1. Setup payload with a 4-byte length prefix
    final payloadLength = secretBytes.length;
    final lengthBuffer = ByteData(4)..setUint32(0, payloadLength, Endian.big);
    final lengthBytes = lengthBuffer.buffer.asUint8List();
    
    final fullPayload = Uint8List(4 + payloadLength);
    fullPayload.setRange(0, 4, lengthBytes);
    fullPayload.setRange(4, 4 + payloadLength, secretBytes);
    
    final requiredBits = fullPayload.length * 8;
    final totalAvailableBits = totalPixels * 3;
    if (requiredBits > totalAvailableBits) {
      throw ArgumentError(
        "Image resolution is too small for this payload size!\n\n"
        "Required capacity: ${requiredBits ~/ 8} bytes.\n"
        "Maximum capacity: ${totalAvailableBits ~/ 8} bytes."
      );
    }
    
    final bits = _bytesToBits(fullPayload);
    final bitsLength = bits.length;
    
    // 2. Perform LSB encoding
    if (useScattering) {
      // Generate deterministic shuffled coordinates
      final passwordBytes = utf8.encode(password);
      final hash = sha256.convert(passwordBytes);
      final seed = ByteData.sublistView(Uint8List.fromList(hash.bytes)).getUint32(0, Endian.big);
      
      final shuffledIndices = Int32List(totalPixels);
      for (int i = 0; i < totalPixels; i++) {
        shuffledIndices[i] = i;
      }
      
      final rand = SeededRandom(seed);
      for (int i = totalPixels - 1; i > 0; i--) {
        final j = rand.next(i + 1);
        final temp = shuffledIndices[i];
        shuffledIndices[i] = shuffledIndices[j];
        shuffledIndices[j] = temp;
      }
      
      int bitIndex = 0;
      int p = 0;
      while (bitIndex < bitsLength && p < totalPixels) {
        final pixelIdx = shuffledIndices[p];
        final x = pixelIdx % width;
        final y = pixelIdx ~/ width;
        final pixel = image.getPixel(x, y);
        
        int r = pixel.r.toInt();
        int g = pixel.g.toInt();
        int b = pixel.b.toInt();
        final a = pixel.a.toInt();
        
        if (bitIndex < bitsLength) {
          r = _modifyLsb(r, bits[bitIndex]);
          bitIndex++;
        }
        if (bitIndex < bitsLength) {
          g = _modifyLsb(g, bits[bitIndex]);
          bitIndex++;
        }
        if (bitIndex < bitsLength) {
          b = _modifyLsb(b, bits[bitIndex]);
          bitIndex++;
        }
        
        pixel.setRgba(r, g, b, a);
        p++;
      }
    } else {
      // Sequential encoding
      int bitIndex = 0;
      final iterator = image.iterator;
      while (iterator.moveNext() && bitIndex < bitsLength) {
        final pixel = iterator.current;
        int r = pixel.r.toInt();
        int g = pixel.g.toInt();
        int b = pixel.b.toInt();
        final a = pixel.a.toInt();
        
        if (bitIndex < bitsLength) {
          r = _modifyLsb(r, bits[bitIndex]);
          bitIndex++;
        }
        if (bitIndex < bitsLength) {
          g = _modifyLsb(g, bits[bitIndex]);
          bitIndex++;
        }
        if (bitIndex < bitsLength) {
          b = _modifyLsb(b, bits[bitIndex]);
          bitIndex++;
        }
        
        pixel.setRgba(r, g, b, a);
      }
    }
    
    return Uint8List.fromList(img_lib.encodePng(image));
  }

  /// Extracts the hidden payload bytes.
  /// If [useScattering] is true, reconstructs indices using seeded PRNG.
  Uint8List extractBytesFromImage(
    Uint8List infectedImageBytes, {
    required bool useScattering,
    required String password,
  }) {
    final image = img_lib.decodeImage(infectedImageBytes);
    if (image == null) {
      throw ArgumentError("Failed to decode image. Invalid image file.");
    }
    
    final width = image.width;
    final height = image.height;
    final totalPixels = width * height;
    
    final bits = <int>[];
    int payloadLengthBits = -1;
    
    if (useScattering) {
      final passwordBytes = utf8.encode(password);
      final hash = sha256.convert(passwordBytes);
      final seed = ByteData.sublistView(Uint8List.fromList(hash.bytes)).getUint32(0, Endian.big);
      
      final shuffledIndices = Int32List(totalPixels);
      for (int i = 0; i < totalPixels; i++) {
        shuffledIndices[i] = i;
      }
      
      final rand = SeededRandom(seed);
      for (int i = totalPixels - 1; i > 0; i--) {
        final j = rand.next(i + 1);
        final temp = shuffledIndices[i];
        shuffledIndices[i] = shuffledIndices[j];
        shuffledIndices[j] = temp;
      }
      
      int p = 0;
      while (p < totalPixels) {
        final pixelIdx = shuffledIndices[p];
        final x = pixelIdx % width;
        final y = pixelIdx ~/ width;
        final pixel = image.getPixel(x, y);
        
        bits.add(pixel.r.toInt() & 1);
        bits.add(pixel.g.toInt() & 1);
        bits.add(pixel.b.toInt() & 1);
        
        if (payloadLengthBits == -1 && bits.length >= 32) {
          final headerBits = bits.sublist(0, 32);
          final headerBytes = _bitsToBytes(headerBits);
          final payloadLength = ByteData.sublistView(headerBytes).getUint32(0, Endian.big);
          
          final maxCapacity = getMaxByteCapacity(width, height) - 4;
          if (payloadLength <= 0 || payloadLength > maxCapacity) {
            throw ArgumentError("No valid hidden message detected, or incorrect scattering key/mode.");
          }
          payloadLengthBits = payloadLength * 8;
        }
        
        if (payloadLengthBits != -1 && bits.length >= 32 + payloadLengthBits) {
          break;
        }
        p++;
      }
    } else {
      // Sequential extraction
      final iterator = image.iterator;
      while (iterator.moveNext()) {
        final pixel = iterator.current;
        bits.add(pixel.r.toInt() & 1);
        bits.add(pixel.g.toInt() & 1);
        bits.add(pixel.b.toInt() & 1);
        
        if (payloadLengthBits == -1 && bits.length >= 32) {
          final headerBits = bits.sublist(0, 32);
          final headerBytes = _bitsToBytes(headerBits);
          final payloadLength = ByteData.sublistView(headerBytes).getUint32(0, Endian.big);
          
          final maxCapacity = getMaxByteCapacity(width, height) - 4;
          if (payloadLength <= 0 || payloadLength > maxCapacity) {
            throw ArgumentError("No valid hidden message detected in this image.");
          }
          payloadLengthBits = payloadLength * 8;
        }
        
        if (payloadLengthBits != -1 && bits.length >= 32 + payloadLengthBits) {
          break;
        }
      }
    }
    
    if (payloadLengthBits == -1 || bits.length < 32 + payloadLengthBits) {
      throw StateError("Image data is corrupted, truncated, or does not contain a message.");
    }
    
    final payloadBits = bits.sublist(32, 32 + payloadLengthBits);
    return _bitsToBytes(payloadBits);
  }

  // ============================================================================
  // Part 4: Bit-Plane Isolation Analyzer
  // ============================================================================

  /// Isolates a specific bit-plane in [imageBytes] for display/educational purposes.
  /// For the selected [channel] (Red, Green, Blue) and [bitPosition] (0-7):
  /// Outputs black (0) if the bit is 0, and white (255) if the bit is 1.
  /// Returns encoded JPEG representation.
  Uint8List isolateBitPlane(Uint8List imageBytes, String channel, int bitPosition) {
    final image = img_lib.decodeImage(imageBytes);
    if (image == null) throw ArgumentError("Failed to decode image.");
    
    final width = image.width;
    final height = image.height;
    final visualImage = img_lib.Image(width: width, height: height);
    
    final iterator = image.iterator;
    final visualIterator = visualImage.iterator;
    
    while (iterator.moveNext() && visualIterator.moveNext()) {
      final pixel = iterator.current;
      final visualPixel = visualIterator.current;
      
      int val = 0;
      if (channel == 'Red') {
        val = pixel.r.toInt();
      } else if (channel == 'Green') {
        val = pixel.g.toInt();
      } else {
        val = pixel.b.toInt();
      }
      
      // Isolate bit at bitPosition (0-7)
      final bit = (val >> bitPosition) & 1;
      final colorVal = bit == 1 ? 255 : 0;
      
      // Render as Grayscale mask
      visualPixel.setRgba(colorVal, colorVal, colorVal, 255);
    }
    
    return Uint8List.fromList(img_lib.encodeJpg(visualImage, quality: 75));
  }

  // ============================================================================
  // Part 5: Bit Conversion Utilities
  // ============================================================================

  List<int> _bytesToBits(Uint8List bytes) {
    final bits = <int>[];
    for (int i = 0; i < bytes.length; i++) {
      final byte = bytes[i];
      for (int bitPos = 7; bitPos >= 0; bitPos--) {
        bits.add((byte >> bitPos) & 1);
      }
    }
    return bits;
  }

  Uint8List _bitsToBytes(List<int> bits) {
    final bytesCount = bits.length ~/ 8;
    final bytes = Uint8List(bytesCount);
    for (int i = 0; i < bytesCount; i++) {
      int byteVal = 0;
      for (int bitPos = 0; bitPos < 8; bitPos++) {
        final bit = bits[i * 8 + bitPos];
        byteVal = (byteVal << 1) | bit;
      }
      bytes[i] = byteVal;
    }
    return bytes;
  }
}
