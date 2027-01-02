import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../models/app_notification.dart';
import '../models/reminder_time.dart';
import '../services/app_preferences.dart';
import '../services/auth_service.dart';
import '../services/health_api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/liquid_glass.dart';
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

class _HealthTip {
  final String category;
  final String title;
  final String body;

  const _HealthTip({
    required this.category,
    required this.title,
    required this.body,
  });
}

class _ChatTurn {
  String question;
  final Uint8List? attachmentBytes;
  String? answer;
  String? disclaimer;
  String? error;
  bool loading;

  _ChatTurn({
    required this.question,
    this.attachmentBytes,
  }) : loading = true;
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
  final ImagePicker _picker = ImagePicker();
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();

  final List<_ChatTurn> _chatHistory = [];
  String _chatLanguage = AppPreferences.language == 'am' ? 'am' : 'auto';
  Uint8List? _attachedImageBytes;
  String? _attachedImageMime;
  String? _attachedImageName;
  bool _isRecording = false;
  bool _isSpeaking = false;
  StreamSubscription<Amplitude>? _ampSub;
  bool _hasSpoken = false;
  int _silentTicks = 0;

  List<Map<String, dynamic>> _dashboardDocuments = [];
  List<Map<String, dynamic>> _dashboardMedications = [];
  List<Map<String, dynamic>> _dashboardReminders = [];
  Map<String, dynamic> _dashboardProfile = {};
  List<AppNotification> _notifications = [];
  bool _dashboardLoaded = false;

  List<_HealthTip> _tips = const [
    _HealthTip(
      category: 'Medication Safety',
      title: 'Finish Your Full Course',
      body:
          'Finish the full course of antibiotics, even if you feel better, unless your doctor tells you to stop.',
    ),
    _HealthTip(
      category: 'Emergency Ready',
      title: 'Keep Allergies Updated',
      body:
          'Keep a list of your medicines and allergies in Tenaye so your Emergency Card is ready for any visit.',
    ),
    _HealthTip(
      category: 'Daily Routine',
      title: 'Pair Doses With Habits',
      body:
          'Taking your medicine at the same time each day makes it much easier to remember.',
    ),
    _HealthTip(
      category: 'Storage',
      title: 'Store Medicines Safely',
      body:
          'Store most medicines in a cool, dry place. A steamy bathroom is not the best spot.',
    ),
  ];
  String _tipsSource = 'curated';
  int _tipIndex = 0;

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
    _initAudioPlayer();
    _loadDashboard();
    _loadTips();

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
    _ampSub?.cancel();
    _recorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  void _initAudioPlayer() {
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _isSpeaking = false);
    });
  }

  Future<void> _playWavBytes(Uint8List wavBytes) async {
    try {
      await _audioPlayer.stop();
      if (mounted) setState(() => _isSpeaking = true);
      await _audioPlayer.play(BytesSource(wavBytes, mimeType: 'audio/wav'));
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSpeaking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not play audio: $error')),
      );
    }
  }

  Future<void> _speak(String text) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return;
    try {
      await _audioPlayer.stop();
      if (mounted) setState(() => _isSpeaking = true);
      final wavBytes = await _api.speakAssistant(cleaned);
      if (!mounted) return;
      await _audioPlayer.play(BytesSource(wavBytes, mimeType: 'audio/wav'));
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSpeaking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not play audio: $error')),
      );
    }
  }

  Future<void> _stopSpeaking() async {
    try {
      await _audioPlayer.stop();
    } catch (_) {}
    if (mounted) setState(() => _isSpeaking = false);
  }

  bool get _canSend =>
      _askController.text.trim().isNotEmpty || _attachedImageBytes != null;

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

  Future<void> _loadTips() async {
    try {
      final response = await _api.getHealthTips();
      final rawTips = response['tips'];
      if (rawTips is! List || rawTips.isEmpty || !mounted) return;
      final parsed = rawTips
          .whereType<Map>()
          .map(
            (item) => _HealthTip(
              category: item['category']?.toString() ?? 'Health Tip',
              title: item['title']?.toString() ?? 'Daily Care',
              body: item['body']?.toString() ?? '',
            ),
          )
          .where((t) => t.body.isNotEmpty)
          .toList();
      if (parsed.isEmpty || !mounted) return;
      setState(() {
        _tips = parsed;
        _tipsSource = response['source']?.toString() ?? 'curated';
        _tipIndex = 0;
      });
    } on HealthApiException {
      // Keep local fallback tips when offline.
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
      if (mounted) setState(() {});
    });
  }

  // ---------- Gemini Voice Mode (record audio -> Gemini audio + Gemini TTS) ----------

  Future<void> _toggleVoice() async {
    if (_isSpeaking) {
      await _stopSpeaking();
      return;
    }

    if (_isRecording) {
      await _stopAndSendRecording();
      return;
    }

    try {
      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Microphone permission is required for voice messages.',
            ),
          ),
        );
        return;
      }

      String recordPath = 'tenaye_voice.webm';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        recordPath = p.join(
          dir.path,
          'tenaye_voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
        );
      }

      _hasSpoken = false;
      _silentTicks = 0;
      await _recorder.start(
        const RecordConfig(
          encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 16000,
        ),
        path: recordPath,
      );
      if (mounted) setState(() => _isRecording = true);

      await _ampSub?.cancel();
      _ampSub = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 250))
          .listen((amp) {
        if (!_isRecording) return;
        if (amp.current > -42.0) {
          _hasSpoken = true;
          _silentTicks = 0;
        } else if (_hasSpoken && amp.current < -46.0) {
          _silentTicks += 1;
          if (_silentTicks >= 4) {
            _stopAndSendRecording();
          }
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isRecording = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not start recording: $error')),
      );
    }
  }

  Future<void> _stopAndSendRecording() async {
    if (!_isRecording) return;
    await _ampSub?.cancel();
    _ampSub = null;
    try {
      final path = await _recorder.stop();
      if (mounted) setState(() => _isRecording = false);
      if (path == null || path.isEmpty) return;
      final audioBytes = await XFile(path).readAsBytes();
      if (audioBytes.isEmpty) return;
      await _sendAudioQuestion(audioBytes);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isRecording = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not send voice message: $error')),
      );
    }
  }

  List<Map<String, String>> _buildHistoryPayload() {
    return _chatHistory
        .where((t) => !t.loading && t.answer != null && t.answer!.isNotEmpty)
        .map((t) => {'question': t.question, 'answer': t.answer!})
        .toList();
  }

  Future<void> _sendAudioQuestion(Uint8List audioBytes) async {
    await _stopSpeaking();
    final historyPayload = _buildHistoryPayload();
    final imageBytes = _attachedImageBytes;
    final imageMime = _attachedImageMime;

    final turn = _ChatTurn(
      question: 'Voice message…',
      attachmentBytes: imageBytes,
    );
    setState(() {
      _chatHistory.add(turn);
      _attachedImageBytes = null;
      _attachedImageMime = null;
      _attachedImageName = null;
    });

    try {
      final result = await _api.askAssistant(
        question: '',
        language: _chatLanguage,
        imageBase64: imageBytes != null ? base64Encode(imageBytes) : null,
        imageMimeType: imageMime,
        audioBase64: base64Encode(audioBytes),
        audioMimeType: kIsWeb ? 'audio/webm' : 'audio/mp4',
        history: historyPayload,
        speak: true,
      );
      if (!mounted) return;
      final answer = result['answer']?.toString();
      final transcript = result['transcript']?.toString();
      final replyAudioB64 = result['audio_base64']?.toString();
      setState(() {
        if (transcript != null && transcript.isNotEmpty) {
          turn.question = transcript;
        } else {
          turn.question = 'Voice message';
        }
        turn.answer = answer;
        turn.disclaimer = result['disclaimer']?.toString();
        turn.loading = false;
      });
      if (replyAudioB64 != null && replyAudioB64.isNotEmpty) {
        await _playWavBytes(base64Decode(replyAudioB64));
      } else if (answer != null && answer.isNotEmpty) {
        await _speak(answer);
      }
    } on HealthApiException catch (error) {
      if (!mounted) return;
      setState(() {
        turn.error = error.message;
        turn.loading = false;
      });
    }
  }

  // ---------- Attachment & Prescription Sheet ----------

  Future<void> _pickChatAttachment(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: kIsWeb ? null : 1600,
        imageQuality: kIsWeb ? null : 80,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _attachedImageBytes = bytes;
        _attachedImageName =
            picked.name.isEmpty ? 'attachment.jpg' : picked.name;
        _attachedImageMime = picked.mimeType ?? 'image/jpeg';
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not attach photo: $error')),
      );
    }
  }

  void _showAttachmentMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Attach or upload',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.accentSoft,
                  child:
                      Icon(Icons.camera_alt_outlined, color: AppColors.accent),
                ),
                title: const Text('Take photo for AI chat'),
                subtitle: const Text('Ask a question about a photo'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickChatAttachment(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.accentSoft,
                  child: Icon(Icons.photo_library_outlined,
                      color: AppColors.accent),
                ),
                title: const Text('Attach photo from gallery'),
                subtitle: const Text('Analyze a prescription or label in chat'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickChatAttachment(ImageSource.gallery);
                },
              ),
              const Divider(),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.iconBubble,
                  child: Icon(Icons.document_scanner_outlined,
                      color: AppColors.textPrimary),
                ),
                title: const Text('Save prescription to Documents'),
                subtitle: const Text('Extract, review & save medications'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  showAddPrescriptionSheet(
                    context,
                    api: _api,
                    onComplete: () {
                      _loadDashboard();
                      _loadTips();
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- Inline AI Chat ----------

  Future<void> _sendQuestion([String? overrideQuestion]) async {
    await _stopSpeaking();

    final rawText = (overrideQuestion ?? _askController.text).trim();
    final imageBytes = _attachedImageBytes;
    final imageMime = _attachedImageMime;
    if (rawText.isEmpty && imageBytes == null) return;

    final question =
        rawText.isNotEmpty ? rawText : 'Please explain what is in this photo.';
    if (overrideQuestion == null) {
      _askController.clear();
    }

    final historyPayload = _buildHistoryPayload();
    final turn = _ChatTurn(
      question: question,
      attachmentBytes: imageBytes,
    );

    setState(() {
      _chatHistory.add(turn);
      _attachedImageBytes = null;
      _attachedImageMime = null;
      _attachedImageName = null;
    });

    try {
      final result = await _api.askAssistant(
        question: question,
        language: _chatLanguage,
        imageBase64: imageBytes != null ? base64Encode(imageBytes) : null,
        imageMimeType: imageMime,
        history: historyPayload,
      );
      if (!mounted) return;
      final answer = result['answer']?.toString();
      setState(() {
        turn.answer = answer;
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
  }

  // ---------- Assistant popup (Flo style) ----------

  void _showAssistant() {
    final message =
        _assistantMessages[DateTime.now().minute % _assistantMessages.length];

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
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: const BoxDecoration(
                    color: AppColors.accentSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const AppLogo(size: 52),
                ),
                const SizedBox(height: 14),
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
      body: LiquidGlassBackdrop(
        child: RefreshIndicator(
          onRefresh: () async {
            await Future.wait([_loadDashboard(), _loadTips()]);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                      20, 20, 20, 28 + MediaQuery.paddingOf(context).bottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Text(
                          'Welcome, $firstName!',
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3,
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
                      const SizedBox(height: 20),

                      // Unified AI chatbot card (frosted Liquid Glass)
                      _buildChatbotCard(),

                      // Quick starter chips when chat is empty
                      if (_chatHistory.isEmpty) ...[
                        const SizedBox(height: 12),
                        _buildQuickChips(),
                      ],
                      const SizedBox(height: 28),

                      const Text(
                        'Your Updates',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildUpdatesCard(),
                      const SizedBox(height: 28),

                      // Creative Health Tip Card (Liquid Glass ocean-teal)
                      _buildTipCard(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final unread = _unreadCount;

    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius:
            const BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: AppColors.accentDark.withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius:
            const BorderRadius.vertical(bottom: Radius.circular(28)),
        child: Stack(
          children: [
            const Positioned(
              top: -40,
              right: -24,
              child: LiquidGlassOrb(size: 140, opacity: 0.14),
            ),
            const Positioned(
              bottom: -52,
              left: -30,
              child: LiquidGlassOrb(size: 120, opacity: 0.10),
            ),
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 16, 14),
                child: Row(
                  children: [
                    const Text(
                      'Tenaye',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const Spacer(),
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.28),
                              width: 1.1,
                            ),
                          ),
                          child: IconButton(
                            tooltip: 'Notifications',
                            onPressed: _openNotifications,
                            icon: const Icon(
                              Icons.notifications_none_rounded,
                              size: 24,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (unread > 0)
                          Positioned(
                            right: 2,
                            top: 2,
                            child: IgnorePointer(
                              child: Container(
                                constraints: const BoxConstraints(
                                    minWidth: 18, minHeight: 18),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.badgeOnline,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                      color: Colors.white, width: 1.5),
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
                    const SizedBox(width: 10),
                    const AppLogo(size: 42),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatbotCard() {
    final hasChat = _chatHistory.isNotEmpty;
    return LiquidGlassContainer(
      borderRadius: 24,
      borderColor: _isRecording
          ? Colors.redAccent
          : Colors.white.withValues(alpha: 0.88),
      borderWidth: _isRecording ? 1.6 : 1.3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasChat) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 4),
              child: Row(
                children: [
                  const AppLogo(size: 24),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Tenaye Assistant',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _chatHistory.clear()),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: AppColors.textSecondary,
                    ),
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.cardBorder),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                children: [
                  for (final turn in _chatHistory) ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(left: 40, bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (turn.attachmentBytes != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.memory(
                                  turn.attachmentBytes!,
                                  height: 110,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            Text(
                              turn.question,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(right: 24, bottom: 12),
                        padding: const EdgeInsets.all(12),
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
                                  Text('Thinking…',
                                      style: TextStyle(fontSize: 13.5)),
                                ],
                              )
                            : turn.error != null
                                ? Text(
                                    turn.error!,
                                    style: const TextStyle(
                                        color: Colors.redAccent,
                                        fontSize: 13.5),
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        turn.answer ?? '',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          height: 1.45,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: turn.disclaimer != null
                                                ? Text(
                                                    turn.disclaimer!,
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: AppColors
                                                          .textSecondary,
                                                      fontStyle:
                                                          FontStyle.italic,
                                                    ),
                                                  )
                                                : const SizedBox.shrink(),
                                          ),
                                          IconButton(
                                            tooltip: _isSpeaking
                                                ? 'Stop speaking'
                                                : 'Listen',
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () {
                                              if (_isSpeaking) {
                                                _stopSpeaking();
                                              } else if (turn.answer != null) {
                                                _speak(turn.answer!);
                                              }
                                            },
                                            icon: Icon(
                                              _isSpeaking
                                                  ? Icons.stop_circle_outlined
                                                  : Icons.volume_up_outlined,
                                              size: 18,
                                              color: AppColors.accent,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.cardBorder),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_attachedImageBytes != null) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.memory(
                            _attachedImageBytes!,
                            width: 28,
                            height: 28,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _attachedImageName ?? 'Photo attached',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.accentDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () => setState(() {
                            _attachedImageBytes = null;
                            _attachedImageMime = null;
                            _attachedImageName = null;
                          }),
                          child: const Icon(Icons.close,
                              size: 16, color: AppColors.accentDark),
                        ),
                      ],
                    ),
                  ),
                ],
                TextField(
                  controller: _askController,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) {
                    if (_canSend) _sendQuestion();
                  },
                  style: const TextStyle(
                      fontSize: 16, color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: _isRecording
                        ? 'Listening… speak naturally (auto-sends on pause)'
                        : (hasChat
                            ? 'Reply or ask a follow-up...'
                            : 'Ask about your records or attach a photo...'),
                    hintStyle: TextStyle(
                      color:
                          _isRecording ? Colors.redAccent : AppColors.textMuted,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    // Attach photo or upload prescription
                    InkWell(
                      onTap: _showAttachmentMenu,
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
                    // Language toggle pill
                    _langPill('auto', 'Auto'),
                    const SizedBox(width: 4),
                    _langPill('en', 'EN'),
                    const SizedBox(width: 4),
                    _langPill('am', 'አማ'),
                    const Spacer(),
                    // Gemini Voice Mode (tap to record, tap again to send & hear reply)
                    IconButton(
                      tooltip: _isSpeaking
                          ? 'Stop speaking'
                          : (_isRecording
                              ? 'Stop & send voice'
                              : 'Voice message'),
                      onPressed: _toggleVoice,
                      icon: Icon(
                        _isSpeaking
                            ? Icons.stop_circle_outlined
                            : (_isRecording
                                ? Icons.stop_circle
                                : Icons.mic_none),
                        size: 24,
                        color: (_isRecording || _isSpeaking)
                            ? Colors.redAccent
                            : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    // Send
                    InkWell(
                      onTap: _canSend ? () => _sendQuestion() : null,
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _canSend
                              ? AppColors.accent
                              : AppColors.iconBubble,
                        ),
                        child: Icon(
                          Icons.arrow_upward,
                          size: 20,
                          color: _canSend ? Colors.white : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _langPill(String code, String label) {
    final selected = _chatLanguage == code;
    return InkWell(
      onTap: () => setState(() => _chatLanguage = code),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.accentSoft : AppColors.background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.cardBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.accentDark : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildQuickChips() {
    const prompts = [
      'Explain my current medications',
      'What allergies are on my profile?',
      'Summarize my reminders',
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: prompts
          .map(
            (prompt) => ActionChip(
              label: Text(
                prompt,
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.accentDark),
              ),
              backgroundColor: AppColors.accentSoft,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              onPressed: () => _sendQuestion(prompt),
            ),
          )
          .toList(),
    );
  }

  Widget _buildUpdatesCard() {
    final allergyCount = (_dashboardProfile['allergies'] is List)
        ? (_dashboardProfile['allergies'] as List).length
        : 0;
    final activeReminders = _dashboardReminders
        .where((reminder) => reminder['is_enabled'] != false)
        .length;

    return LiquidGlassContainer(
      borderRadius: 22,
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
    final tip = _tips[_tipIndex % _tips.length];
    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.accentDark.withValues(alpha: 0.26),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            const Positioned(
              top: -36,
              right: -28,
              child: LiquidGlassOrb(size: 130, opacity: 0.16),
            ),
            const Positioned(
              bottom: -48,
              left: -26,
              child: LiquidGlassOrb(size: 110, opacity: 0.10),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.26),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.auto_awesome,
                                size: 14, color: Colors.white),
                            const SizedBox(width: 5),
                            Text(
                              tip.category,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${(_tipIndex % _tips.length) + 1} / ${_tips.length}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xCCFFFFFF),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Column(
                      key: ValueKey(_tipIndex),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tip.title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tip.body,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: Color(0xEBFFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        _tipsSource == 'ai'
                            ? 'Tailored by Tenaye AI'
                            : 'Daily care tip',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xB3FFFFFF),
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _tipIndex = (_tipIndex + 1) % _tips.length;
                          });
                        },
                        icon: const Icon(Icons.arrow_forward, size: 16),
                        label: const Text('Next tip'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor:
                              Colors.white.withValues(alpha: 0.18),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.28),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
