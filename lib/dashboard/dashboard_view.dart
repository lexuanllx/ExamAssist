import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../request/request_model.dart';
import '../../authentication/auth_viewmodel.dart';
import '../../profile/profile_viewmodel.dart';
import '../../request/request_viewmodel.dart';
import '../../voice-to-text/speech_recognition_service.dart';
import '../profile/profile_view.dart';
import '../request/views/request_details_page.dart';
import '../request/views/staff_assignment_page.dart';
import '../../request/utils/request_status.dart';
import '../chat/chat_list_view.dart';
import '../request/views/request_quick_actions.dart';
import '../../qr/qr_scanner_page.dart';
import '../qr/exam_selection_page.dart';

const String kExamId = 'exam001';

// Sprint 3: part of the screen (from the bottom) where swiping changes tab.
const double kTabSwipeZone = 0.5;

const List<String> kCategories = [
  'Question Clarification',
  'Incorrect Examination Question',
  'Missing Examination Paper',
  'Additional Answer Booklet',
  'Washroom Assistance',
  'Other Assistance',
];

class DashboardView extends StatefulWidget {
  final String role;

  const DashboardView({super.key, required this.role});

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  int selectedIndex = 0;

  String searchText = '';
  String selectedCategory = 'All Category';
  String selectedStatus = 'All';

  // Sprint 3: swipe between tabs, search box text, landscape selection.
  final PageController _pageController = PageController();
  final TextEditingController _searchController = TextEditingController();

  // Request shown in the details pane (landscape only).
  RequestModel? _selectedRequest;

  // Distance dragged sideways in the tab swipe zone.
  double _tabDrag = 0;

  final List<String> statusFilters = [
    'All',
    'Pending',
    'Acknowledged',
    'In Progress',
    'Resolved',
    'Escalated',
  ];

  bool get _isChief => widget.role == 'Chief Invigilator';
  bool get _isAssistant => widget.role == 'Assistant Invigilator';
  bool get _isInvigilator => widget.role == 'Invigilator';

  String get _pageTitle {
    switch (selectedIndex) {
      case 1:
        return 'Requests List';
      case 2:
        return 'Chat';
      case 3:
        return 'My Profile';
      default:
        return 'ExamAssist';
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  Color _statusColor(String status) {
    switch (status) {
      case 'Resolved':
        return Colors.green;
      case 'Escalated':
        return Colors.red;
      case 'In Progress':
        return Colors.blue;
      case 'Acknowledged':
        return Colors.orange;
      default:
        return Colors.orange;
    }
  }

  Map<String, List<RequestModel>> _groupByCategory(
    List<RequestModel> requests,
  ) {
    final map = <String, List<RequestModel>>{};

    for (final request in requests) {
      map.putIfAbsent(request.category, () => []).add(request);
    }

    return map;
  }

  // ---------------------------------------------------------------------------
  // Main Build
  // ---------------------------------------------------------------------------

  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isChief && !_isAssistant && !_isInvigilator) {
      return const Scaffold(
        body: Center(child: Text('Account role not assigned.')),
      );
    }

    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    // Sprint 3: swipe left or right to move between the four tabs.
    // The pages themselves do not scroll sideways, so swiping a request row
    // never changes the tab. Tabs change only by swiping in the bottom half
    // of the screen (the transparent zone below).
    final pages = LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (index) {
                if (index != selectedIndex) {
                  setState(() => selectedIndex = index);
                }
              },
              children: [
                _KeepAlive(child: _buildHomeTab(landscape)),
                _KeepAlive(child: _buildRequestsTab(landscape)),
                _KeepAlive(child: _buildChatTab()),
                _KeepAlive(child: _buildProfileTab()),
              ],
            ),

            // Tab swipe zone: bottom half only. Taps and vertical scrolling
            // still reach the page underneath.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: constraints.maxHeight * kTabSwipeZone,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (_) => _tabDrag = 0,
                onHorizontalDragUpdate: (details) =>
                    _tabDrag += details.delta.dx,
                onHorizontalDragEnd: _onTabSwipeEnd,
              ),
            ),
          ],
        );
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_pageTitle),

        actions: [
          // QR Scanner icon (Assistant Invigilator and Invigilator only)
          if (_isAssistant || _isInvigilator)
            IconButton(
              icon: const Icon(Icons.qr_code_scanner),
              tooltip: 'Scan Examination QR Code',
              onPressed: _scanExamQrCode,
            ),

          // Logout button
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () async {
              await context.read<AuthViewModel>().logout();
            },
          ),
        ],
      ),

      // Landscape: navigation rail on the left. Portrait: footer bar below.
      body: Row(
        children: [
          if (landscape) ...[_buildRail(), const VerticalDivider(width: 1)],
          Expanded(key: const ValueKey('dashboard-pages'), child: pages),
        ],
      ),

      bottomNavigationBar: landscape
          ? null
          : NavigationBar(
              selectedIndex: selectedIndex,
              onDestinationSelected: _goToTab,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.assignment_outlined),
                  selectedIcon: Icon(Icons.assignment),
                  label: 'Requests',
                ),
                NavigationDestination(
                  icon: Icon(Icons.chat_bubble_outline),
                  selectedIcon: Icon(Icons.chat_bubble),
                  label: 'Chat',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
    );
  }

  Future<void> _scanExamQrCode() async {
    final String? examId = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const ExamQrScannerPage()),
    );

    if (!mounted || examId == null) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Scanned Examination ID: $examId')));
  }

  // Chief Invigilator View Current Exam Session
  Widget _buildChiefExaminationSessions() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('examinations').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return const Text('Unable to load examination sessions.');
        }

        final examinations = snapshot.data?.docs ?? [];

        if (examinations.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No examination sessions available.'),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Examination Sessions',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            ...examinations.map((exam) {
              final examId = exam.id;
              final data = exam.data();

              final examName =
                  data['examName'] ??
                  data['name'] ??
                  data['subject'] ??
                  'Examination';

              final hall = data['hall'] ?? 'Not provided';

              final date = data['date'] ?? data['examDate'] ?? 'Not provided';

              final time =
                  data['time'] ??
                  data['examTime'] ??
                  data['startTime'] ??
                  'Not provided';

              final assignedStaff = List<String>.from(
                data['invigilatorIds'] ?? [],
              );

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.assignment,
                            color: Colors.blue,
                            size: 28,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              examName.toString(),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      _currentExamDetail(
                        Icons.qr_code,
                        'Examination ID',
                        examId,
                      ),

                      _currentExamDetail(
                        Icons.location_on,
                        'Examination Hall',
                        hall.toString(),
                      ),

                      _currentExamDetail(
                        Icons.calendar_today,
                        'Date',
                        date.toString(),
                      ),

                      _currentExamDetail(
                        Icons.access_time,
                        'Time',
                        time.toString(),
                      ),

                      const Divider(height: 24),

                      // Real-time staff attendance.
                      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: FirebaseFirestore.instance
                            .collection('staffAttendance')
                            .where('examId', isEqualTo: examId)
                            .where('status', isEqualTo: 'Checked In')
                            .snapshots(),
                        builder: (context, attendanceSnapshot) {
                          if (attendanceSnapshot.hasError) {
                            return const Text(
                              'Unable to load staff attendance.',
                            );
                          }

                          if (attendanceSnapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const LinearProgressIndicator();
                          }

                          final checkedInCount =
                              attendanceSnapshot.data?.docs.length ?? 0;

                          final totalStaff = assignedStaff.length;

                          final progress = totalStaff == 0
                              ? 0.0
                              : (checkedInCount / totalStaff).clamp(0.0, 1.0);

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Staff Attendance',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    '$checkedInCount / $totalStaff Checked In',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue,
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 8),

                              LinearProgressIndicator(
                                value: progress,
                                minHeight: 8,
                                borderRadius: BorderRadius.circular(8),
                              ),

                              const SizedBox(height: 12),

                              ...?attendanceSnapshot.data?.docs.map((
                                attendance,
                              ) {
                                final staffData = attendance.data();

                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  leading: const Icon(
                                    Icons.check_circle,
                                    color: Colors.green,
                                  ),
                                  title: Text(
                                    staffData['staffName'] ?? 'Unknown Staff',
                                  ),
                                  subtitle: Text(staffData['role'] ?? 'Staff'),
                                  trailing: const Text(
                                    'Checked In',
                                    style: TextStyle(
                                      color: Colors.green,
                                      fontSize: 12,
                                    ),
                                  ),
                                );
                              }),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Sprint 3: tabs, landscape layout and request gestures
  // ---------------------------------------------------------------------------

  // Finger lifted in the tab swipe zone: swipe left = next tab,
  // swipe right = previous tab.
  void _onTabSwipeEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final farEnough = _tabDrag.abs() > 60 || velocity.abs() > 400;
    final goingNext = _tabDrag != 0 ? _tabDrag < 0 : velocity < 0;

    _tabDrag = 0;

    if (!farEnough) return;

    final target = goingNext ? selectedIndex + 1 : selectedIndex - 1;

    if (target < 0 || target > 3) return;

    _goToTab(target);
  }

  // Footer bar / rail tap: move the PageView to that tab.
  void _goToTab(int index) {
    setState(() => selectedIndex = index);

    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    }
  }

  // Landscape navigation rail (replaces the footer bar).
  Widget _buildRail() {
    return NavigationRail(
      selectedIndex: selectedIndex,
      onDestinationSelected: _goToTab,
      labelType: NavigationRailLabelType.selected,
      destinations: const [
        NavigationRailDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: Text('Home'),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.assignment_outlined),
          selectedIcon: Icon(Icons.assignment),
          label: Text('Requests'),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.chat_bubble_outline),
          selectedIcon: Icon(Icons.chat_bubble),
          label: Text('Chat'),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: Text('Profile'),
        ),
      ],
    );
  }

  // Landscape: request list on the left, request details on the right.
  Widget _twoPane({required Widget list}) {
    return Row(
      children: [
        Expanded(flex: 5, child: list),
        const VerticalDivider(width: 1),
        Expanded(flex: 4, child: _detailsPane()),
      ],
    );
  }

  Widget _detailsPane() {
    final request = _selectedRequest;

    if (request == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.touch_app_outlined, size: 48, color: Colors.grey),
              SizedBox(height: 12),
              Text(
                'Select a request to see its details.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }

    return RequestDetailsPage(
      key: ValueKey(request.id),
      request: request,
      role: widget.role,
      embedded: true,
      onClosed: () => setState(() => _selectedRequest = null),
    );
  }

  // Tap on a request: portrait opens the page, landscape fills the pane.
  void _openRequest(BuildContext context, RequestModel request) {
    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    if (landscape) {
      setState(() => _selectedRequest = request);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RequestDetailsPage(request: request, role: widget.role),
      ),
    );
  }

  // Long press on a request: quick action menu.
  void _showQuickActions(BuildContext context, RequestModel request) {
    showRequestQuickActions(
      context,
      request: request,
      role: widget.role,
      onViewDetails: () => _openRequest(context, request),
    );
  }

  // ---------------------------------------------------------------------------
  // Home Tab
  // ---------------------------------------------------------------------------

  Widget _buildHomeTab(bool landscape) {
    final requestViewModel = context.read<RequestViewModel>();

    // Assistant Invigilators see their submitted requests on Home.
    // Other roles see all active examination requests.
    final uid = FirebaseAuth.instance.currentUser?.uid;

    final stream = requestViewModel.watchActiveRequests(
      examId: kExamId,
      createdByUid: _isAssistant ? uid : null,
      assignedToUid: _isInvigilator ? uid : null,
    );

    final content = StreamBuilder<List<RequestModel>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Failed to load requests.\n${snapshot.error}',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final requests = snapshot.data ?? [];

        return _buildContent(context, requests);
      },
    );

    return landscape ? _twoPane(list: content) : content;
  }

  // Open QR Function
  void _openExamQrCode() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ExamSelectionPage()),
    );
  }

  // ---------------------------------------------------------------------------
  // Requests Tab
  // ---------------------------------------------------------------------------

  Widget _buildRequestsTab(bool landscape) {
    final requestViewModel = context.read<RequestViewModel>();

    final list = StreamBuilder<List<RequestModel>>(
      stream: requestViewModel.watchActiveRequests(examId: kExamId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text('Failed to load requests: ${snapshot.error}'),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final allRequests = snapshot.data ?? [];

        // Category, status and search filtering.
        final filtered = allRequests.where((request) {
          if (selectedCategory != 'All Category' &&
              request.category != selectedCategory) {
            return false;
          }

          if (selectedStatus != 'All' &&
              RequestRules.displayStatus(request) != selectedStatus) {
            return false;
          }

          final query = searchText.trim().toLowerCase();

          if (query.isNotEmpty) {
            final searchable = [
              request.requestCode,
              request.category,
              request.seatNumber,
              request.hall,
              request.description,
            ].join(' ').toLowerCase();

            if (!searchable.contains(query)) {
              return false;
            }
          }

          return true;
        }).toList();

        final searchField = TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Search',
            prefixIcon: const Icon(Icons.search),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
          onChanged: (value) {
            setState(() {
              searchText = value;
            });
          },
        );

        final categoryDropdown = DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: selectedCategory,
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
          ),
          items: [
            const DropdownMenuItem(
              value: 'All Category',
              child: Text('All Category'),
            ),
            ...kCategories.map(
              (category) => DropdownMenuItem(
                value: category,
                child: Text(category, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() {
                selectedCategory = value;
              });
            }
          },
        );

        final statusChips = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: statusFilters.map((status) {
              final selected = selectedStatus == status;

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(
                  label: Text(status),
                  selected: selected,
                  showCheckmark: false,
                  onSelected: (_) {
                    setState(() {
                      selectedStatus = status;
                    });
                  },
                  selectedColor: Colors.blue.shade100,
                  backgroundColor: Colors.grey.shade100,
                  labelStyle: TextStyle(
                    fontSize: 12,
                    color: selected ? Colors.blue.shade900 : Colors.black87,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  ),
                  shape: const StadiumBorder(),
                ),
              );
            }).toList(),
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (landscape)
              // Landscape is short, so search and category share one row.
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Row(
                  children: [
                    Expanded(child: searchField),
                    const SizedBox(width: 8),
                    Expanded(child: categoryDropdown),
                  ],
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                child: searchField,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: categoryDropdown,
              ),
              const SizedBox(height: 12),
            ],

            statusChips,

            if (!landscape) ...[
              const SizedBox(height: 18),

              // Request count.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      selectedStatus == 'All'
                          ? 'All Requests'
                          : '$selectedStatus Requests',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${filtered.length} requests',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Table header.
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(
                        'Request ID ↑',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text(
                        'Hall',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text(
                        'Seat',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Status',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const Divider(height: 12),
            ] else
              const SizedBox(height: 6),

            // Request list.
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('No matching requests found.'))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        return _requestListRow(context, filtered[index]);
                      },
                    ),
            ),
          ],
        );
      },
    );

    return landscape ? _twoPane(list: list) : list;
  }

  // Sprint 3: a request row with swipe gestures (right = acknowledge,
  // left = archive). Long press and tap are handled in the row itself.
  Widget _requestListRow(BuildContext context, RequestModel request) {
    return SwipeableRequest(
      request: request,
      role: widget.role,
      child: _requestListRowBody(context, request),
    );
  }

  Widget _requestListRowBody(BuildContext context, RequestModel request) {
    final status = RequestRules.displayStatus(request);
    final statusColor = _statusColor(status);

    final statusBackground = switch (status) {
      'Resolved' => Colors.green.shade100,
      'In Progress' => Colors.blue.shade100,
      'Escalated' => Colors.red.shade100,
      _ => Colors.orange.shade100,
    };

    // Calculate time since request was created.
    String timeAgo = '';

    final createdAt = request.createdAt?.toDate();

    if (createdAt != null) {
      final difference = DateTime.now().difference(createdAt);

      if (difference.inMinutes < 1) {
        timeAgo = 'Just now';
      } else if (difference.inMinutes < 60) {
        timeAgo = '${difference.inMinutes} min ago';
      } else if (difference.inHours < 24) {
        timeAgo = '${difference.inHours} hr ago';
      } else {
        timeAgo = '${difference.inDays} days ago';
      }
    }

    // Landscape: highlight the request shown in the details pane.
    final selected =
        MediaQuery.of(context).orientation == Orientation.landscape &&
        _selectedRequest?.id == request.id;

    return InkWell(
      onTap: () => _openRequest(context, request),
      onLongPress: () => _showQuickActions(context, request),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.blue.shade50 : null,
          border: const Border(bottom: BorderSide(color: Color(0xFFE0E0E0))),
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    request.requestCode.isNotEmpty
                        ? request.requestCode
                        : 'Code unavailable',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

                Expanded(
                  flex: 1,
                  child: Text(
                    request.hall.isEmpty ? '-' : request.hall,
                    style: const TextStyle(fontSize: 12, color: Colors.blue),
                  ),
                ),

                Expanded(
                  flex: 1,
                  child: Text(
                    request.seatNumber,
                    style: const TextStyle(fontSize: 12, color: Colors.blue),
                  ),
                ),

                Expanded(
                  flex: 2,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: statusBackground,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        status,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 5),

            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${request.category} · $timeAgo',
                style: const TextStyle(fontSize: 10, color: Colors.grey),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _requestCount(String title, int count, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              count.toString(),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Profile Tab
  // ---------------------------------------------------------------------------

  Widget _buildProfileTab() {
    return ChangeNotifierProvider(
      create: (_) => ProfileViewModel(),
      child: const ProfileView(),
    );
  }

  // Chat Tab
  Widget _buildChatTab() {
    return const ChatListView();
  }

  // ---------------------------------------------------------------------------
  // Home Content
  // ---------------------------------------------------------------------------

  Widget _buildContent(BuildContext context, List<RequestModel> requests) {
    final total = requests.length;

    final pending = requests
        .where((r) => RequestRules.displayStatus(r) == 'Pending')
        .length;

    final resolved = requests
        .where((r) => RequestRules.displayStatus(r) == 'Resolved')
        .length;

    final escalated = requests
        .where((r) => RequestRules.displayStatus(r) == 'Escalated')
        .length;

    final grouped = _groupByCategory(requests);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Welcome!', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text(
            widget.role,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: Colors.blue),
          ),
          const SizedBox(height: 20),

          _buildCurrentExaminationCard(),

          // Generate QR Code button (Chief Invigilator only)
          if (_isChief) ...[
            const SizedBox(height: 12),
            _buildChiefExaminationSessions(),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _openExamQrCode,
                icon: const Icon(Icons.qr_code_2),
                label: const Text('Generate Examination QR Code'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],

          const SizedBox(height: 24),

          Text(
            _isChief
                ? 'Examination Overview'
                : _isAssistant
                ? 'My Submitted Requests'
                : 'My Assigned Requests',
            style: Theme.of(context).textTheme.titleLarge,
          ),

          const SizedBox(height: 12),

          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.2,
            children: [
              _summaryCard(
                'Total Requests',
                total,
                Icons.assignment,
                Colors.blue,
              ),
              _summaryCard(
                'Pending',
                pending,
                Icons.pending_actions,
                Colors.orange,
              ),
              _summaryCard(
                'Resolved',
                resolved,
                Icons.check_circle,
                Colors.green,
              ),
              if (_isChief)
                _summaryCard('Escalated', escalated, Icons.warning, Colors.red)
              else
                _summaryCard(
                  'Categories',
                  grouped.length,
                  Icons.category,
                  Colors.purple,
                ),
            ],
          ),

          // Create Request button.
          if (_isAssistant) ...[
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _showRequestFormDialog(context),
                icon: const Icon(Icons.add),
                label: const Text('Create Request'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],

          const SizedBox(height: 28),

          Text(
            'Recent Active Requests',
            style: Theme.of(context).textTheme.titleLarge,
          ),

          const SizedBox(height: 6),

          const Text(
            'Live list of student assistance requests and their status.',
            style: TextStyle(color: Colors.grey),
          ),

          const SizedBox(height: 12),

          if (requests.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No active requests.'),
            )
          else
            ...requests
                .take(5)
                .map((request) => _requestCard(context, request)),

          const SizedBox(height: 24),

          Text(
            'Request Categories',
            style: Theme.of(context).textTheme.titleLarge,
          ),

          const SizedBox(height: 6),

          const Text(
            'Select a category to view its request details.',
            style: TextStyle(color: Colors.grey),
          ),

          const SizedBox(height: 12),

          if (grouped.isEmpty)
            const Text('No categories to show yet.')
          else
            ...grouped.entries.map(
              (entry) => _categoryCard(context, entry.key, entry.value),
            ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildCurrentExaminationCard() {
    final currentUser = FirebaseAuth.instance.currentUser;

    // No logged-in user: hide the card.
    if (currentUser == null) {
      return const SizedBox.shrink();
    }

    // Listen for this staff member's successful check-ins.
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('staffAttendance')
          .where('staffId', isEqualTo: currentUser.uid)
          .snapshots(),
      builder: (context, attendanceSnapshot) {
        if (attendanceSnapshot.hasError) {
          return const SizedBox.shrink();
        }

        if (!attendanceSnapshot.hasData) {
          return const SizedBox.shrink();
        }

        // Only consider successfully checked-in sessions.
        final checkedInRecords = attendanceSnapshot.data!.docs
            .where((doc) => doc.data()['status'] == 'Checked In')
            .toList();

        // Hide the card if the staff member has not checked in.
        if (checkedInRecords.isEmpty) {
          return const SizedBox.shrink();
        }

        // If staff checked into multiple sessions,
        // display the most recently checked-in session.
        checkedInRecords.sort((a, b) {
          final aTime = a.data()['checkInTime'] as Timestamp?;
          final bTime = b.data()['checkInTime'] as Timestamp?;

          return (bTime?.millisecondsSinceEpoch ?? 0).compareTo(
            aTime?.millisecondsSinceEpoch ?? 0,
          );
        });

        final attendanceData = checkedInRecords.first.data();
        final String examId = attendanceData['examId'] ?? '';

        if (examId.isEmpty) {
          return const SizedBox.shrink();
        }

        // Retrieve the examination corresponding to the check-in.
        return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          future: FirebaseFirestore.instance
              .collection('examinations')
              .doc(examId)
              .get(),
          builder: (context, examSnapshot) {
            if (!examSnapshot.hasData || !examSnapshot.data!.exists) {
              return const SizedBox.shrink();
            }

            final examData = examSnapshot.data!.data()!;

            final String examName =
                examData['examName'] ??
                examData['name'] ??
                examData['subject'] ??
                'Examination';

            final String hall = examData['hall'] ?? 'Not provided';

            final String date = _formatExamValue(
              examData['date'] ?? examData['examDate'],
            );

            final String time = _formatExamValue(
              examData['time'] ?? examData['examTime'] ?? examData['startTime'],
            );

            return Card(
              elevation: 3,
              margin: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.assignment,
                          color: Colors.blue,
                          size: 26,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Current Examination',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const Icon(Icons.check_circle, color: Colors.green),
                      ],
                    ),

                    const Divider(height: 24),

                    Text(
                      examName,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 14),

                    _currentExamDetail(Icons.qr_code, 'Examination ID', examId),

                    _currentExamDetail(
                      Icons.location_on,
                      'Examination Hall',
                      hall,
                    ),

                    _currentExamDetail(Icons.calendar_today, 'Date', date),

                    _currentExamDetail(Icons.access_time, 'Time', time),

                    const SizedBox(height: 10),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _formatExamValue(dynamic value) {
    if (value == null) return 'Not provided';

    if (value is Timestamp) {
      return value.toDate().toLocal().toString().split('.')[0];
    }

    return value.toString();
  }

  Widget _currentExamDetail(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: Colors.grey),
          const SizedBox(width: 10),
          SizedBox(
            width: 125,
            child: Text(label, style: const TextStyle(color: Colors.grey)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Examination Information
  // ---------------------------------------------------------------------------

  Widget _examInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Colors.blueGrey),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Summary Card
  // ---------------------------------------------------------------------------

  Widget _summaryCard(String title, int value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text(
            value.toString(),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: const TextStyle(fontSize: 12),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Request Card
  // ---------------------------------------------------------------------------

  // Sprint 3: tap opens the details, long press opens the quick actions.
  Widget _requestCard(BuildContext context, RequestModel request) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openRequest(context, request),
      onLongPress: () => _showQuickActions(context, request),
      child: _requestCardBody(context, request),
    );
  }

  Widget _requestCardBody(BuildContext context, RequestModel request) {
    final status = RequestRules.displayStatus(request);
    final statusColor = _statusColor(status);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    request.category,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            Text('Seat Number: ${request.seatNumber}'),

            const SizedBox(height: 5),

            Text(request.description),

            if (request.response.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                'Response: ${request.response}',
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
            ],

            const SizedBox(height: 12),

            Row(
              children: [
                const Icon(Icons.person_outline, size: 17, color: Colors.grey),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Assigned to: ${request.assignedToName ?? 'Handled by Assistant Invigilator'}',
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ),
              ],
            ),

            // Assistant Invigilator can edit and archive.
            if (_isAssistant) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          _showRequestFormDialog(context, existing: request),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmArchive(context, request),
                      icon: const Icon(Icons.archive_outlined),
                      label: const Text('Archive'),
                    ),
                  ),
                ],
              ),
            ],

            // Invigilator can respond to assigned requests.
            if (_isInvigilator &&
                request.assignedTo == FirebaseAuth.instance.currentUser?.uid &&
                RequestRules.displayStatus(request) != 'Resolved') ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _showRespondDialog(context, request),
                  icon: const Icon(Icons.reply),
                  label: const Text('Respond to Request'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Category Card
  // ---------------------------------------------------------------------------

  Widget _categoryCard(
    BuildContext context,
    String name,
    List<RequestModel> items,
  ) {
    final pending = items
        .where((r) => RequestRules.displayStatus(r) != 'Resolved')
        .length;

    final resolved = items
        .where((r) => RequestRules.displayStatus(r) == 'Resolved')
        .length;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: CircleAvatar(
          backgroundColor: Colors.blue.shade50,
          child: const Icon(Icons.assignment_outlined, color: Colors.blue),
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Total: ${items.length}'),
              const SizedBox(height: 4),
              Text('Pending: $pending  |  Resolved: $resolved'),
            ],
          ),
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () => _showCategoryDetails(context, name, items),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Request Form Dialog
  // ---------------------------------------------------------------------------

  void _showRequestFormDialog(BuildContext context, {RequestModel? existing}) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return RequestFormDialog(existing: existing, examId: kExamId);
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Archive Dialog
  // ---------------------------------------------------------------------------

  void _confirmArchive(BuildContext context, RequestModel request) {
    final requestViewModel = context.read<RequestViewModel>();
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Archive Request'),
          content: Text(
            'Archive the request for seat ${request.seatNumber}? '
            'It will be removed from the active list but kept in the records.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final success = await requestViewModel.archiveRequest(
                  request.id,
                );

                if (!dialogContext.mounted) return;

                Navigator.pop(dialogContext);

                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      success
                          ? 'Request archived.'
                          : requestViewModel.errorMessage ??
                                'Failed to archive request.',
                    ),
                  ),
                );
              },
              child: const Text('Archive'),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Respond Dialog
  // ---------------------------------------------------------------------------

  void _showRespondDialog(BuildContext context, RequestModel request) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return RespondDialog(request: request);
      },
    );
  }

  void _showRequestDetails(BuildContext context, RequestModel request) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Request Details'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  request.category,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                Text('Request ID: ${request.id}'),
                Text('Hall: ${request.hall}'),
                Text('Seat: ${request.seatNumber}'),
                Text('Status: ${RequestRules.displayStatus(request)}'),
                const SizedBox(height: 12),
                const Text(
                  'Description',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 5),
                Text(request.description),
                if (request.response.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Response',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(request.response),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Category Details Dialog
  // ---------------------------------------------------------------------------

  void _showCategoryDetails(
    BuildContext context,
    String name,
    List<RequestModel> items,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(name),
          content: SizedBox(
            width: double.maxFinite,
            child: items.isEmpty
                ? const Text('No requests available.')
                : ListView(
                    shrinkWrap: true,
                    children: items.map((request) {
                      return Card(
                        child: ListTile(
                          title: Text(
                            'Seat ${request.seatNumber}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 5),
                              Text(request.description),
                              const SizedBox(height: 5),
                              Text(
                                RequestRules.displayStatus(request),
                                style: TextStyle(
                                  color: _statusColor(
                                    RequestRules.displayStatus(request),
                                  ),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}

// =============================================================================
// REQUEST FORM DIALOG
// =============================================================================

class RequestFormDialog extends StatefulWidget {
  final RequestModel? existing;
  final String examId;

  const RequestFormDialog({super.key, this.existing, required this.examId});

  @override
  State<RequestFormDialog> createState() => _RequestFormDialogState();
}

class _RequestFormDialogState extends State<RequestFormDialog> {
  late final TextEditingController seatController;
  late final TextEditingController descriptionController;

  late String selectedCategory;

  bool isSubmitting = false;

  // Speech recognition state for the Description field.
  final SpeechRecognitionService _speechService =
      SpeechRecognitionService.instance;
  bool _isListening = false;
  String _speechBaseText = '';

  @override
  void initState() {
    super.initState();

    seatController = TextEditingController(
      text: widget.existing?.seatNumber ?? '',
    );

    descriptionController = TextEditingController(
      text: widget.existing?.description ?? '',
    );

    selectedCategory = widget.existing?.category ?? kCategories.first;

    if (!kCategories.contains(selectedCategory)) {
      selectedCategory = kCategories.first;
    }
  }

  @override
  void dispose() {
    _speechService.stopListening();
    seatController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  Future<void> _toggleSpeechInput() async {
    if (isSubmitting) return;

    if (_isListening) {
      await _speechService.stopListening();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    _speechBaseText = descriptionController.text.trimRight();

    try {
      final available = await _speechService.startListening(
        onResult: (recognizedText, isFinal) {
          if (!mounted) return;

          final spokenText = recognizedText.trim();
          if (spokenText.isEmpty) return;

          final separator = _speechBaseText.isEmpty ? '' : ' ';
          final updatedText = '$_speechBaseText$separator$spokenText';

          descriptionController.value = TextEditingValue(
            text: updatedText,
            selection: TextSelection.collapsed(offset: updatedText.length),
          );

          if (isFinal) {
            _speechBaseText = updatedText;
          }
        },
        onStatus: (status) {
          if (!mounted) return;
          final listening = status == 'listening';
          setState(() => _isListening = listening);
        },
        onError: (message) {
          if (!mounted) return;
          setState(() => _isListening = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Speech recognition error: $message')),
          );
        },
      );

      if (!mounted) return;

      if (!available) {
        setState(() => _isListening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Speech recognition is unavailable. Check microphone permission and Google speech services on this device.',
            ),
          ),
        );
        return;
      }

      setState(() => _isListening = true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isListening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to start microphone: $error')),
      );
    }
  }

  Future<void> _submit() async {
    final seat = seatController.text.trim();
    final description = descriptionController.text.trim();

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    if (seat.isEmpty || description.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Please enter both seat number and description.'),
        ),
      );
      return;
    }

    setState(() {
      isSubmitting = true;
    });

    final requestViewModel = context.read<RequestViewModel>();
    final isEditing = widget.existing != null;

    bool success = false;
    RequestModel? createdRequest;

    if (isEditing) {
      // Existing request: update it normally.
      success = await requestViewModel.updateRequest(widget.existing!.id, {
        'category': selectedCategory,
        'seatNumber': seat,
        'description': description,
      });
    } else {
      // New request: retrieve the complete created request.
      createdRequest = await requestViewModel.createRequest(
        examId: widget.examId,
        category: selectedCategory,
        seatNumber: seat,
        description: description,
      );

      success = createdRequest != null;
    }

    if (!mounted) return;

    final errorMessage = requestViewModel.errorMessage;

    // Close the Create/Edit Request dialog.
    navigator.pop();

    // Automatically open Staff Assignment page only when
    // Question Clarification has been successfully assigned.
    if (success &&
        createdRequest != null &&
        createdRequest.category == 'Question Clarification' &&
        createdRequest.assignedTo != null &&
        createdRequest.assignedTo!.isNotEmpty) {
      navigator.push(
        MaterialPageRoute(
          builder: (_) => StaffAssignmentPage(request: createdRequest!),
        ),
      );

      return;
    }

    // Normal success/error message for other situations.
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          success
              ? (isEditing
                    ? 'Request updated.'
                    : 'Request created successfully.')
              : errorMessage ?? 'Failed to save request.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;

    return AlertDialog(
      title: Text(isEditing ? 'Edit Request' : 'Create Request'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Category'),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: selectedCategory,
              items: kCategories.map((category) {
                return DropdownMenuItem<String>(
                  value: category,
                  child: Text(
                    category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: isSubmitting
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() {
                          selectedCategory = value;
                        });
                      }
                    },
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: seatController,
              enabled: !isSubmitting,
              decoration: const InputDecoration(
                labelText: 'Seat Number',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descriptionController,
              enabled: !isSubmitting,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Description',
                hintText: 'Describe the request or tap the microphone to speak',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _isListening
                      ? 'Stop voice input'
                      : 'Start voice input',
                  onPressed: isSubmitting ? null : _toggleSpeechInput,
                  icon: Icon(
                    _isListening ? Icons.stop_circle : Icons.mic,
                    color: _isListening ? Colors.red : Colors.blue,
                  ),
                ),
              ),
            ),
            if (_isListening) ...[
              const SizedBox(height: 6),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.mic, size: 14, color: Colors.red),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Listening... Speak clearly. Tap the microphone to stop.',
                      style: TextStyle(fontSize: 11, color: Colors.red),
                      softWrap: true,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: isSubmitting ? null : _submit,
          child: isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(isEditing ? 'Save' : 'Send'),
        ),
      ],
    );
  }
}

// =============================================================================
// RESPOND DIALOG
// =============================================================================

class RespondDialog extends StatefulWidget {
  final RequestModel request;

  const RespondDialog({super.key, required this.request});

  @override
  State<RespondDialog> createState() => _RespondDialogState();
}

class _RespondDialogState extends State<RespondDialog> {
  late final TextEditingController responseController;

  bool isSubmitting = false;

  @override
  void initState() {
    super.initState();
    responseController = TextEditingController();
  }

  @override
  void dispose() {
    responseController.dispose();
    super.dispose();
  }

  Future<void> submitResponse() async {
    final text = responseController.text.trim();

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    if (text.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Please enter a response.')),
      );
      return;
    }

    setState(() {
      isSubmitting = true;
    });

    final requestViewModel = context.read<RequestViewModel>();

    final success = await requestViewModel.respondToRequest(
      widget.request.id,
      text,
    );

    if (!mounted) return;

    final errorMessage = requestViewModel.errorMessage;

    navigator.pop();

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Response submitted.'
              : errorMessage ?? 'Failed to submit response.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;

    return AlertDialog(
      title: const Text('Respond to Request'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              request.category,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text('Seat Number: ${request.seatNumber}'),
            const SizedBox(height: 8),
            Text(request.description),
            const SizedBox(height: 16),
            const Text('Response / Instructions'),
            const SizedBox(height: 8),
            TextField(
              controller: responseController,
              enabled: !isSubmitting,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Enter your response...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: isSubmitting ? null : submitResponse,
          child: isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Submit Response'),
        ),
      ],
    );
  }
}

// =============================================================================
// KEEP-ALIVE (keeps each tab's state while swiping between tabs)
// =============================================================================

class _KeepAlive extends StatefulWidget {
  final Widget child;

  const _KeepAlive({required this.child});

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
