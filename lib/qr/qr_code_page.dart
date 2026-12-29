
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

class ExamQrCodePage extends StatelessWidget {
  final String examId;
  final String examName;
  final String hall;

  const ExamQrCodePage({
    super.key,
    required this.examId,
    required this.examName,
    required this.hall,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Examination QR Code'),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                examName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 8),

              Text('Hall: $hall'),

              const SizedBox(height: 30),

              QrImageView(
                data: examId,
                version: QrVersions.auto,
                size: 250,
                backgroundColor: Colors.white,
              ),

              const SizedBox(height: 20),

              Text('Examination ID: $examId'),

              const SizedBox(height: 12),

              const Text(
                'Scan this QR code to retrieve '
                'the examination session.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
