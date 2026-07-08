// ==============================================================================
// Steganography Service Unit Test (steg_service_test.dart)
// ==============================================================================
// Unit testing ensures our cryptography, bit-scattering, and file-packing 
// logic performs exactly as expected on every platform.
// ==============================================================================

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img_lib;
import 'package:steg_app/services/steg_service.dart';

void main() {
  group('StegService Tests', () {
    final StegService stegService = StegService();
    late Uint8List coverImageBytes;

    // Generates a mock 50x50 PNG image in memory for testing
    setUp(() {
      final image = img_lib.Image(width: 50, height: 50);
      for (final pixel in image) {
        pixel.r = 120;
        pixel.g = 180;
        pixel.b = 240;
        pixel.a = 255;
      }
      coverImageBytes = Uint8List.fromList(img_lib.encodePng(image));
    });

    test('Successful Text Encryption, Hiding, Extraction, and Decryption (Sequential)', () {
      const secretMessage = "Flutter Steganography Secret Code: 9988-XYZ";
      const password = "SafeAndSecurePassword123";

      // 1. Package text and Encrypt
      final rawPayload = stegService.packageText(secretMessage);
      final encryptedBytes = stegService.encryptBytes(rawPayload, password);
      expect(encryptedBytes, isNotEmpty);

      // 2. Hide sequentially
      final stegoImageBytes = stegService.hideBytesInImage(
        coverImageBytes, 
        encryptedBytes,
        useScattering: false,
        password: password,
      );
      expect(stegoImageBytes, isNotEmpty);
      expect(stegoImageBytes, isNot(equals(coverImageBytes)));

      // 3. Extract sequentially
      final extractedBytes = stegService.extractBytesFromImage(
        stegoImageBytes,
        useScattering: false,
        password: password,
      );
      expect(extractedBytes, equals(encryptedBytes));

      // 4. Decrypt and Unpackage
      final decryptedPayload = stegService.decryptBytes(extractedBytes, password);
      final payload = stegService.unpackagePayload(decryptedPayload);
      expect(payload.isFile, isFalse);
      expect(payload.text, equals(secretMessage));
    });

    test('Successful Text Encryption, Hiding, Extraction, and Decryption (Scattered)', () {
      const secretMessage = "Scattered Bit-Plane Stego Message";
      const password = "PasswordForScatteringSeed";

      // 1. Package and Encrypt
      final rawPayload = stegService.packageText(secretMessage);
      final encryptedBytes = stegService.encryptBytes(rawPayload, password);

      // 2. Hide using LCG scattering
      final stegoImageBytes = stegService.hideBytesInImage(
        coverImageBytes, 
        encryptedBytes,
        useScattering: true,
        password: password,
      );
      expect(stegoImageBytes, isNotEmpty);

      // 3. Extract using LCG scattering
      final extractedBytes = stegService.extractBytesFromImage(
        stegoImageBytes,
        useScattering: true,
        password: password,
      );
      expect(extractedBytes, equals(encryptedBytes));

      // 4. Decrypt
      final decryptedPayload = stegService.decryptBytes(extractedBytes, password);
      final payload = stegService.unpackagePayload(decryptedPayload);
      expect(payload.text, equals(secretMessage));
    });

    test('Successful File Steganography (Hide and Extract a File)', () {
      final fileData = Uint8List.fromList([10, 20, 30, 40, 50, 60, 70, 80]);
      const filename = "classified_plan.pdf";
      const password = "securefilepassword";

      // 1. Package file and Encrypt
      final rawPayload = stegService.packageFile(filename, "application/pdf", fileData);
      final encryptedBytes = stegService.encryptBytes(rawPayload, password);

      // 2. Hide (Scattered)
      final stegoImageBytes = stegService.hideBytesInImage(
        coverImageBytes, 
        encryptedBytes,
        useScattering: true,
        password: password,
      );

      // 3. Extract (Scattered)
      final extractedBytes = stegService.extractBytesFromImage(
        stegoImageBytes,
        useScattering: true,
        password: password,
      );

      // 4. Decrypt and verify file metadata
      final decryptedPayload = stegService.decryptBytes(extractedBytes, password);
      final payload = stegService.unpackagePayload(decryptedPayload);
      
      expect(payload.isFile, isTrue);
      expect(payload.filename, equals(filename));
      expect(payload.fileBytes, equals(fileData));
    });

    test('Decryption fails (integrity check) when an incorrect password is used', () {
      const secretMessage = "Top Secret Information";
      const correctPassword = "CorrectPassword";
      const wrongPassword = "WrongPassword";

      final rawPayload = stegService.packageText(secretMessage);
      final encryptedBytes = stegService.encryptBytes(rawPayload, correctPassword);
      
      final stegoImageBytes = stegService.hideBytesInImage(
        coverImageBytes, 
        encryptedBytes,
        useScattering: false,
        password: correctPassword,
      );

      final extractedBytes = stegService.extractBytesFromImage(
        stegoImageBytes,
        useScattering: false,
        password: correctPassword,
      );

      // Decrypting with wrong password must throw an ArgumentError due to HMAC verification failure
      expect(
        () => stegService.decryptBytes(extractedBytes, wrongPassword),
        throwsArgumentError,
        reason: "Decrypting with a wrong password must trigger an integrity check failure.",
      );
    });

    test('Image capacity check is enforced correctly', () {
      // Very small image (2x2 pixels)
      final smallImage = img_lib.Image(width: 2, height: 2);
      final smallImageBytes = Uint8List.fromList(img_lib.encodePng(smallImage));

      // 100 bytes is too large
      final longPayload = Uint8List.fromList(List<int>.generate(100, (i) => i));

      expect(
        () => stegService.hideBytesInImage(
          smallImageBytes, 
          longPayload,
          useScattering: false,
          password: "test",
        ),
        throwsArgumentError,
      );
    });

    test('Cross-compatibility: Decrypts stego-image created by Python script', () {
      final file = File('../python_learning/sample_secure.png');
      expect(file.existsSync(), isTrue, reason: "The Python secure stego-image must exist. Run step5_encrypt_hide.py first.");
      
      final stegoBytes = file.readAsBytesSync();
      
      // Extract scattered bytes
      final extractedPayload = stegService.extractBytesFromImage(
        stegoBytes,
        useScattering: true,
        password: "MySuperSecretPassword",
      );
      expect(extractedPayload, isNotEmpty);
      
      // Decrypt
      final decryptedPayload = stegService.decryptBytes(extractedPayload, "MySuperSecretPassword");
      final payload = stegService.unpackagePayload(decryptedPayload);
      
      expect(payload.isFile, isFalse);
      expect(payload.text, equals("Top Secret: The launch codes are 4-8-15-16-23-42"));
    });
  });
}
