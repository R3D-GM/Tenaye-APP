import 'package:flutter/material.dart';

import '../services/app_preferences.dart';
import '../services/auth_service.dart';
import '../services/health_api_service.dart';
import '../services/profile_service.dart';
import '../theme/app_theme.dart';
import '../widgets/green_header.dart';
import 'medications_screen.dart';

String _t(String en, String am) => AppPreferences.language == 'am' ? am : en;

class MyCareScreen extends StatefulWidget {
  const MyCareScreen({
    super.key,
    required this.api,
    required this.authService,
    this.onGoToDocuments,
  });

  final HealthApiService api;
  final AuthService authService;
  final VoidCallback? onGoToDocuments;

  @override
  State<MyCareScreen> createState() => _MyCareScreenState();
}

class _MyCareScreenState extends State<MyCareScreen> {
  late final ProfileService _profiles =
      ProfileService(authService: widget.authService);
  List<String> _conditions = [];
  int? _medicineCount;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _loadConditions();
  }

  Future<void> _loadConditions() async {
    try {
      final profile = await _profiles.getProfile();
      if (!mounted) return;
      setState(() {
        _conditions = profile.conditions;
        _loading = false;
        _failed = false;
      });
    } catch (error) {
      debugPrint('Could not load conditions: $error');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        body: Column(
          children: [
            GreenHeader(
              title: _t('My Care', 'የጤና ክትትል'),
              subtitle: _t('Your health, all in one place', 'ጤናዎ ሁሉ በአንድ ቦታ'),
              child: Row(
                children: [
                  _summary(Icons.medication_outlined,
                      _medicineCount?.toString(), _t('Medicines', 'መድኃኒቶች')),
                  const SizedBox(width: 12),
                  _summary(
                      Icons.monitor_heart_outlined,
                      _loading || _failed ? null : '${_conditions.length}',
                      _t('Conditions', 'የጤና ሁኔታዎች')),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: TabBar(
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(11),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: AppColors.accentDark,
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                tabs: [
                  Tab(text: _t('Medicines', 'መድኃኒቶች')),
                  Tab(text: _t('Conditions', 'ሁኔታዎች')),
                  Tab(text: _t('Appointments', 'ቀጠሮዎች')),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  MedicationsScreen(
                    api: widget.api,
                    onGoToDocuments: widget.onGoToDocuments,
                    embedded: true,
                    onCount: (count) {
                      if (mounted) setState(() => _medicineCount = count);
                    },
                  ),
                  _conditionsTab(),
                  Center(
                    child: Text(
                      _t('Appointments are coming next.', 'ቀጠሮዎች በቅርቡ ይጨመራሉ።'),
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(IconData icon, String? value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.accentSoft,
              child: Icon(icon, color: AppColors.accent, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value ?? '–',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _conditionsTab() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    }

    final String? message = _failed
        ? _t('Could not load. Pull down to try again.',
            'መጫን አልተቻለም። እንደገና ለመሞከር ወደ ታች ይሳቡ።')
        : _conditions.isEmpty
            ? _t('No recorded conditions yet.', 'እስካሁን የተመዘገበ የጤና ሁኔታ የለም።')
            : null;

    return RefreshIndicator(
      onRefresh: _loadConditions,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            )
          else
            for (final condition in _conditions)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.18),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: Color(0x33FFFFFF),
                      child: Icon(Icons.monitor_heart_outlined,
                          color: Colors.white),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            condition,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _t('Reported by you', 'በእርስዎ የተገለጸ'),
                            style: const TextStyle(
                                fontSize: 12.5, color: Color(0xCCFFFFFF)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
