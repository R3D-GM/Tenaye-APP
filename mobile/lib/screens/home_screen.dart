import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import 'notifications_screen.dart';
import 'prescription/add_prescription_sheet.dart';

/// One message the assistant popup can show.
class _AssistantMessage {
  final String title;
  final String text;
  final String question; // goes into the ask box when "Explore" is tapped
  final int tabIndex; // which bottom tab the pointer aims at (0 to 3)

  const _AssistantMessage({
    required this.title,
    required this.text,
    required this.question,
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
  const HomeScreen({super.key, this.authService});

  final AuthService? authService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Makes sure the assistant popup shows only once per app session
  static bool _assistantShown = false;

  final TextEditingController _controller = TextEditingController();
  int _tipIndex = 0;

  // TODO: replace these mock notifications with real reminders from the API later
  final List<AppNotification> _notifications = [
    AppNotification(
      title: 'Medication reminder',
      body: 'Amoxicillin 500mg is due at 2:00 PM.',
      timeLabel: 'Today · 2:00 PM',
      icon: Icons.alarm,
    ),
    AppNotification(
      title: 'Medication reminder',
      body: 'Amoxicillin 500mg is due at 8:00 AM.',
      timeLabel: 'Today · 8:00 AM',
      icon: Icons.alarm,
      read: true,
    ),
    AppNotification(
      title: 'Prescription needs your review',
      body: 'Prescription — Nov 20 is waiting to be confirmed.',
      timeLabel: 'Yesterday',
      icon: Icons.description_outlined,
    ),
    AppNotification(
      title: 'Complete your health profile',
      body: 'Add your allergies to get safer explanations.',
      timeLabel: '2 days ago',
      icon: Icons.person_outline,
    ),
  ];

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

  // TODO: replace these mock tips with tips from the API later
  static const List<String> _tips = [
    'Finish the full course of antibiotics, even if you feel better, unless your doctor tells you to stop.',
    'Keep a list of your medicines and allergies on your phone, so it is ready for any doctor visit.',
    'Taking your medicine at the same time each day makes it much easier to remember.',
    'Store most medicines in a cool, dry place. A steamy bathroom is not the best spot.',
    'Never share your prescription with someone else, even if they have the same symptoms.',
  ];

  // TODO: replace these mock messages with messages from the API later
  static const List<_AssistantMessage> _assistantMessages = [
    _AssistantMessage(
      title: 'Your next dose is coming up',
      text:
          'Your next medication is due at 8:00 PM. Want to explore what it is for and how to take it?',
      question: 'What is my next medication for and how should I take it?',
      tabIndex: 2, // Meds tab
    ),
    _AssistantMessage(
      title: 'Got a new prescription?',
      text:
          'Take a photo of it and I will explain it in plain English or Amharic. Want to explore how?',
      question: 'How do I add a prescription and get it explained?',
      tabIndex: 1, // Documents tab
    ),
    _AssistantMessage(
      title: 'Complete your health profile',
      text:
          'Adding your allergies helps me give you safer explanations. Want to explore why it matters?',
      question: 'Why should I add my allergies to my health profile?',
      tabIndex: 3, // Profile tab
    ),
  ];

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));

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
    _controller.dispose();
    super.dispose();
  }

  bool get _hasText => _controller.text.trim().isNotEmpty;

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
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
        final pop = CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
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
                      // Put the related question into the ask box
                      _controller.text = message.question;
                      _controller.selection = TextSelection.fromPosition(
                        TextPosition(offset: _controller.text.length),
                      );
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

  void _showAddSheet() => showAddPrescriptionSheet(context);

  // ---------- Page ----------

  @override
  Widget build(BuildContext context) {
    final fullName =
      (widget.authService ?? AuthService.instance).currentUser?.fullName.trim();
    final firstName = fullName == null || fullName.isEmpty
      ? 'there'
      : fullName.split(RegExp(r'\s+')).first;

    return Scaffold(
      body: SingleChildScrollView(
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
                      style: TextStyle(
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

                  // AI search box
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
                          constraints: const BoxConstraints(
                              minWidth: 18, minHeight: 18),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                                color: AppColors.accent, width: 1.5),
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

  // Claude-style input: text on top, + on the left, mic and send on the right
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
            controller: _controller,
            minLines: 1,
            maxLines: 5,
            style: const TextStyle(fontSize: 16, color: AppColors.textPrimary),
            decoration: const InputDecoration(
              hintText: 'Ask about your records...',
              hintStyle: TextStyle(color: AppColors.textMuted),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 6),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              // Add file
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
              const Spacer(),
              // Voice
              IconButton(
                onPressed: () => _showMessage('Voice input coming soon'),
                icon: const Icon(Icons.mic_none,
                    size: 26, color: AppColors.textSecondary),
              ),
              const SizedBox(width: 4),
              // Send
              InkWell(
                onTap: _hasText
                    ? () {
                        // TODO: send the question to the AI API
                        _showMessage('AI answers coming soon');
                        _controller.clear();
                      }
                    : null,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _hasText ? AppColors.accent : AppColors.iconBubble,
                  ),
                  child: Icon(
                    Icons.arrow_upward,
                    size: 20,
                    color: _hasText ? Colors.white : AppColors.textMuted,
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
    // TODO: replace these mock updates with real ones from the API later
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
            'Your prescription was read and explained. Tap to review it.',
          ),
          const Divider(height: 1, color: AppColors.cardBorder),
          _buildUpdateRow(
            Icons.alarm,
            'Reminder: your next medication is due at 8:00 PM.',
          ),
          const Divider(height: 1, color: AppColors.cardBorder),
          _buildUpdateRow(
            Icons.person_outline,
            'Add your allergies to complete your health profile.',
          ),
          const Divider(height: 1, color: AppColors.cardBorder),
          InkWell(
            onTap: _openNotifications,
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(14)),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_none,
                      size: 20, color: AppColors.accent),
                  SizedBox(width: 8),
                  Text(
                    'View all (3)',
                    style: TextStyle(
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

  Widget _buildUpdateRow(IconData icon, String text) {
    return Padding(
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
        ],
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
          Row(
            children: const [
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
              style: TextButton.styleFrom(foregroundColor: AppColors.accentDark),
            ),
          ),
        ],
      ),
    );
  }
}