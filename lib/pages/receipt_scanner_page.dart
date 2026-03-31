import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import 'login_page.dart';
import 'history_page.dart';

class ReceiptScannerPage extends StatefulWidget {
  const ReceiptScannerPage({super.key});
  @override
  State<ReceiptScannerPage> createState() => _ReceiptScannerPageState();
}

class _ReceiptScannerPageState extends State<ReceiptScannerPage> {
  String _rawText = '';
  Map<String, String> _extractedData = {};
  bool _loading = false;
  bool _saving = false;
  File? _selectedImage;

  final _firestoreService = FirestoreService();

  Future<void> _pickAndScan(ImageSource source) async {
    final XFile? image = await ImagePicker().pickImage(
      source: source,
      imageQuality: 90,
    );
    if (image == null) return;

    setState(() {
      _loading = true;
      _selectedImage = File(image.path);
      _rawText = '';
      _extractedData = {};
    });

    try {
      final inputImage = InputImage.fromFilePath(image.path);
      final textRecognizer = TextRecognizer();
      final RecognizedText recognized = await textRecognizer.processImage(inputImage);
      textRecognizer.close();

      final extracted = _parseReceiptData(recognized.text);

      setState(() {
        _rawText = recognized.text;
        _extractedData = extracted;
        _loading = false;
      });

      // Auto-save to Firestore
      if (recognized.text.isNotEmpty) {
        setState(() => _saving = true);
        await _firestoreService.saveReceipt(
          extractedData: extracted,
          rawText: recognized.text,
        );
        setState(() => _saving = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.white, size: 18),
                  SizedBox(width: 8),
                  Text("Receipt saved to history"),
                ],
              ),
              backgroundColor: Color(0xFF0A3D91),
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      setState(() {
        _loading = false;
        _saving = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error scanning: $e")),
        );
      }
    }
  }

  Map<String, String> _parseReceiptData(String text) {
    final Map<String, String> data = {};
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

    if (lines.isNotEmpty) data['Store'] = lines.first;

    final dateRegex = RegExp(
      r'\b(\d{1,2}[\/\-\.]\d{1,2}[\/\-\.]\d{2,4}|\d{4}[\/\-\.]\d{1,2}[\/\-\.]\d{1,2})\b',
    );
    final dateMatch = dateRegex.firstMatch(text);
    if (dateMatch != null) data['Date'] = dateMatch.group(0)!;

    final timeRegex = RegExp(r'\b(\d{1,2}:\d{2}(:\d{2})?\s?(AM|PM)?)\b', caseSensitive: false);
    final timeMatch = timeRegex.firstMatch(text);
    if (timeMatch != null) data['Time'] = timeMatch.group(0)!;

    final totalRegex = RegExp(
      r'(total|grand total|amount due|balance due)[^\d]*(\d+[\.,]\d{2})',
      caseSensitive: false,
    );
    final totalMatch = totalRegex.firstMatch(text);
    if (totalMatch != null) data['Total'] = totalMatch.group(2)!;

    final taxRegex = RegExp(r'(tax|vat|gst)[^\d]*(\d+[\.,]\d{2})', caseSensitive: false);
    final taxMatch = taxRegex.firstMatch(text);
    if (taxMatch != null) data['Tax'] = taxMatch.group(2)!;

    final subRegex = RegExp(r'(subtotal|sub-total|sub total)[^\d]*(\d+[\.,]\d{2})', caseSensitive: false);
    final subMatch = subRegex.firstMatch(text);
    if (subMatch != null) data['Subtotal'] = subMatch.group(2)!;

    final payRegex = RegExp(r'(cash|card|visa|mastercard|credit|debit|paypal)', caseSensitive: false);
    final payMatch = payRegex.firstMatch(text);
    if (payMatch != null) data['Payment'] = payMatch.group(0)!.toUpperCase();

    return data;
  }

  void _logout() async {
    await AuthService().logout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
  }

  void _showSourcePicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40, height: 4,
              decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 20),
            const Text("Scan Receipt",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0A3D91))),
            const SizedBox(height: 20),
            _SourceOption(
              icon: Icons.camera_alt,
              label: "Take Photo",
              subtitle: "Use camera to capture receipt",
              onTap: () { Navigator.pop(context); _pickAndScan(ImageSource.camera); },
            ),
            const SizedBox(height: 12),
            _SourceOption(
              icon: Icons.photo_library_outlined,
              label: "Upload from Gallery",
              subtitle: "Choose an existing image",
              onTap: () { Navigator.pop(context); _pickAndScan(ImageSource.gallery); },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A3D91),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text("Receipt Scanner",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
        actions: [
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HistoryPage()),
            ),
            icon: const Icon(Icons.history),
            tooltip: "History",
          ),
          IconButton(
            onPressed: _logout,
            icon: const Icon(Icons.logout),
            tooltip: "Logout",
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ScanCard(onTap: _showSourcePicker),
            const SizedBox(height: 20),

            if (_selectedImage != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.file(_selectedImage!, height: 220, fit: BoxFit.cover),
              ),

            if (_loading || _saving) ...[
              const SizedBox(height: 30),
              Center(
                child: Column(
                  children: [
                    const CircularProgressIndicator(color: Color(0xFF0A3D91)),
                    const SizedBox(height: 12),
                    Text(
                      _loading ? "Extracting data..." : "Saving to history...",
                      style: const TextStyle(color: Color(0xFF0A3D91)),
                    ),
                  ],
                ),
              ),
            ],

            if (_extractedData.isNotEmpty) ...[
              const SizedBox(height: 20),
              const _SectionHeader(title: "Extracted Info", icon: Icons.info_outline),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: Colors.blue.withOpacity(0.08), blurRadius: 12, offset: const Offset(0, 4))],
                ),
                child: Column(
                  children: _extractedData.entries.map((e) => _DataRow(label: e.key, value: e.value)).toList(),
                ),
              ),
            ],

            if (_rawText.isNotEmpty) ...[
              const SizedBox(height: 20),
              const _SectionHeader(title: "Raw Scanned Text", icon: Icons.text_snippet_outlined),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: Colors.blue.withOpacity(0.08), blurRadius: 12, offset: const Offset(0, 4))],
                ),
                child: SelectableText(
                  _rawText,
                  style: const TextStyle(fontSize: 14, height: 1.6, color: Color(0xFF1A1A2E)),
                ),
              ),
            ],

            if (!_loading && !_saving && _rawText.isEmpty && _selectedImage == null) ...[
              const SizedBox(height: 40),
              const _EmptyState(),
            ],

            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}

// ── Sub-widgets ──────────────────────────────────────────────────────────────

class _ScanCard extends StatelessWidget {
  final VoidCallback onTap;
  const _ScanCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0A3D91), Color(0xFF1E88E5)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: const Color(0xFF0A3D91).withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: const Row(
          children: [
            Icon(Icons.document_scanner_outlined, color: Colors.white, size: 32),
            SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Scan Receipt", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                Text("Camera or Gallery", style: TextStyle(color: Colors.white70, fontSize: 13)),
              ],
            ),
            Spacer(),
            Icon(Icons.arrow_forward_ios, color: Colors.white54, size: 18),
          ],
        ),
      ),
    );
  }
}

class _SourceOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  const _SourceOption({required this.icon, required this.label, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFF0A3D91).withOpacity(0.2)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0A3D91).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: const Color(0xFF0A3D91), size: 24),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Color(0xFF0A3D91))),
                Text(subtitle, style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  const _SectionHeader({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF0A3D91), size: 20),
        const SizedBox(width: 8),
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0A3D91))),
      ],
    );
  }
}

class _DataRow extends StatelessWidget {
  final String label;
  final String value;
  const _DataRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.1)))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 14)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF0A3D91))),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(Icons.receipt_long, size: 80, color: const Color(0xFF0A3D91).withOpacity(0.2)),
        const SizedBox(height: 16),
        const Text("No receipt scanned yet",
            style: TextStyle(fontSize: 16, color: Colors.grey, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        const Text("Tap the button above to scan\nor upload a receipt",
            textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Colors.grey)),
      ],
    );
  }
}
