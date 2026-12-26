import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../models/reminder_time.dart';
import '../services/auth_service.dart';
import '../services/health_api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import 'notifications_screen.dart';
import 'prescription/add_prescription_sheet.dart';

/// One message the assistant popup can show.
class _AssistantMessage {
  final String title;
  final String text;
  final int tabIndex; // which bottom tab the pointer aims at (0 to 3)

  const _AssistantMessage({
    required this.title,
    required this.text,
    required this.tabIndex,
  });
}

/// The little triangle under the popup, pointing at a bottom tab.
class _TailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.authService,
    this.api,
    this.onTabSelected,
  });

  final AuthService? authService;
  final HealthApiService? api;
  final ValueChanged<int>? onTabSelected;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Makes sure the assistant popup shows only once per app session
  static bool _assistantShown = false;

  late final HealthApiService _api =
      widget.api ?? HealthApiService(authService: widget.authService);
  final TextEditingController _askController = TextEditingController();
  final List<_ChatTurn> _chatHistory = [];
  List<Map<String, dynamic>> _dashboardDocuments = [];
  List<Map<String, dynamic>> _dashboardMedications = [];
  List<Map<String, dynamic>> _dashboardReminders = [];
  Map<String, dynamic> _dashboardProfile = {};
  List<AppNotification> _notifications = [];
  bool _dashboardLoaded = false;
  int _tipIndex = 0;

  // TODO: replace these static tips with tips from the API later
  static const List<String> _tips = [
    'Finish the full course of antibiotics, even if you feel better, unless your doctor tells you to stop.',
    'Keep a list of your medicines and allergies on your phone, so it is ready for any doctor visit.',
    'Taking your medicine at the same time each day makes it much easier to remember.',
    'Store most medicines in a cool, dry place. A steamy bathroom is not the best spot.',
    'Never share your prescription with someone else, even if they have the same symptoms.',
  ];

  // TODO: replace these static messages with messages from the API later
  static const List<_AssistantMessage> _assistantMessages = [
    _AssistantMessage(
      title: 'Review your reminders',
      text: 'Your medication reminders are available in the Medications tab.',
      tabIndex: 2, // Meds tab
    ),
    _AssistantMessage(
      title: 'Got a new prescription?',
      text:
          'Upload a prescription, confirm its details, then request an explanation in English or Amharic.',
      tabIndex: 1, // Documents tab
    ),
    _AssistantMessage(
      title: 'Complete your health profile',
      text:
          'Add your allergies and emergency contact details in your health profile.',
      tabIndex: 3, // Profile tab
    ),
  ];

  @override
  void initState() {
    super.initState();
    _askController.addListener(() {
      if (mounted) setState(() {});
    });
    _loadDashboard();

    // Show the assistant popup shortly after the home page opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (!mounted || _assistantShown) return;
        _assistantShown = true;
        _showAssistant();
      });
    });
  }

  @override
  void dispose() {
    _askController.dispose();
    super.dispose();
  }

  bool get _hasAskText => _askController.text.trim().isNotEmpty;

  void _openAssistantChat({String? initialQuestion}) {
    final question = initialQuestion?.trim() ?? '';
    if (question.isNotEmpty) {
      _askController.clear();
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AssistantChatSheet(
        api: _api,
        history: _chatHistory,
        initialQuestion: question.isEmpty ? null : question,
      ),
    );
  }

  Future<void> _loadDashboard() async {
    try {
      final data = await Future.wait<Object>([
        _api.listDocuments(),
        _api.listMedications(),
        _api.listReminders(),
        _api.getHealthProfile(),
      ]);
      if (!mounted) return;
      final documentResponse = data[0] as Map<String, dynamic>;
      final docs =
          (documentResponse['documents'] as List).cast<Map<String, dynamic>>();
      final meds = data[1] as List<Map<String, dynamic>>;
      final reminders = data[2] as List<Map<String, dynamic>>;
      final profile = data[3] as Map<String, dynamic>;

      setState(() {
        _dashboardDocuments = docs;
        _dashboardMedications = meds;
        _dashboardReminders = reminders;
        _dashboardProfile = profile;
        _notifications = _buildNotifications(docs, meds, reminders, profile);
        _dashboardLoaded = true;
      });
    } on HealthApiException {
      if (mounted) {
        setState(() => _dashboardLoaded = true);
      }
    }
  }

  List<AppNotification> _buildNotifications(
    List<Map<String, dynamic>> docs,
    List<Map<String, dynamic>> meds,
    List<Map<String, dynamic>> reminders,
    Map<String, dynamic> profile,
  ) {
    final items = <AppNotification>[];
    final medNames = <String, String>{
      for (final med in meds)
        if (med['id'] != null)
          med['id'].toString(): med['name']?.toString() ?? 'Medication',
    };

    for (final reminder in reminders) {
      if (reminder['is_enabled'] == false) continue;
      final medName =
          medNames[reminder['medication_id']?.toString()] ?? 'Medication';
      final time = ReminderTime.parseApiTime(
        reminder['time_of_day']?.toString(),
      );
      items.add(
        AppNotification(
          title: 'Medication reminder',
          body: '$medName reminder scheduled.',
          timeLabel:
              '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
          icon: Icons.alarm,
        ),
      );
    }

    for (final doc in docs) {
      if (doc['status'] == 'failed') {
        items.add(
          AppNotification(
            title: 'Document could not be read',
            body:
                '${doc['original_filename'] ?? 'Prescription'} needs a clearer photo or retry.',
            timeLabel: 'Documents',
            icon: Icons.description_outlined,
          ),
        );
      }
    }

    final allergies = profile['allergies'];
    if (allergies is! List || allergies.isEmpty) {
      items.add(
        AppNotification(
          title: 'Complete your health profile',
          body: 'Add your allergies and emergency contact in Profile.',
          timeLabel: 'Profile',
          icon: Icons.person_outline,
        ),
      );
    }

    return items;
  }

  int get _unreadCount => _notifications.where((n) => !n.read).length;

  void _openNotifications() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(notifications: _notifications),
      ),
    ).then((_) {
      // Refresh the bell badge after notifications were read
      if (mounted) setState(() {});
    });
  }

  // ---------- Assistant popup (Flo style) ----------

  void _showAssistant() {
    final message =
        _assistantMessages[DateTime.now().minute % _assistantMessages.length];

    // Keeps the popup sitting just above the bottom menu
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final bottomSpace = kBottomNavigationBarHeight + bottomInset + 2;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close assistant',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomSpace),
            child: _buildAssistantCard(dialogContext, message),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        // Fade in smoothly, and "pop" with a small bounce
        final fade = CurvedAnimation(parent: animation, curve: Curves.easeOut);
        final pop =
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: fade,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.6, end: 1.0).animate(pop),
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        );
      },
    );
  }

  Widget _buildAssistantCard(
      BuildContext dialogContext, _AssistantMessage message) {
    // Where the little pointer sits, so it aims at the right bottom tab
    final tailX = ((message.tabIndex + 0.5) / 4) * 2 - 1;

    return Material(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top row: title on the left, X button on the right
                Row(
                  children: [
                    const Text(
                      'Tenaye Assistant',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: () => Navigator.pop(dialogContext),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: AppColors.iconBubble,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close,
                            size: 18, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Logo in a soft circle
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: const BoxDecoration(
                    color: AppColors.accentSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const AppLogo(size: 52),
                ),
                const SizedBox(height: 14),

                // Title
                Text(
                  message.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 16),

                // Chat bubble with small avatar
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const AppLogo(size: 32),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: const BoxDecoration(
                          color: AppColors.iconBubble,
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(18),
                            topRight: Radius.circular(18),
                            bottomRight: Radius.circular(18),
                            bottomLeft: Radius.circular(4),
                          ),
                        ),
                        child: Text(
                          message.text,
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.4,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Explore button (full width)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                      widget.onTabSelected?.call(message.tabIndex);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text(
                      'Explore',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Little pointer toward the bottom tab
          Align(
            alignment: Alignment(tailX, 0),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment(tailX, 0),
                child: CustomPaint(
                  size: const Size(26, 12),
                  painter: _TailPainter(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Add a prescription (camera / gallery) ----------

  void _showAddSheet() => showAddPrescriptionSheet(
        context,
        api: _api,
        onComplete: _loadDashboard,
      );

  // ---------- Page ----------

  @override
  Widget build(BuildContext context) {
    final fullName = (widget.authService ?? AuthService.instance)
        .currentUser
        ?.fullName
        .trim();
    final firstName = fullName == null || fullName.isEmpty
        ? 'there'
        : fullName.split(RegExp(r'\s+')).first;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _loadDashboard,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Welcome
                    Center(
                      child: Text(
                        'Welcome, $firstName!',
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Center(
                      child: Text(
                        'How can we help you today?',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Confirmed-record explanation shortcut
                    _buildAskBox(),
                    const SizedBox(height: 28),

                    // Your Updates
                    const Text(
                      'Your Updates',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildUpdatesCard(),
                    const SizedBox(height: 28),

                    // Health tip
                    _buildTipCard(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Teal top bar: app name on the left, bell and logo on the right
  Widget _buildHeader() {
    final unread = _unreadCount;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
          child: Row(
            children: [
              const Text(
                'Tenaye',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const Spacer(),

              // Notification bell with a red badge for unread reminders
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: _openNotifications,
                    icon: const Icon(Icons.notifications_none,
                        size: 28, color: Colors.white),
                  ),
                  if (unread > 0)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: IgnorePointer(
                        child: Container(
                          constraints:
                              const BoxConstraints(minWidth: 18, minHeight: 18),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444),
                            borderRadius: BorderRadius.circular(9),
                            border:
                                Border.all(color: AppColors.accent, width: 1.5),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            unread > 9 ? '9+' : '$unread',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 4),
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: AppLogo(size: 48),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Interactive AI assistant input: text on top, + on the left, send on the right
  Widget _buildAskBox() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _askController,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.send,
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) {
                _openAssistantChat(initialQuestion: value);
              }
            },
            style: const TextStyle(fontSize: 16, color: AppColors.textPrimary),
            decoration: const InputDecoration(
              hintText: 'Ask about your prescriptions or health profile...',
              hintStyle: TextStyle(color: AppColors.textMuted),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 6),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              // Add prescription
              InkWell(
                onTap: _showAddSheet,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: const Icon(Icons.add,
                      size: 22, color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(width: 8),
              if (_chatHistory.isNotEmpty)
                TextButton(
                  onPressed: () => _openAssistantChat(),
                  child: const Text('Open chat'),
                ),
              const Spacer(),
              // Send question to AI assistant
              InkWell(
                onTap: _hasAskText
                    ? () => _openAssistantChat(
                          initialQuestion: _askController.text,
                        )
                    : null,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color:
                        _hasAskText ? AppColors.accent : AppColors.iconBubble,
                  ),
                  child: Icon(
                    Icons.arrow_upward,
                    size: 20,
                    color: _hasAskText ? Colors.white : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUpdatesCard() {
    final allergyCount = (_dashboardProfile['allergies'] is List)
        ? (_dashboardProfile['allergies'] as List).length
        : 0;
    final activeReminders = _dashboardReminders
        .where((reminder) => reminder['is_enabled'] != false)
        .length;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        children: [
          _buildUpdateRow(
            Icons.description_outlined,
            _dashboardLoaded
                ? '${_dashboardDocuments.length} saved documents'
                : 'Loading your documents…',
            onTap: () => widget.onTabSelected?.call(1),
          ),
          const Divider(height: 1, color: AppColors.cardBorder),
          _buildUpdateRow(
            Icons.medication_outlined,
            _dashboardLoaded
                ? '${_dashboardMedications.length} medications · $activeReminders active reminders'
                : 'Loading your medications…',
            onTap: () => widget.onTabSelected?.call(2),
          ),
          const Divider(height: 1, color: AppColors.cardBorder),
          _buildUpdateRow(
            Icons.person_outline,
            _dashboardLoaded
                ? (allergyCount == 0
                    ? 'Add your allergies to complete your health profile.'
                    : '$allergyCount allergies saved in your health profile.')
                : 'Loading your health profile…',
            onTap: () => widget.onTabSelected?.call(3),
          ),
          const Divider(height: 1, color: AppColors.cardBorder),
          InkWell(
            onTap: _openNotifications,
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.notifications_none,
                      size: 20, color: AppColors.accent),
                  const SizedBox(width: 8),
                  Text(
                    _notifications.isEmpty
                        ? 'Notifications'
                        : 'View all (${_notifications.length})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUpdateRow(IconData icon, String text, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: AppColors.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: AppColors.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            if (onTap != null)
              const Icon(Icons.chevron_right,
                  size: 18, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }

  Widget _buildTipCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lightbulb_outline, color: AppColors.accentDark),
              SizedBox(width: 8),
              Text(
                'Health tip',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.accentDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _tips[_tipIndex],
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.45,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                setState(() {
                  _tipIndex = (_tipIndex + 1) % _tips.length;
                });
              },
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Next tip'),
              style:
                  TextButton.styleFrom(foregroundColor: AppColors.accentDark),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatTurn {
  final String question;
  String? answer;
  String? disclaimer;
  String? error;
  bool loading;

  _ChatTurn({
    required this.question,
  }) : loading = true;
}

class _AssistantChatSheet extends StatefulWidget {
  const _AssistantChatSheet({
    required this.api,
    required this.history,
    this.initialQuestion,
  });

  final HealthApiService api;
  final List<_ChatTurn> history;
  final String? initialQuestion;

  @override
  State<_AssistantChatSheet> createState() => _AssistantChatSheetState();
}

class _AssistantChatSheetState extends State<_AssistantChatSheet> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  String _language = 'auto';

  @override
  void initState() {
    super.initState();
    if (widget.initialQuestion != null &&
        widget.initialQuestion!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _send(widget.initialQuestion!);
      });
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send(String rawQuestion) async {
    final question = rawQuestion.trim();
    if (question.isEmpty) return;

    _inputController.clear();
    final turn = _ChatTurn(question: question);
    setState(() => widget.history.add(turn));
    _scrollToBottom();

    try {
      final result = await widget.api.askAssistant(
        question: question,
        language: _language,
      );
      if (!mounted) return;
      setState(() {
        turn.answer = result['answer']?.toString();
        turn.disclaimer = result['disclaimer']?.toString();
        turn.loading = false;
      });
    } on HealthApiException catch (error) {
      if (!mounted) return;
      setState(() {
        turn.error = error.message;
        turn.loading = false;
      });
    }
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                child: Row(
                  children: [
                    const AppLogo(size: 30),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Tenaye Assistant',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    _langChip('auto', 'Auto'),
                    const SizedBox(width: 4),
                    _langChip('en', 'EN'),
                    const SizedBox(width: 4),
                    _langChip('am', 'አማ'),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.cardBorder),
              Expanded(
                child: widget.history.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Ask a question about your confirmed prescriptions, medications, or health profile.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: widget.history.length,
                        itemBuilder: (context, index) {
                          final turn = widget.history[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerRight,
                                child: Container(
                                  margin: const EdgeInsets.only(
                                      left: 48, bottom: 10),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.accent,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text(
                                    turn.question,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.only(
                                      right: 32, bottom: 16),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: AppColors.iconBubble,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: turn.loading
                                      ? const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: AppColors.accent,
                                              ),
                                            ),
                                            SizedBox(width: 10),
                                            Text('Thinking…'),
                                          ],
                                        )
                                      : turn.error != null
                                          ? Text(
                                              turn.error!,
                                              style: const TextStyle(
                                                  color: Colors.redAccent),
                                            )
                                          : Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  turn.answer ?? '',
                                                  style: const TextStyle(
                                                    fontSize: 14.5,
                                                    height: 1.45,
                                                    color:
                                                        AppColors.textPrimary,
                                                  ),
                                                ),
                                                if (turn.disclaimer !=
                                                    null) ...[
                                                  const SizedBox(height: 8),
                                                  Text(
                                                    turn.disclaimer!,
                                                    style: const TextStyle(
                                                      fontSize: 11.5,
                                                      color: AppColors
                                                          .textSecondary,
                                                      fontStyle:
                                                          FontStyle.italic,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
              const Divider(height: 1, color: AppColors.cardBorder),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _inputController,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        decoration: InputDecoration(
                          hintText: 'Ask a follow-up question…',
                          filled: true,
                          fillColor: AppColors.background,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: () => _send(_inputController.text),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.arrow_upward),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _langChip(String value, String label) {
    final selected = _language == value;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: selected,
      onSelected: (_) => setState(() => _language = value),
      visualDensity: VisualDensity.compact,
      selectedColor: AppColors.accentSoft,
    );
  }
}
