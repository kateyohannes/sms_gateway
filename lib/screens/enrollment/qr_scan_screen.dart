import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:sms_mobile_gateway/theme/gateway_colors_extension.dart';

/// What an enrollment QR carries. [url] is null when the QR held only a code.
typedef EnrollmentQr = ({String? url, String code});

/// Parses the dashboard's enrollment QR (`smsgw://enroll?url=…&code=…`).
/// A bare 12-character code is accepted too. Returns null for anything else.
EnrollmentQr? parseEnrollmentQr(String raw) {
  final text = raw.trim();
  final uri = Uri.tryParse(text);
  if (uri != null && uri.scheme == 'smsgw' && uri.host == 'enroll') {
    final code = uri.queryParameters['code']?.trim() ?? '';
    final url = uri.queryParameters['url']?.trim() ?? '';
    final validUrl = url.startsWith('http://') || url.startsWith('https://');
    if (!_looksLikeCode(code)) return null;
    return (url: validUrl ? url : null, code: code);
  }
  return _looksLikeCode(text) ? (url: null, code: text) : null;
}

bool _looksLikeCode(String s) => RegExp(r'^[A-Za-z0-9]{4}-?[A-Za-z0-9]{4}-?[A-Za-z0-9]{4}$').hasMatch(s);

/// Full-screen camera that pops with the first valid [EnrollmentQr] it sees.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;
  String? _hint;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final parsed = b.rawValue == null ? null : parseEnrollmentQr(b.rawValue!);
      if (parsed != null) {
        _done = true;
        Navigator.of(context).pop(parsed);
        return;
      }
    }
    setState(() => _hint = 'That QR is not an enrollment code. Use the one in Add device.');
  }

  @override
  Widget build(BuildContext context) {
    final g = context.gateway;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('Scan enrollment QR', style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600)),
        actions: [
          IconButton(
            tooltip: 'Torch',
            icon: const Icon(Icons.flash_on),
            onPressed: () => _controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => _CameraError(error: error),
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: g.statusSuccess, width: 3),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 48,
            child: Text(
              _hint ?? 'Point the camera at the QR code in the dashboard (Add device).',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 14, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError({required this.error});

  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          denied
              ? 'Camera permission is off. Allow it in Android Settings → Apps → SMS Gateway, or type the code instead.'
              : 'Camera unavailable (${error.errorCode.name}). Type the code instead.',
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(fontSize: 14, color: Colors.white),
        ),
      ),
    );
  }
}
