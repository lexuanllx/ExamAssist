
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/request_model.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../../viewmodels/profile_viewmodel.dart';
import '../../viewmodels/request_viewmodel.dart';
import '../profile/profile_view.dart';
import '../requests/request_details_page.dart';
import '../requests/staff_assignment_page.dart';
import 'dart:async';
import '../../utils/request_status.dart';

const String kExamId = 'exam001';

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

  const DashboardView({
    super.key,
    required this.role,
  });

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  int selectedIndex = 0;

  String searchText = '';
  String selectedCategory = 'All Category';
  String selectedStatus = 'All';

  final List<String> statusFilters = [
    'All',
    'Pending',
    'Acknowledged',
    'In Progress',
    'Resolved',
    'Escalated'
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isChief && !_isAssistant && !_isInvigilator) {
      return const Scaffold(
        body: Center(
          child: Text('Account role not assigned.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_pageTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () async {
              await context.read<AuthViewModel>().logout();
            },
          ),
        ],
      ),

      // Three main pages.
      body: IndexedStack(
      index: selectedIndex,
      children: [
        _buildHomeTab(),
        _buildRequestsTab(),
        _buildChatTab(),
        _buildProfileTab(),
      ],
    ),

    bottomNavigationBar: NavigationBar(
      selectedIndex: selectedIndex,
      onDestinationSelected: (index) {
        setState(() {
          selectedIndex = index;
        });
      },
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

  // ---------------------------------------------------------------------------
  // Home Tab
  // ---------------------------------------------------------------------------

  Widget _buildHomeTab() {
    final requestViewModel = context.read<RequestViewModel>();

    // Assistant Invigilators see their submitted requests on Home.
    // Other roles see all active examination requests.
    final uid = FirebaseAuth.instance.currentUser?.uid;

    final stream = requestViewModel.watchActiveRequests(
      examId: kExamId,
      createdByUid: _isAssistant ? uid : null,
      assignedToUid: _isInvigilator ? uid : null,
    );

    return StreamBuilder<List<RequestModel>>(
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
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final requests = snapshot.data ?? [];

        return _buildContent(context, requests);
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Requests Tab
  // ---------------------------------------------------------------------------

  
  Widget _buildRequestsTab() {
    final requestViewModel = context.read<RequestViewModel>();

    return StreamBuilder<List<RequestModel>>(
      stream: requestViewModel.watchActiveRequests(
        examId: kExamId,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text('Failed to load requests: ${snapshot.error}'),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final allRequests = snapshot.data ?? [];

        // Category filtering.
        var filtered = allRequests.where((request) {
          if (selectedCategory != 'All Category' &&
              request.category != selectedCategory) {
            return false;
          }

          // Status filtering.
          if (selectedStatus != 'All' &&
              RequestRules.displayStatus(request) != selectedStatus) {
            return false;
          }

          // Search filtering.
          // Search filtering.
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

        return Column(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Search field.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: 'Search',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                        ),
                      ),
                      onChanged: (value) {
                        setState(() {
                          searchText = value;
                        });
                      },
                    ),
                  ),

                  // Category dropdown.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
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
                            child: Text(
                              category,
                              overflow: TextOverflow.ellipsis,
                            ),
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
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Status filter tabs.
                  SingleChildScrollView(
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
                              color: selected
                                  ? Colors.blue.shade900
                                  : Colors.black87,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                            shape: const StadiumBorder(),
                          ),
                        );
                      }).toList(),
                    ),
                  ),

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
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Table header.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: const [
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

                  // Request list.
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(
                            child: Text('No matching requests found.'),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final request = filtered[index];

                              return _requestListRow(
                                context,
                                request,
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _requestListRow(
    BuildContext context,
    RequestModel request,
    
  ) {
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

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RequestDetailsPage(
              request: request,
              role: widget.role,
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: Color(0xFFE0E0E0),
            ),
          ),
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
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.blue,
                    ),
                  ),
                ),

                Expanded(
                  flex: 1,
                  child: Text(
                    request.seatNumber,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.blue,
                    ),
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
                style: const TextStyle(
                  fontSize: 10,
                  color: Colors.grey,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _requestCount(
    String title,
    int count,
    Color color,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 5,
          vertical: 12,
        ),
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

  //Chat Tab
  Widget _buildChatTab() {
    return const Center(
      child: Text('Chat feature coming soon'),
    );
  }

  // ---------------------------------------------------------------------------
  // Home Content
  // ---------------------------------------------------------------------------

  Widget _buildContent(
    BuildContext context,
    List<RequestModel> requests,
  ) {
    final total = requests.length;

    final pending =
        requests.where((r) => r.status == 'Pending').length;

    final resolved =
        requests.where((r) => r.status == 'Resolved').length;

    final escalated =
        requests.where((r) => r.status == 'Escalated').length;

    final grouped = _groupByCategory(requests);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Welcome!',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 6),
          Text(
            widget.role,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.blue,
                ),
          ),
          const SizedBox(height: 20),

          _examinationInfoCard(),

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
                _summaryCard(
                  'Escalated',
                  escalated,
                  Icons.warning,
                  Colors.red,
                )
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
            ...requests.take(5).map(
                  (request) => _requestCard(context, request),
                ),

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
              (entry) => _categoryCard(
                context,
                entry.key,
                entry.value,
              ),
            ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Examination Information
  // ---------------------------------------------------------------------------

  Widget _examinationInfoCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Current Examination',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            _examInfoRow(
              Icons.location_on_outlined,
              'Examination Hall',
              'N28, Level 2, Hall A',
            ),
            _examInfoRow(
              Icons.calendar_today_outlined,
              'Date',
              '18 November 2026',
            ),
            _examInfoRow(
              Icons.access_time,
              'Time',
              '9:00 AM - 12:00 PM',
            ),
            _examInfoRow(
              Icons.book_outlined,
              'Subject',
              'Data Structures and Algorithms',
            ),
          ],
        ),
      ),
    );
  }

  Widget _examInfoRow(
    IconData icon,
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 20,
            color: Colors.blueGrey,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                  ),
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

  Widget _summaryCard(
    String title,
    int value,
    IconData icon,
    Color color,
  ) {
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
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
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

  Widget _requestCard(
    BuildContext context,
    RequestModel request,
  ) {
    final statusColor = _statusColor(request.status);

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
                    request.status,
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
                style: const TextStyle(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],

            const SizedBox(height: 12),

            Row(
              children: [
                const Icon(
                  Icons.person_outline,
                  size: 17,
                  color: Colors.grey,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Assigned to: ${request.assignedToName ?? 'Handled by Assistant Invigilator'}',
                    style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 13,
                    ),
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
                      onPressed: () => _showRequestFormDialog(
                        context,
                        existing: request,
                      ),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmArchive(
                        context,
                        request,
                      ),
                      icon: const Icon(Icons.archive_outlined),
                      label: const Text('Archive'),
                    ),
                  ),
                ],
              ),
            ],

            // Invigilator can respond to assigned requests.
            if (_isInvigilator &&
                request.assignedTo ==
                    FirebaseAuth.instance.currentUser?.uid &&
                request.status != 'Resolved') ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _showRespondDialog(
                    context,
                    request,
                  ),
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
    final pending =
        items.where((r) => r.status != 'Resolved').length;

    final resolved =
        items.where((r) => r.status == 'Resolved').length;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: CircleAvatar(
          backgroundColor: Colors.blue.shade50,
          child: const Icon(
            Icons.assignment_outlined,
            color: Colors.blue,
          ),
        ),
        title: Text(
          name,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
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
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 16,
        ),
        onTap: () => _showCategoryDetails(
          context,
          name,
          items,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Request Form Dialog
  // ---------------------------------------------------------------------------

  void _showRequestFormDialog(
    BuildContext context, {
    RequestModel? existing,
  }) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return RequestFormDialog(
          existing: existing,
          examId: kExamId,
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Archive Dialog
  // ---------------------------------------------------------------------------

  void _confirmArchive(
    BuildContext context,
    RequestModel request,
  ) {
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
                final success =
                    await requestViewModel.archiveRequest(request.id);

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

  void _showRespondDialog(
    BuildContext context,
    RequestModel request,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return RespondDialog(request: request);
      },
    );
  }


  void _showRequestDetails(
    BuildContext context,
    RequestModel request,
  ) {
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
                Text('Status: ${request.status}'),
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
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 5),
                              Text(request.description),
                              const SizedBox(height: 5),
                              Text(
                                request.status,
                                style: TextStyle(
                                  color: _statusColor(request.status),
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

  const RequestFormDialog({
    super.key,
    this.existing,
    required this.examId,
  });

  @override
  State<RequestFormDialog> createState() =>
      _RequestFormDialogState();
}

class _RequestFormDialogState extends State<RequestFormDialog> {
  late final TextEditingController seatController;
  late final TextEditingController descriptionController;

  late String selectedCategory;

  bool isSubmitting = false;

  @override
  void initState() {
    super.initState();

    seatController = TextEditingController(
      text: widget.existing?.seatNumber ?? '',
    );

    descriptionController = TextEditingController(
      text: widget.existing?.description ?? '',
    );

    selectedCategory =
        widget.existing?.category ?? kCategories.first;

    if (!kCategories.contains(selectedCategory)) {
      selectedCategory = kCategories.first;
    }
  }

  @override
  void dispose() {
    seatController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  
  Future<void> _submit() async {
    final seat = seatController.text.trim();
    final description = descriptionController.text.trim();

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    if (seat.isEmpty || description.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Please enter both seat number and description.',
          ),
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
      success = await requestViewModel.updateRequest(
        widget.existing!.id,
        {
          'category': selectedCategory,
          'seatNumber': seat,
          'description': description,
        },
      );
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
          builder: (_) => StaffAssignmentPage(
            request: createdRequest!,
          ),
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
      title: Text(
        isEditing ? 'Edit Request' : 'Create Request',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Category'),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: selectedCategory,
              items: kCategories.map((category) {
                return DropdownMenuItem(
                  value: category,
                  child: Text(category),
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
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
              ),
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
              decoration: const InputDecoration(
                labelText: 'Description',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: isSubmitting
              ? null
              : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: isSubmitting ? null : _submit,
          child: isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : Text(isEditing ? 'Save' : 'Submit'),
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

  const RespondDialog({
    super.key,
    required this.request,
  });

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
        const SnackBar(
          content: Text('Please enter a response.'),
        ),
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
              style: const TextStyle(
                fontWeight: FontWeight.bold,
              ),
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
          onPressed: isSubmitting
              ? null
              : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: isSubmitting ? null : submitResponse,
          child: isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Text('Submit Response'),
        ),
      ],
    );
  }
}