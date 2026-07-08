// ==============================================================================
// StegSecure Main User Interface (home_screen.dart)
// ==============================================================================
// This file implements the visual design, state management, and user flows:
// - **Three-Tab Dashboard**:
//   1. *Hide (Encode)*: Select a cover image, choose between hiding a text message 
//      or an arbitrary file, toggle pixel scattering, and save/share the output.
//   2. *Extract (Decode)*: Load a stego-image, input the decryption key, toggle 
//      pixel scattering, and display the decrypted message or download the file.
//   3. *Analyze (Visualizer)*: Interactively view isolated bit-planes (LSB to MSB) 
//      of any image. Highly educational visual representation of steganography.
// - **Responsive Glassmorphism Styling**: Uses deep blues/blacks, glowing neons, 
//   and dynamic layouts optimized for both Windows desktops and mobile devices.
// ==============================================================================

import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img_lib;
import 'package:file_selector/file_selector.dart';
import '../services/steg_service.dart';

/// Returns true when running on a desktop OS (Windows/macOS/Linux), not web.
bool get _isDesktopPlatform =>
    !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  // 1. Core Services & Controllers
  final StegService _stegService = StegService();
  final ImagePicker _imagePicker = ImagePicker();
  late TabController _tabController;

  // ============================================================================
  // Tab 1 State Variables: Hide (Encode)
  // ============================================================================
  XFile? _encodeSourceImage;            // Picked cover file
  Uint8List? _encodeSourceBytes;         // Cover raw bytes
  int _imageWidth = 0;
  int _imageHeight = 0;
  int _maxCapacityBytes = 0;
  
  bool _encodeIsFileMode = false;        // Toggle: hide message vs hide file
  final _encodeMessageController = TextEditingController();

  // Picked secret file state
  Uint8List? _encodeSecretFileBytes;
  String? _encodeSecretFileName;

  final _encodePasswordController = TextEditingController();
  bool _isEncodePasswordVisible = false;
  bool _encodeUseScattering = true;      // Scatter bits across pixels
  
  bool _isEncoding = false;
  Uint8List? _encodedResultBytes;        // Resulting stego-image bytes

  // ============================================================================
  // Tab 2 State Variables: Extract (Decode)
  // ============================================================================
  XFile? _decodeSourceImage;            // Picked stego-image file
  Uint8List? _decodeSourceBytes;         // Stego-image raw bytes
  
  final _decodePasswordController = TextEditingController();
  bool _isDecodePasswordVisible = false;
  bool _decodeUseScattering = true;      // Use scattering decryption
  
  bool _isDecoding = false;
  StegPayload? _decodedPayloadResult;    // Decrypted text or file structure

  // ============================================================================
  // Tab 3 State Variables: Analyze (Visualizer)
  // ============================================================================
  XFile? _visualSourceImage;            // Selected analysis file
  Uint8List? _visualSourceBytes;         // Analysis raw bytes
  String _visualChannel = 'Red';         // Selected channel
  int _visualBitPosition = 0;            // Selected bit (0=LSB, 7=MSB)
  
  bool _isVisualizing = false;
  Uint8List? _visualizedBytes;           // Rendered isolated bit-plane bytes

  @override
  void initState() {
    super.initState();
    // 3 tabs: Hide, Extract, Analyze
    _tabController = TabController(length: 3, vsync: this);
    
    // Auto-update visualizer if parameters change
    _tabController.addListener(() {
      if (_tabController.index == 2 && _visualSourceBytes != null && _visualizedBytes == null) {
        _generateBitPlaneVisual();
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _encodeMessageController.dispose();
    _encodePasswordController.dispose();
    _decodePasswordController.dispose();
    super.dispose();
  }

  // ============================================================================
  // Theme & Card Decoration Helpers
  // ============================================================================

  /// Returns a cyberpunk glowing card style with soft color borders.
  Decoration _glowingCardDecoration({required Color color}) {
    return BoxDecoration(
      color: const Color(0xFF111428),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.22), width: 1.5),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: 0.05),
          blurRadius: 24,
          spreadRadius: 1,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }

  // ============================================================================
  // State Action Handlers
  // ============================================================================

  /// Picks cover or stego image.
  /// On desktop/web: uses file_selector (no camera). On mobile: uses image_picker (gallery + camera).
  Future<void> _pickImage(int tabIndex, ImageSource source) async {
    try {
      XFile? pickedFile;

      if (_isDesktopPlatform) {
        // file_selector — open a native file dialog
        const XTypeGroup imageTypes = XTypeGroup(
          label: 'Images',
          extensions: <String>['png', 'jpg', 'jpeg', 'bmp', 'gif', 'webp'],
        );
        pickedFile = await openFile(acceptedTypeGroups: [imageTypes]);
      } else {
        // image_picker — gallery or camera
        pickedFile = await _imagePicker.pickImage(
          source: source,
          imageQuality: 100,
        );
      }

      if (pickedFile == null) return;

      final Uint8List fileBytes = await pickedFile.readAsBytes();

      // Read image dimensions in background microtask
      final decoded = await Future.microtask(() => img_lib.decodeImage(fileBytes));
      if (decoded == null) {
        _showErrorDialog("Could not decode selected image file. Use a valid PNG or JPEG.");
        return;
      }

      setState(() {
        if (tabIndex == 0) {
          _encodeSourceImage = pickedFile;
          _encodeSourceBytes = fileBytes;
          _imageWidth = decoded.width;
          _imageHeight = decoded.height;
          _maxCapacityBytes = _stegService.getMaxByteCapacity(_imageWidth, _imageHeight);
          _encodedResultBytes = null;
        } else if (tabIndex == 1) {
          _decodeSourceImage = pickedFile;
          _decodeSourceBytes = fileBytes;
          _decodedPayloadResult = null;
        } else if (tabIndex == 2) {
          _visualSourceImage = pickedFile;
          _visualSourceBytes = fileBytes;
          _visualizedBytes = null;
        }
      });

      _showSnackBar("Image loaded successfully!", Colors.teal);

      // Auto-trigger visualizer generation if on Tab 3
      if (tabIndex == 2) {
        _generateBitPlaneVisual();
      }
    } catch (e) {
      _showErrorDialog("Failed to load image: $e");
    }
  }

  /// Picks a secret file to hide inside the cover image.
  /// Desktop/web: uses file_selector. Mobile: uses image_picker (any file via gallery).
  Future<void> _pickSecretFile() async {
    try {
      XFile? file;

      if (_isDesktopPlatform || kIsWeb) {
        // file_selector — native file dialog, any file type
        file = await openFile();
      } else {
        // On Android/iOS, use image_picker to pick any file from gallery
        // For a real file (non-image), we use pickMedia or default to image
        file = await _imagePicker.pickMedia();
      }

      if (file == null) return; // Cancelled

      final bytes = await file.readAsBytes();
      setState(() {
        _encodeSecretFileBytes = bytes;
        _encodeSecretFileName = file!.name;
        _encodedResultBytes = null;
      });
      _showSnackBar("Secret file loaded: ${file.name}", Colors.teal);
    } catch (e) {
      _showErrorDialog("Failed to load secret file: $e");
    }
  }

  /// Removes secret file selection.
  void _removeSecretFile() {
    setState(() {
      _encodeSecretFileBytes = null;
      _encodeSecretFileName = null;
    });
  }

  /// Encrypts message/file and hides it in cover image LSBs.
  Future<void> _processHide() async {
    final password = _encodePasswordController.text;

    if (_encodeSourceBytes == null) {
      _showErrorDialog("Please load a cover image first.");
      return;
    }
    if (password.isEmpty) {
      _showErrorDialog("Encryption security key cannot be empty.");
      return;
    }

    Uint8List rawPayload;
    if (_encodeIsFileMode) {
      if (_encodeSecretFileBytes == null || _encodeSecretFileName == null) {
        _showErrorDialog("Please select the secret file you wish to hide.");
        return;
      }
      // Package file binary: metadata + raw file bytes
      rawPayload = _stegService.packageFile(
        _encodeSecretFileName!,
        'application/octet-stream', // Generic binary stream
        _encodeSecretFileBytes!,
      );
    } else {
      final message = _encodeMessageController.text.trim();
      if (message.isEmpty) {
        _showErrorDialog("Please type the secret message you wish to hide.");
        return;
      }
      // Package text binary
      rawPayload = _stegService.packageText(message);
    }

    setState(() => _isEncoding = true);

    try {
      // Small delay to let loading spinner render
      await Future.delayed(const Duration(milliseconds: 150));

      // 1. Encrypt raw payload (PBKDF2 + AES-CBC + HMAC)
      final encryptedData = _stegService.encryptBytes(rawPayload, password);

      // 2. Inject into cover image LSB (with or without scattering)
      final resultBytes = _stegService.hideBytesInImage(
        _encodeSourceBytes!,
        encryptedData,
        useScattering: _encodeUseScattering,
        password: password,
      );

      setState(() {
        _encodedResultBytes = resultBytes;
        _isEncoding = false;
      });

      _showSnackBar("Steganographic image generated successfully!", Colors.teal);
    } catch (e) {
      setState(() => _isEncoding = false);
      _showErrorDialog("Encoding failed: $e");
    }
  }

  /// Extracts and decrypts stego-payload from stego-image.
  Future<void> _processExtract() async {
    final password = _decodePasswordController.text;

    if (_decodeSourceBytes == null) {
      _showErrorDialog("Please select the infected image containing the secret.");
      return;
    }
    if (password.isEmpty) {
      _showErrorDialog("Decryption key password cannot be empty.");
      return;
    }

    setState(() => _isDecoding = true);

    try {
      await Future.delayed(const Duration(milliseconds: 150));

      // 1. Extract LSB payload (with or without scattering)
      final encryptedData = _stegService.extractBytesFromImage(
        _decodeSourceBytes!,
        useScattering: _decodeUseScattering,
        password: password,
      );

      // 2. Decrypt payload (verifies HMAC signature internally)
      final decryptedData = _stegService.decryptBytes(encryptedData, password);

      // 3. Unpackage payload format (text vs file)
      final payload = _stegService.unpackagePayload(decryptedData);

      setState(() {
        _decodedPayloadResult = payload;
        _isDecoding = false;
      });

      _showSnackBar("Stego payload decrypted successfully!", Colors.teal);
    } catch (e) {
      setState(() => _isDecoding = false);
      final errorMsg = e.toString();
      if (errorMsg.contains("Integrity check failed") || errorMsg.contains("Incorrect password")) {
        _showErrorDialog(
          "Decryption failed!\n\n"
          "Either the security key password is incorrect, or the stego-image "
          "scattering options did not match the original encoding configuration."
        );
      } else if (errorMsg.contains("No valid hidden message detected")) {
        _showErrorDialog(
          "Extraction failed!\n\n"
          "No valid stego payload structure was detected in the selected pixels. "
          "Make sure the image wasn't compressed/resized, and that you toggled 'Pixel Scattering' correctly."
        );
      } else {
        _showErrorDialog("Decryption failed: $e");
      }
    }
  }

  /// Generates the isolated bit-plane mask (LSB visualizer).
  Future<void> _generateBitPlaneVisual() async {
    if (_visualSourceBytes == null) return;

    setState(() => _isVisualizing = true);

    try {
      // Run LSB plane isolation in background to prevent UI lag
      final resultBytes = await Future.microtask(() => _stegService.isolateBitPlane(
            _visualSourceBytes!,
            _visualChannel,
            _visualBitPosition,
          ));

      setState(() {
        _visualizedBytes = resultBytes;
        _isVisualizing = false;
      });
    } catch (e) {
      setState(() => _isVisualizing = false);
      _showErrorDialog("Failed to isolate bit-plane: $e");
    }
  }

  // ============================================================================
  // File Saving & Sharing Action Helpers
  // ============================================================================

  /// Shares stego-image on mobile.
  Future<void> _shareResultImage() async {
    if (_encodedResultBytes == null) return;
    try {
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/steg_secure_output_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(_encodedResultBytes!);

      final XFile xFile = XFile(file.path);
      await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text: 'Here is your encrypted steganographic cover image.',
        ),
      );
    } catch (e) {
      _showErrorDialog("Failed to share image: $e");
    }
  }

  /// Saves stego-image to disk on PC.
  Future<void> _saveFileToDisk() async {
    if (_encodedResultBytes == null) return;
    try {
      final FileSaveLocation? saveLocation = await getSaveLocation(
        acceptedTypeGroups: [
          const XTypeGroup(label: 'PNG Image', extensions: ['png']),
        ],
        suggestedName: 'steg_secured_image.png',
      );

      if (saveLocation == null) return; // Cancelled

      final XFile file = XFile.fromData(_encodedResultBytes!, mimeType: 'image/png');
      await file.saveTo(saveLocation.path);

      _showSnackBar("Image saved to: ${saveLocation.path}", Colors.teal);
    } catch (e) {
      _showErrorDialog("Failed to save image file: $e");
    }
  }

  /// Saves the decrypted secret file to disk (desktop/web) or shares it (mobile).
  Future<void> _saveDecryptedFile() async {
    if (_decodedPayloadResult == null || !_decodedPayloadResult!.isFile) return;
    final fileBytes = _decodedPayloadResult!.fileBytes!;
    final filename = _decodedPayloadResult!.filename!;

    try {
      if (_isDesktopPlatform || kIsWeb) {
        // Desktop + Web: native save dialog via file_selector
        final FileSaveLocation? saveLocation = await getSaveLocation(
          suggestedName: filename,
        );
        if (saveLocation == null) return; // Cancelled

        final XFile file = XFile.fromData(fileBytes);
        await file.saveTo(saveLocation.path);
        _showSnackBar('Secret file saved to: ${saveLocation.path}', Colors.teal);
      } else {
        // Mobile (Android/iOS): share sheet
        final tempDir = await getTemporaryDirectory();
        final file = File('${tempDir.path}/$filename');
        await file.writeAsBytes(fileBytes);

        final XFile xFile = XFile(file.path);
        await SharePlus.instance.share(
          ShareParams(
            files: [xFile],
            text: 'Here is your decrypted secret file: $filename',
          ),
        );
      }
    } catch (e) {
      _showErrorDialog('Failed to save/share file: $e');
    }
  }

  /// Transfers a stego image to the visualizer for quick inspection.
  void _transferToVisualizer(Uint8List imageBytes, XFile sourceFile) {
    setState(() {
      _visualSourceBytes = imageBytes;
      _visualSourceImage = sourceFile;
      _visualizedBytes = null;
    });
    _tabController.animateTo(2); // Jump to Visualizer tab
    _generateBitPlaneVisual();
  }

  // ============================================================================
  // Main Build and Layout
  // ============================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0C16),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111428),
        elevation: 0,
        title: Text(
          'StegSecure',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.bold,
            color: Colors.white,
            letterSpacing: 1.5,
          ),
        ),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF8B5CF6),
          indicatorWeight: 3.5,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.grey,
          labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(text: "Hide"),
            Tab(text: "Extract"),
            Tab(text: "Analyze"),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildEncodeView(),
          _buildDecodeView(),
          _buildVisualizerView(),
        ],
      ),
    );
  }

  // ============================================================================
  // TAB 1: Hide View UI
  // ============================================================================
  Widget _buildEncodeView() {
    int requiredBytes = 0;
    if (_encodeIsFileMode) {
      if (_encodeSecretFileBytes != null) {
        // Packaging file metadata overhead: 1 (typemarker) + 1 (nameLength) + filename + 1 (mimeLength) + mime + rawBytes
        final filenameLen = utf8.encode(_encodeSecretFileName!).length;
        requiredBytes = 1 + 1 + filenameLen + 1 + 24 + _encodeSecretFileBytes!.length;
      }
    } else {
      final textBytesLength = utf8.encode(_encodeMessageController.text).length;
      // Text typemarker: 1 byte + message bytes
      requiredBytes = 1 + textBytesLength;
    }
    // Hardened crypto overhead: 16 (salt) + 16 (IV) + 32 (MAC) + AES Block alignment padding
    requiredBytes = 16 + 16 + 32 + ((requiredBytes ~/ 16) + 1) * 16;
    // Total including LSB length header: 4 bytes
    final totalRequiredBytes = 4 + requiredBytes;

    final bool isOverCapacity = _encodeSourceBytes != null && totalRequiredBytes > _maxCapacityBytes;
    final screenWidth = MediaQuery.of(context).size.width;
    final bool isWide = screenWidth > 800;

    final List<Widget> leftColumnWidgets = [
      // 1. Cover Image Picker Card
      _buildImagePickerCard(
        title: "1. Cover Image Selection",
        subtitle: "Lossless PNG files recommended.",
        imageFile: _encodeSourceImage,
        imageBytes: _encodeSourceBytes,
        onGalleryTap: () => _pickImage(0, ImageSource.gallery),
        onCameraTap: () => _pickImage(0, ImageSource.camera),
        onRemoveTap: () {
          setState(() {
            _encodeSourceImage = null;
            _encodeSourceBytes = null;
            _encodedResultBytes = null;
          });
        },
      ),
      const SizedBox(height: 20),
      // 2. Encryption Password Key Card
      _buildPasswordCard(
        title: "3. Cryptographic Key (Password)",
        controller: _encodePasswordController,
        isObscured: !_isEncodePasswordVisible,
        onToggleVisibility: () {
          setState(() {
            _isEncodePasswordVisible = !_isEncodePasswordVisible;
          });
        },
        extraControls: Column(
          children: [
            const Divider(color: Colors.white12, height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "PRNG Pixel Scattering",
                        style: GoogleFonts.outfit(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Spreads bits deterministically across pixels",
                        style: GoogleFonts.inter(color: Colors.grey, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _encodeUseScattering,
                  activeThumbColor: const Color(0xFF8B5CF6),
                  onChanged: (val) {
                    setState(() {
                      _encodeUseScattering = val;
                      _encodedResultBytes = null;
                    });
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    ];

    final List<Widget> rightColumnWidgets = [
      // 3. Secret Input Card (Text vs File toggle)
      Container(
        decoration: _glowingCardDecoration(color: const Color(0xFF3B82F6)),
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    "2. Set Secret Payload",
                    style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                // Toggle mode button
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _encodeIsFileMode = !_encodeIsFileMode;
                      _encodedResultBytes = null;
                    });
                  },
                  icon: Icon(
                    _encodeIsFileMode ? Icons.chat_bubble_outline : Icons.attach_file_outlined,
                    color: const Color(0xFF3B82F6),
                    size: 18,
                  ),
                  label: Text(
                    _encodeIsFileMode ? "Switch to Text" : "Switch to File",
                    style: GoogleFonts.outfit(color: const Color(0xFF3B82F6), fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_encodeIsFileMode) ...[
              // File Picker Widget
              if (_encodeSecretFileName != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A0C16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.insert_drive_file_outlined, color: Color(0xFF3B82F6), size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _encodeSecretFileName!,
                              style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "${(_encodeSecretFileBytes!.length / 1024).toStringAsFixed(1)} KB",
                              style: GoogleFonts.inter(color: Colors.grey, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                        onPressed: _removeSecretFile,
                      ),
                    ],
                  ),
                ),
              ] else ...[
                InkWell(
                  onTap: _pickSecretFile,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 110,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0C16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.attach_file, color: Color(0xFF3B82F6), size: 32),
                        const SizedBox(height: 8),
                        Text(
                          "Select Secret File to Hide",
                          style: GoogleFonts.outfit(color: Colors.white, fontSize: 14),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "Works with any document, txt, zip, or image",
                          style: GoogleFonts.inter(color: Colors.grey, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ] else ...[
              // Text Message field
              TextField(
                controller: _encodeMessageController,
                maxLines: 4,
                onChanged: (_) => setState(() {}),
                style: GoogleFonts.inter(color: Colors.white),
                decoration: InputDecoration(
                  hintText: "Type your confidential message here...",
                  hintStyle: const TextStyle(color: Colors.grey, fontSize: 14),
                  filled: true,
                  fillColor: const Color(0xFF0A0C16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF3B82F6), width: 1.5),
                  ),
                ),
              ),
            ],
            if (_encodeSourceBytes != null) ...[
              const SizedBox(height: 18),
              _buildCapacityIndicator(totalRequiredBytes, isOverCapacity),
            ],
          ],
        ),
      ),
      const SizedBox(height: 20),
      // 4. Action Button
      _buildActionButton(
        isLoading: _isEncoding,
        onPressed: isOverCapacity ? null : _processHide,
        text: "Encrypt & Embed Payload",
      ),
      // 5. Success Panel
      if (_encodedResultBytes != null) ...[
        const SizedBox(height: 24),
        _buildEncodeResultPanel(),
      ]
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: Container(
          constraints: BoxConstraints(maxWidth: isWide ? 1200 : 600),
          child: isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: leftColumnWidgets,
                      ),
                    ),
                    const SizedBox(width: 28),
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: rightColumnWidgets,
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...leftColumnWidgets,
                    const SizedBox(height: 20),
                    ...rightColumnWidgets,
                  ],
                ),
        ),
      ),
    );
  }

  // ============================================================================
  // TAB 2: Extract View UI
  // ============================================================================
  Widget _buildDecodeView() {
    final screenWidth = MediaQuery.of(context).size.width;
    final bool isWide = screenWidth > 800;

    final List<Widget> leftColumnWidgets = [
      // 1. Pick infected image
      _buildImagePickerCard(
        title: "1. Load Infected Image",
        subtitle: "Select the PNG image containing the payload.",
        imageFile: _decodeSourceImage,
        imageBytes: _decodeSourceBytes,
        onGalleryTap: () => _pickImage(1, ImageSource.gallery),
        onCameraTap: () => _pickImage(1, ImageSource.camera),
        onRemoveTap: () {
          setState(() {
            _decodeSourceImage = null;
            _decodeSourceBytes = null;
            _decodedPayloadResult = null;
          });
        },
      ),
      const SizedBox(height: 20),
      // 2. Decryption Password Card
      _buildPasswordCard(
        title: "2. Security Key (Password)",
        controller: _decodePasswordController,
        isObscured: !_isDecodePasswordVisible,
        onToggleVisibility: () {
          setState(() {
            _isDecodePasswordVisible = !_isDecodePasswordVisible;
          });
        },
        extraControls: Column(
          children: [
            const Divider(color: Colors.white12, height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Pixel Scattering Mode",
                        style: GoogleFonts.outfit(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Decrypts scattered stego payloads",
                        style: GoogleFonts.inter(color: Colors.grey, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _decodeUseScattering,
                  activeThumbColor: const Color(0xFF8B5CF6),
                  onChanged: (val) {
                    setState(() {
                      _decodeUseScattering = val;
                      _decodedPayloadResult = null;
                    });
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    ];

    final List<Widget> rightColumnWidgets = [
      // 3. Decrypt Button
      _buildActionButton(
        isLoading: _isDecoding,
        onPressed: _processExtract,
        text: "Extract & Decrypt Payload",
        gradientColors: const [Color(0xFF8B5CF6), Color(0xFF10B981)],
      ),
      // 4. Output Display Panel
      if (_decodedPayloadResult != null) ...[
        const SizedBox(height: 24),
        _buildDecodeResultPanel(),
      ]
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: Container(
          constraints: BoxConstraints(maxWidth: isWide ? 1200 : 600),
          child: isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: leftColumnWidgets,
                      ),
                    ),
                    const SizedBox(width: 28),
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: rightColumnWidgets,
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...leftColumnWidgets,
                    const SizedBox(height: 20),
                    ...rightColumnWidgets,
                  ],
                ),
        ),
      ),
    );
  }

  // ============================================================================
  // TAB 3: Analyze (Visualizer) View UI
  // ============================================================================
  Widget _buildVisualizerView() {
    final screenWidth = MediaQuery.of(context).size.width;
    final bool isWide = screenWidth > 800;

    final List<Widget> leftColumnWidgets = [
      // 1. Pick Visualizer Image
      _buildImagePickerCard(
        title: "Select Image to Analyze",
        subtitle: "Analyze clean cover vs secure stego images.",
        imageFile: _visualSourceImage,
        imageBytes: _visualSourceBytes,
        onGalleryTap: () => _pickImage(2, ImageSource.gallery),
        onCameraTap: () => _pickImage(2, ImageSource.camera),
        onRemoveTap: () {
          setState(() {
            _visualSourceImage = null;
            _visualSourceBytes = null;
            _visualizedBytes = null;
          });
        },
        extraControls: _visualSourceBytes == null && (_encodeSourceBytes != null || _encodedResultBytes != null || _decodeSourceBytes != null)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(color: Colors.white12, height: 24),
                  Text(
                    "Quick Shortcuts:",
                    style: GoogleFonts.outfit(color: Colors.grey, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  if (_encodeSourceBytes != null)
                    ElevatedButton.icon(
                      onPressed: () {
                        setState(() {
                          _visualSourceBytes = _encodeSourceBytes;
                          _visualSourceImage = _encodeSourceImage;
                          _visualizedBytes = null;
                        });
                        _generateBitPlaneVisual();
                      },
                      icon: const Icon(Icons.image_outlined, size: 16),
                      label: const Text("Analyze Hide Cover Image"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white10,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  if (_encodedResultBytes != null) ...[
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: () {
                        setState(() {
                          _visualSourceBytes = _encodedResultBytes;
                          _visualSourceImage = XFile.fromData(_encodedResultBytes!);
                          _visualizedBytes = null;
                        });
                        _generateBitPlaneVisual();
                      },
                      icon: const Icon(Icons.security, size: 16),
                      label: const Text("Analyze Secure Output Image"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white10,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ],
                  if (_decodeSourceBytes != null) ...[
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: () {
                        setState(() {
                          _visualSourceBytes = _decodeSourceBytes;
                          _visualSourceImage = _decodeSourceImage;
                          _visualizedBytes = null;
                        });
                        _generateBitPlaneVisual();
                      },
                      icon: const Icon(Icons.lock_open, size: 16),
                      label: const Text("Analyze Load/Extract Image"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white10,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ],
                ],
              )
            : null,
      ),
      const SizedBox(height: 20),
      
      // 2. Visualizer Controls Card
      if (_visualSourceBytes != null)
        Container(
          decoration: _glowingCardDecoration(color: const Color(0xFF10B981)),
          padding: const EdgeInsets.all(18.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Isolate Bit-Plane Params",
                style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              
              // Channel Dropdown
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("Color Channel:", style: GoogleFonts.inter(color: Colors.grey, fontSize: 14)),
                  DropdownButton<String>(
                    value: _visualChannel,
                    dropdownColor: const Color(0xFF111428),
                    underline: Container(),
                    style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
                    items: <String>['Red', 'Green', 'Blue'].map((String val) {
                      return DropdownMenuItem<String>(
                        value: val,
                        child: Text(val),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _visualChannel = val);
                        _generateBitPlaneVisual();
                      }
                    },
                  ),
                ],
              ),
              const Divider(color: Colors.white10, height: 20),
              
              // Bit Position Slider
              Text(
                "Bit Position: $_visualBitPosition  ${_visualBitPosition == 0 ? '(LSB - Stego Bits)' : _visualBitPosition == 7 ? '(MSB - Contours)' : ''}",
                style: GoogleFonts.inter(color: Colors.grey, fontSize: 14),
              ),
              Slider(
                value: _visualBitPosition.toDouble(),
                min: 0,
                max: 7,
                divisions: 7,
                activeColor: const Color(0xFF10B981),
                inactiveColor: Colors.white10,
                onChanged: (val) {
                  setState(() => _visualBitPosition = val.toInt());
                },
                onChangeEnd: (_) {
                  _generateBitPlaneVisual();
                },
              ),
            ],
          ),
        ),
    ];

    final List<Widget> rightColumnWidgets = [
      // 3. Isolated Plane Result Card
      if (_visualSourceBytes != null) ...[
        Container(
          decoration: _glowingCardDecoration(color: const Color(0xFF10B981)),
          padding: const EdgeInsets.all(18.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "Bit-Plane Visual Result",
                style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              if (_isVisualizing) ...[
                const SizedBox(
                  height: 300,
                  child: Center(
                    child: CircularProgressIndicator(color: Color(0xFF10B981)),
                  ),
                ),
              ] else if (_visualizedBytes != null) ...[
                Container(
                  height: 300,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3), width: 1.5),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      _visualizedBytes!,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  "ℹ️ Steganography sequentially embeds messages at Bit 0 (LSB), creating dense visible noise at the top-left bit-plane. Pixel Scattering spreads this noise uniformly, making visual detection impossible.",
                  style: GoogleFonts.inter(color: Colors.grey, fontSize: 11, height: 1.4),
                ),
              ]
            ],
          ),
        ),
      ] else ...[
        Container(
          height: 250,
          decoration: _glowingCardDecoration(color: Colors.grey),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.insights_outlined, color: Colors.grey, size: 48),
                const SizedBox(height: 12),
                Text(
                  "Load an image or click a shortcut\nto inspect its bit-planes.",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(color: Colors.grey, fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      ]
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: Container(
          constraints: BoxConstraints(maxWidth: isWide ? 1200 : 600),
          child: isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: leftColumnWidgets,
                      ),
                    ),
                    const SizedBox(width: 28),
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: rightColumnWidgets,
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...leftColumnWidgets,
                    const SizedBox(height: 20),
                    ...rightColumnWidgets,
                  ],
                ),
        ),
      ),
    );
  }

  // ============================================================================
  // Custom Card Wrapper UI Builders
  // ============================================================================

  /// Visual container for file/camera upload.
  Widget _buildImagePickerCard({
    required String title,
    required String subtitle,
    required XFile? imageFile,
    required Uint8List? imageBytes,
    required VoidCallback onGalleryTap,
    required VoidCallback onCameraTap,
    required VoidCallback onRemoveTap,
    Widget? extraControls,
  }) {
    final bool isDesktop = _isDesktopPlatform;

    return Container(
      decoration: _glowingCardDecoration(color: const Color(0xFF8B5CF6)),
      padding: const EdgeInsets.all(18.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.outfit(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: GoogleFonts.inter(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 16),
          if (imageBytes != null) ...[
            Stack(
              alignment: Alignment.topRight,
              children: [
                Container(
                  height: 220,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.5), width: 1.5),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      imageBytes,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                IconButton(
                  icon: const CircleAvatar(
                    backgroundColor: Colors.red,
                    radius: 14,
                    child: Icon(Icons.close, color: Colors.white, size: 16),
                  ),
                  onPressed: onRemoveTap,
                ),
              ],
            ),
          ] else ...[
            if (isDesktop) ...[
              InkWell(
                onTap: onGalleryTap,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 120,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A0C16),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.folder_open_outlined, color: Color(0xFF8B5CF6), size: 36),
                      const SizedBox(height: 10),
                      Text(
                        "Select Image File",
                        style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: onGalleryTap,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        height: 110,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A0C16),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.photo_library_outlined, color: Color(0xFF8B5CF6), size: 32),
                            const SizedBox(height: 8),
                            Text("Gallery", style: GoogleFonts.outfit(color: Colors.white)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: InkWell(
                      onTap: onCameraTap,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        height: 110,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A0C16),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.camera_alt_outlined, color: Color(0xFF3B82F6), size: 32),
                            const SizedBox(height: 8),
                            Text("Camera", style: GoogleFonts.outfit(color: Colors.white)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
          // ignore: use_null_aware_elements
          if (extraControls != null) extraControls,
        ],
      ),
    );
  }

  /// Custom Card Wrapper for the Password input field.
  Widget _buildPasswordCard({
    required String title,
    required TextEditingController controller,
    required bool isObscured,
    required VoidCallback onToggleVisibility,
    Widget? extraControls,
  }) {
    return Container(
      decoration: _glowingCardDecoration(color: const Color(0xFF8B5CF6)),
      padding: const EdgeInsets.all(18.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.outfit(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            obscureText: isObscured,
            style: GoogleFonts.inter(color: Colors.white),
            decoration: InputDecoration(
              hintText: "Enter password key...",
              hintStyle: const TextStyle(color: Colors.grey, fontSize: 14),
              filled: true,
              fillColor: const Color(0xFF0A0C16),
              prefixIcon: const Icon(Icons.vpn_key_outlined, color: Colors.grey),
              suffixIcon: IconButton(
                icon: Icon(
                  isObscured ? Icons.visibility : Icons.visibility_off,
                  color: const Color(0xFF8B5CF6),
                ),
                onPressed: onToggleVisibility,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF8B5CF6), width: 1.5),
              ),
            ),
          ),
          // ignore: use_null_aware_elements
          if (extraControls != null) extraControls,
        ],
      ),
    );
  }

  /// Dynamic visual progress bar representing the LSB limit bounds.
  Widget _buildCapacityIndicator(int requiredBytes, bool isOverCapacity) {
    final double percentage = requiredBytes / _maxCapacityBytes;
    final displayPercentage = (percentage * 100).toStringAsFixed(1);
    
    Color indicatorColor;
    if (isOverCapacity) {
      indicatorColor = const Color(0xFFEF4444); // Red
    } else if (percentage > 0.8) {
      indicatorColor = const Color(0xFFF59E0B); // Amber Warning
    } else {
      indicatorColor = const Color(0xFF10B981); // Emerald/Green safe
    }
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "Capacity Calculator:",
              style: GoogleFonts.inter(color: Colors.grey, fontSize: 13),
            ),
            Text(
              "$requiredBytes / $_maxCapacityBytes bytes ($displayPercentage%)",
              style: GoogleFonts.inter(
                color: indicatorColor,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: percentage > 1.0 ? 1.0 : percentage,
            backgroundColor: const Color(0xFF0A0C16),
            valueColor: AlwaysStoppedAnimation<Color>(indicatorColor),
            minHeight: 8,
          ),
        ),
        if (isOverCapacity) ...[
          const SizedBox(height: 8),
          const Text(
            "⚠️ Payload is too large for this image resolution! Pick a larger image or shorten your text.",
            style: TextStyle(color: Colors.red, fontSize: 12),
          ),
        ],
      ],
    );
  }

  /// Reusable Action Button. Adds gradient outlines and disables gracefully.
  Widget _buildActionButton({
    required bool isLoading,
    required VoidCallback? onPressed,
    required String text,
    List<Color> gradientColors = const [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
  }) {
    if (isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: CircularProgressIndicator(color: Color(0xFF8B5CF6)),
        ),
      );
    }
    
    final bool isDisabled = onPressed == null;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: isDisabled
            ? null
            : LinearGradient(colors: gradientColors),
        color: isDisabled ? Colors.grey.withValues(alpha: 0.08) : null,
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(
          text,
          style: GoogleFonts.outfit(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDisabled ? Colors.grey : Colors.white,
          ),
        ),
      ),
    );
  }

  /// Details of stego PNG after successful injection.
  Widget _buildEncodeResultPanel() {
    final bool isDesktop = _isDesktopPlatform;

    return Container(
      decoration: _glowingCardDecoration(color: Colors.teal),
      padding: const EdgeInsets.all(18.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle_outline, color: Colors.teal, size: 28),
              const SizedBox(width: 8),
              Text(
                "Secure Stego Image Generated",
                style: GoogleFonts.outfit(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          Container(
            height: 220,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.teal.withValues(alpha: 0.5), width: 1),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                _encodedResultBytes!,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Shortcut button to analyze
          ElevatedButton.icon(
            onPressed: () => _transferToVisualizer(_encodedResultBytes!, XFile.fromData(_encodedResultBytes!)),
            icon: const Icon(Icons.insights_outlined, size: 16),
            label: const Text("Analyze in Visualizer"),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white10,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
          const SizedBox(height: 12),
          
          if (isDesktop) ...[
            ElevatedButton.icon(
              onPressed: _saveFileToDisk,
              icon: const Icon(Icons.save_alt_outlined, color: Colors.white),
              label: Text(
                "Save Stego Image As...",
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ] else ...[
            ElevatedButton.icon(
              onPressed: _shareResultImage,
              icon: const Icon(Icons.share_outlined, color: Colors.white),
              label: Text(
                "Share Secure Image",
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Extracted secret card panel.
  Widget _buildDecodeResultPanel() {
    final payload = _decodedPayloadResult!;

    return Container(
      decoration: _glowingCardDecoration(color: const Color(0xFF10B981)),
      padding: const EdgeInsets.all(18.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.vpn_key_outlined, color: Color(0xFF10B981), size: 28),
              const SizedBox(width: 8),
              Text(
                payload.isFile ? "Extracted Secret File" : "Decrypted Secret Message",
                style: GoogleFonts.outfit(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          if (payload.isFile) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0C16),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5), width: 1),
              ),
              child: Row(
                children: [
                  const Icon(Icons.insert_drive_file, color: Color(0xFF10B981), size: 36),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          payload.filename!,
                          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "${(payload.fileBytes!.length / 1024).toStringAsFixed(1)} KB",
                          style: GoogleFonts.inter(color: Colors.grey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _saveDecryptedFile,
              icon: Icon(
                _isDesktopPlatform
                    ? Icons.save_alt_outlined
                    : Icons.share_outlined,
                color: Colors.white,
              ),
              label: Text(
                _isDesktopPlatform
                    ? "Save File to Disk..."
                    : "Share File",
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0C16),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5), width: 1),
              ),
              child: SelectableText(
                payload.text!,
                style: GoogleFonts.inter(color: Colors.white, fontSize: 15),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: payload.text!));
                _showSnackBar("Copied to clipboard!", const Color(0xFF10B981));
              },
              icon: const Icon(Icons.copy_all_outlined, color: Colors.white),
              label: Text(
                "Copy to Clipboard",
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0A0C16),
                side: const BorderSide(color: Color(0xFF10B981), width: 1.5),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================================
  // Dialog / SnackBar Toast Helpers
  // ============================================================================

  void _showSnackBar(String message, Color backgroundColor) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: backgroundColor,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _showErrorDialog(String errorMessage) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF111428),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            "Security Notice",
            style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: Text(
            errorMessage,
            style: GoogleFonts.inter(color: Colors.white70),
          ),
          actions: [
            TextButton(
              child: Text(
                "OK",
                style: GoogleFonts.outfit(color: const Color(0xFF8B5CF6), fontWeight: FontWeight.bold),
              ),
              onPressed: () => Navigator.of(context).pop(),
            )
          ],
        );
      },
    );
  }
}
