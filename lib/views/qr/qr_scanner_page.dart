
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ExamQrScannerPage extends StatefulWidget {
  const ExamQrScannerPage({super.key});

  @override
  State<ExamQrScannerPage> createState() =>
      _ExamQrScannerPageState();
}

class _ExamQrScannerPageState extends State<ExamQrScannerPage> {
  final MobileScannerController _scannerController =
      MobileScannerController();

  bool _isProcessing = false;
  String? _errorMessage;

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessing) return;

    final String? scannedValue =
        capture.barcodes.firstOrNull?.rawValue;

    if (scannedValue == null || scannedValue.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Invalid QR code. Please scan again.';
      });
      return;
    }

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    await _scannerController.stop();

    await _validateExamination(scannedValue.trim());
  }

  Future<void> _validateExamination(String examId) async {
    try {
      // 1. Get the currently logged-in user.
      final currentUser = FirebaseAuth.instance.currentUser;

      if (currentUser == null) {
        throw Exception('Please log in before scanning the QR code.');
      }

      final String staffId = currentUser.uid;

      // 2. Retrieve the examination document.
      final examRef = FirebaseFirestore.instance
          .collection('examinations')
          .doc(examId);

      final examSnapshot = await examRef.get();

      if (!examSnapshot.exists) {
        throw Exception('Examination session not found.');
      }

      final examData = examSnapshot.data()!;

      // 3. Check whether the staff member is assigned.
      final List<dynamic> assignedStaff =
          examData['invigilatorIds'] ?? [];

      if (!assignedStaff.contains(staffId)) {
        throw Exception(
          'You are not assigned to this examination session.',
        );
      }

      // 4. Retrieve the staff profile.
      final userSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(staffId)
          .get();

      if (!userSnapshot.exists) {
        throw Exception('Staff profile not found.');
      }

      final userData = userSnapshot.data()!;

      final String staffName =
          userData['name'] ?? 'Unknown Staff';

      final String role = userData['role'] ?? '';

      if (role != 'Invigilator' &&
          role != 'Assistant Invigilator') {
        throw Exception(
          'Only Invigilators and Assistant Invigilators '
          'can check in.',
        );
      }

      if (!mounted) return;

      // 5. Open the examination confirmation page.
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => ExamCheckInPage(
            examId: examId,
            examData: examData,
            staffId: staffId,
            staffName: staffName,
            role: role,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isProcessing = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });

      await _scannerController.start();
    }
  }

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Examination QR Code'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on),
            onPressed: () {
              _scannerController.toggleTorch();
            },
          ),
          IconButton(
            icon: const Icon(Icons.cameraswitch),
            onPressed: () {
              _scannerController.switchCamera();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 24),

          const Text(
            'Scan Your Examination QR Code',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Place the examination QR code inside the '
              'scanning frame to retrieve your examination session.',
              textAlign: TextAlign.center,
            ),
          ),

          const SizedBox(height: 30),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    MobileScanner(
                      controller: _scannerController,
                      onDetect: _onDetect,
                    ),

                    Container(
                      width: 250,
                      height: 250,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Colors.blue,
                          width: 4,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),

                    if (_isProcessing)
                      Container(
                        color: Colors.black54,
                        child: const Center(
                          child: CircularProgressIndicator(
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),

          if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
            ),

          const Padding(
            padding: EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.qr_code_scanner, color: Colors.blue),
                SizedBox(width: 8),
                Text('Align the QR code within the frame'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// Examination details and attendance confirmation page.
class ExamCheckInPage extends StatefulWidget {
  final String examId;
  final Map<String, dynamic> examData;
  final String staffId;
  final String staffName;
  final String role;

  const ExamCheckInPage({
    super.key,
    required this.examId,
    required this.examData,
    required this.staffId,
    required this.staffName,
    required this.role,
  });

  @override
  State<ExamCheckInPage> createState() =>
      _ExamCheckInPageState();
}

class _ExamCheckInPageState extends State<ExamCheckInPage> {
  bool _isCheckingIn = false;
  bool _isCheckedIn = false;

  String _getExamField(List<String> fieldNames) {
    for (final field in fieldNames) {
      final value = widget.examData[field];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }

    return 'Not provided';
  }


  Future<void> _checkIn() async {
    if (_isCheckingIn || _isCheckedIn) return;

    setState(() {
      _isCheckingIn = true;
    });

    try {
      final attendanceRef = FirebaseFirestore.instance
          .collection('staffAttendance')
          .doc('${widget.examId}_${widget.staffId}');

      final result = await FirebaseFirestore.instance
          .runTransaction<bool>((transaction) async {
        final attendanceSnapshot =
            await transaction.get(attendanceRef);

        // Prevent duplicate check-in.
        if (attendanceSnapshot.exists) {
          return false;
        }

        transaction.set(attendanceRef, {
          'examId': widget.examId,
          'staffId': widget.staffId,
          'staffName': widget.staffName,
          'role': widget.role,
          'status': 'Checked In',
          'checkInTime': FieldValue.serverTimestamp(),
        });

        return true;
      });

      if (!mounted) return;

      if (!result) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'You have already checked in for this examination.',
            ),
          ),
        );
        return;
      }

      // Successfully checked in.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Attendance recorded successfully!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );

      // Automatically return to Dashboard.
      Navigator.of(context).popUntil((route) => route.isFirst);

    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Check-in failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingIn = false;
        });
      }
    }
  }


  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final examName = _getExamField([
      'examName',
      'name',
      'subject',
    ]);

    final examDate = _getExamField([
      'date',
      'examDate',
    ]);

    final examTime = _getExamField([
      'time',
      'examTime',
      'startTime',
    ]);

    final hall = _getExamField(['hall']);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Examination Details'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.assignment_turned_in,
              size: 65,
              color: Colors.blue,
            ),

            const SizedBox(height: 16),

            const Text(
              'Examination Session Found',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 24),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _detailRow('Exam ID', widget.examId),
                    const Divider(),
                    _detailRow('Exam Name', examName),
                    _detailRow('Date', examDate),
                    _detailRow('Time', examTime),
                    _detailRow('Hall', hall),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Staff Information',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _detailRow('Name', widget.staffName),
                    _detailRow('Role', widget.role),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 30),

            ElevatedButton.icon(
              onPressed: _isCheckingIn || _isCheckedIn
                  ? null
                  : _checkIn,
              icon: Icon(
                _isCheckedIn
                    ? Icons.check_circle
                    : Icons.login,
              ),
              label: Text(
                _isCheckedIn
                    ? 'Attendance Confirmed'
                    : _isCheckingIn
                        ? 'Checking In...'
                        : 'Confirm Check In',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),

            if (_isCheckedIn) ...[
              const SizedBox(height: 12),
              const Text(
                'Your attendance has been recorded successfully.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.green),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
