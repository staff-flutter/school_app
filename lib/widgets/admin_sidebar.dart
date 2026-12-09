import 'dart:math';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:school_app/controllers/auth_controller.dart';
import 'package:school_app/core/rbac/api_rbac.dart';
import 'package:school_app/core/role_modules.dart';
import 'package:school_app/routes/app_routes.dart';

import '../controllers/school_controller.dart';
import '../services/user_session.dart';
import 'package:school_app/widgets/notification_badge.dart';
import 'package:school_app/controllers/notification_controller.dart';

// ─── Design tokens ────────────────────────────────────────────────────────────
const _kBg           = Color(0xFFFFFFFF);
const _kBorderColor  = Color(0xFFDDE6F5);
const _kDividerColor = Color(0xFFEAF0FB);
const _kSelectedBg   = Color(0xFFEFF6FF);
const _kSelectedClr  = Color(0xFF2563EB);
const _kIconDefault  = Color(0xFF8A9FC0);
const _kTextDefault  = Color(0xFF1A2A3A);
const _kSectionLabel = Color(0xFF90A4BE);
const _kFooterBg     = Color(0xFFF5F9FF);
const _kLogoutClr    = Color(0xFFDC2626);

const double _kRailWidth     = 64.0;
const double _kExpandedWidth = 248.0;
const _kDuration = Duration(milliseconds: 260);
const _kCurve    = Curves.easeInOutCubic;

/// Route of the page that actually uses NotificationController
/// (NotificationPage). NOT '/notifications', which is NotificationsView.
const String _kNotificationRoute = '/notification';

// ─── MAIN SCAFFOLD WRAPPER ───────────────────────────────────────────────────
class AdminScaffold extends StatefulWidget {
  final Widget body;
  const AdminScaffold({super.key, required this.body});

  @override
  State<AdminScaffold> createState() => _AdminScaffoldState();
}

class _AdminScaffoldState extends State<AdminScaffold> {
  final ValueNotifier<bool> _isExpanded = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _isExpanded.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          Row(
            children: [
              AdminSidebar(expandedNotifier: _isExpanded),
              Expanded(child: widget.body),
            ],
          ),
          ValueListenableBuilder<bool>(
            valueListenable: _isExpanded,
            builder: (context, isOpen, _) {
              if (!isOpen) return const SizedBox.shrink();
              return Positioned(
                left: _kExpandedWidth,
                top: 0, right: 0, bottom: 0,
                child: GestureDetector(
                  onTap: () => _isExpanded.value = false,
                  onPanUpdate: (_) => _isExpanded.value = false,
                  child: Container(color: Colors.black38),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ─── SIDEBAR WIDGET ──────────────────────────────────────────────────────────
class _SidebarScrollMemory {
  static double offset = 0.0;
}

class AdminSidebar extends StatefulWidget {
  final ValueNotifier<bool>? expandedNotifier;
  const AdminSidebar({super.key, this.expandedNotifier});

  @override
  State<AdminSidebar> createState() => _AdminSidebarState();
}

class _AdminSidebarState extends State<AdminSidebar>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  bool _expanded = false;
  late final AnimationController _anim;
  late final Animation<double> _progress;
  final ValueNotifier<String> _selectedKey = ValueNotifier<String>('');
  late final ScrollController _scrollController;
  Worker? _authWorker;
  String? _lastUserId;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: _kDuration);
    _progress = CurvedAnimation(parent: _anim, curve: _kCurve);
    widget.expandedNotifier?.addListener(_onExternal);
    _selectedKey.value = Get.currentRoute;

    // Restore last scroll position
    _scrollController = ScrollController(
      initialScrollOffset: _SidebarScrollMemory.offset,
    );
    _scrollController.addListener(() {
      _SidebarScrollMemory.offset = _scrollController.offset;
    });

    // Refresh the unread count on open and whenever the app resumes.
    WidgetsBinding.instance.addObserver(this);
    _refreshNotifications();

    final auth = Get.find<AuthController>();
    _lastUserId = auth.user.value?.id;
    if (auth.user.value != null) {
      _ensureSchoolData();
    }
    _authWorker = ever(auth.user, (user) {
      if (user == null) return;
      // The sidebar is rebuilt on every Get.offNamed, and auth.user can be
      // re-emitted (profile refresh, token check...) with the SAME user.
      // Only wipe + reload school data when a DIFFERENT user logs in;
      // otherwise the correspondent's selected school gets reset.
      if (user.id == _lastUserId) return;
      _lastUserId = user.id;
      _refreshNotifications();
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) _loadSchoolData(clearFirst: true);
      });
    });
  }

  // ── Notifications ────────────────────────────────────────────────────────
  void _refreshNotifications() {
    try {
      // Registers the controller as permanent if needed, then re-fetches.
      NotificationBadge.ensureController().refresh();
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshNotifications();
  }

  void _onExternal() {
    final v = widget.expandedNotifier?.value ?? false;
    if (v != _expanded) _setExpanded(v);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authWorker?.dispose();
    widget.expandedNotifier?.removeListener(_onExternal);
    _anim.dispose();
    _selectedKey.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _setExpanded(bool v) {
    if (!mounted) return;
    setState(() => _expanded = v);
    v ? _anim.forward() : _anim.reverse();
  }

  void _toggle() {
    final newValue = !_expanded;
    if (widget.expandedNotifier != null) {
      widget.expandedNotifier!.value = newValue;
    } else {
      _setExpanded(newValue);
    }
  }

  void _navigate(String route) {
    final activeKey = route.contains('?') ? route.split('?')[0] : route;
    _selectedKey.value = activeKey;
    if (widget.expandedNotifier != null) {
      widget.expandedNotifier!.value = false;
    } else {
      _setExpanded(false);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (route.contains('?')) {
        final parts  = route.split('?');
        final params = <String, dynamic>{};
        for (final seg in parts[1].split('&')) {
          final kv = seg.split('=');
          if (kv.length == 2) params[kv[0]] = kv[1];
        }
        Get.offNamed(parts[0], arguments: params);
      } else {
        Get.offNamed(route);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    String role = '';
    try {
      role = Get.find<AuthController>().user.value?.role?.toLowerCase() ?? '';
    } catch (_) {}

    return AnimatedBuilder(
      animation: _progress,
      builder: (_, __) {
        final w = _kRailWidth + (_kExpandedWidth - _kRailWidth) * _progress.value;
        return Container(
          width: w,
          clipBehavior: Clip.hardEdge,
          decoration: const BoxDecoration(
            color: _kBg,
            border: Border(right: BorderSide(color: _kBorderColor, width: 1)),
            boxShadow: [
              BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 24,
                  offset: Offset(6, 0)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Header(
                topPad: topPad,
                expanded: _expanded,
                progress: _progress.value,
                role: role,
                onToggle: _toggle,
                currentWidth: w,
              ),
              Expanded(
                child: _MenuBody(
                  role: role,
                  expanded: _expanded,
                  progress: _progress.value,
                  onNavigate: _navigate,
                  selectedKey: _selectedKey,
                  scrollController: _scrollController,
                ),
              ),
              _Footer(expanded: _expanded, progress: _progress.value),
            ],
          ),
        );
      },
    );
  }

  /// Loads schools only if they're missing. If the controller already has
  /// its list AND a selected school, leave it alone so the user's pick
  /// survives navigation.
  Future<void> _ensureSchoolData() async {
    final sc = Get.isRegistered<SchoolController>()
        ? Get.find<SchoolController>()
        : Get.put(SchoolController(), permanent: true);

    if (sc.selectedSchool.value != null) return;   // keep the user's pick

    if (sc.schools.isEmpty) await sc.getAllSchools();

    if (sc.selectedSchool.value == null && sc.schools.isNotEmpty) {
      sc.selectedSchool.value = sc.schools.first;
    }
  }

  void _loadSchoolData({bool clearFirst = false}) async {
    try {
      if (!Get.isRegistered<SchoolController>()) {
        Get.put(SchoolController(), permanent: true);
        await Future.delayed(const Duration(milliseconds: 200));
      }
      final schoolController = Get.find<SchoolController>();
      final auth             = Get.find<AuthController>();
      if (auth.user.value == null) return;

      // Remember the current pick so a reload can't silently reset it.
      final previousId =
      clearFirst ? null : schoolController.selectedSchool.value?.id;

      if (clearFirst) {
        schoolController.selectedSchool.value = null;
        schoolController.clearSessionData();
      }
      await schoolController.getAllSchools(forceRefresh: clearFirst);
      if (!mounted) return;

      // Restore the previously selected school if the reload dropped it.
      if (previousId != null &&
          schoolController.selectedSchool.value == null) {
        for (final s in schoolController.schools) {
          if (s.id == previousId) {
            schoolController.selectedSchool.value = s;
            break;
          }
        }
      }

      // Correspondents manage multiple schools — never silently default to
      // schools.first. They must explicitly pick one (via the header school
      // picker), otherwise school-scoped pages like Admission Form can end up
      // reading/writing against the wrong school.
      if (schoolController.schools.isNotEmpty &&
          schoolController.selectedSchool.value == null) {
        schoolController.selectedSchool.value = schoolController.schools.first;
      }
    } catch (e) {
    }
  }
}

// ─── Header ───────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  final double topPad;
  final bool expanded;
  final double progress;
  final String role;
  final VoidCallback onToggle;
  final double currentWidth;

  const _Header({
    required this.topPad,
    required this.expanded,
    required this.progress,
    required this.role,
    required this.onToggle,
    required this.currentWidth,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onToggle,
      child: Container(
        width: currentWidth,
        padding: EdgeInsets.only(
            left: 10, right: 10, top: topPad + 8, bottom: 8),
        clipBehavior: Clip.hardEdge,
        decoration: const BoxDecoration(
          color: _kBg,
          border: Border(bottom: BorderSide(color: _kDividerColor)),
        ),
        child: role == 'correspondent'
            ? _buildCorrespondentHeader()
            : _buildNonCorrespondentHeader(),
      ),
    );
  }

  Widget _buildNonCorrespondentHeader() {
    try {
      final schoolController = Get.find<SchoolController>();
      return Obx(() {
        final school     = schoolController.selectedSchool.value;
        final schoolName = school?.name ?? 'School Portal';
        final logoUrl    = school?.logo?['url'] as String?;

        // Collapsed rail: just the hamburger icon.
        if (progress <= 0.5) {
          return SizedBox(
            width: double.infinity,
            child: Center(
                child: Icon(Icons.menu_rounded, size: 22, color: _kIconDefault)),
          );
        }
        return Row(children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _kBorderColor, width: 1.5),
                color: _kSelectedBg),
            child: logoUrl != null && logoUrl.isNotEmpty
                ? ClipOval(
                child: Image.network(logoUrl, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(
                        Icons.school_rounded,
                        size: 16,
                        color: _kSelectedClr)))
                : const Icon(Icons.school_rounded,
                size: 16, color: _kSelectedClr),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Opacity(
              opacity: ((progress - 0.5) / 0.5).clamp(0.0, 1.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(schoolName,
                      style: const TextStyle(
                          color: _kTextDefault,
                          fontSize: 11,
                          fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  Text(role.toUpperCase(),
                      style: const TextStyle(
                          color: _kSectionLabel,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1)),
                ],
              ),
            ),
          ),
        ]);
      });
    } catch (e) {
      return Center(
          child: Icon(Icons.menu_rounded, size: 22, color: _kIconDefault));
    }
  }

  Widget _buildCorrespondentHeader() {
    try {
      final schoolController = Get.find<SchoolController>();
      return Obx(() {
        final schools  = schoolController.schools;
        final selected = schoolController.selectedSchool.value;
        final logoUrl  = selected?.logo?['url'] as String?;

        // Collapsed rail: just the school logo.
        if (progress <= 0.5) {
          return SizedBox(
            width: double.infinity,
            child: Center(
              child: Container(
                width: 34, height: 34,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _kBorderColor, width: 1.5),
                    color: _kSelectedBg),
                child: logoUrl != null && logoUrl.isNotEmpty
                    ? ClipOval(
                    child: Image.network(logoUrl, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                            Icons.school_rounded,
                            size: 16,
                            color: _kSelectedClr)))
                    : const Icon(Icons.school_rounded,
                    size: 16, color: _kSelectedClr),
              ),
            ),
          );
        }

        if (schools.isEmpty && selected == null) {
          return const Text('School Portal',
              style: TextStyle(
                  color: _kTextDefault,
                  fontSize: 13,
                  fontWeight: FontWeight.w700));
        }

        return GestureDetector(
          onTap: () {
            if (schools.isNotEmpty) {
              _showSchoolPicker(schoolController, schools.toList());
            }
          },
          child: Opacity(
            opacity: ((progress - 0.5) / 0.5).clamp(0.0, 1.0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: _kSelectedBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _kBorderColor),
              ),
              child: Row(children: [
                Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _kBorderColor, width: 1.5),
                      color: Colors.white),
                  child: logoUrl != null && logoUrl.isNotEmpty
                      ? ClipOval(
                      child: Image.network(logoUrl, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                              Icons.school_rounded,
                              size: 14,
                              color: _kSelectedClr)))
                      : const Icon(Icons.school_rounded,
                      size: 14, color: _kSelectedClr),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(selected?.name ?? 'Select School',
                          style: const TextStyle(
                              color: _kTextDefault,
                              fontSize: 11,
                              fontWeight: FontWeight.w700),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      const Text('CORRESPONDENT',
                          style: TextStyle(
                              color: _kSectionLabel,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1)),
                    ],
                  ),
                ),
                const Icon(Icons.unfold_more_rounded,
                    size: 14, color: _kSelectedClr),
              ]),
            ),
          ),
        );
      });
    } catch (_) {
      return const SizedBox.shrink();
    }
  }

  void _showSchoolPicker(
      SchoolController controller, List<dynamic> schools) {
    Get.bottomSheet(
      DraggableScrollableSheet(
        initialChildSize: 0.5,
        minChildSize: 0.3,
        maxChildSize: 0.85,
        expand: false,
        builder: (context, scrollController) {
          return Container(
            decoration: const BoxDecoration(
              color: _kBg,
              borderRadius:
              BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(height: 12),
              Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(
                      color: _kBorderColor,
                      borderRadius: BorderRadius.circular(2))),
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Select School',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _kTextDefault)),
              ),
              const Divider(height: 1, color: _kDividerColor),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: schools.length,
                  itemBuilder: (context, index) {
                    final school     = schools[index];
                    final isSelected = controller.selectedSchool.value?.id == school.id;
                    final logoUrl    = school.logo?['url'] as String?;
                    return ListTile(
                      leading: Container(
                        width: 36, height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: isSelected ? _kSelectedClr : _kBorderColor,
                              width: isSelected ? 2 : 1),
                          color: _kSelectedBg,
                        ),
                        child: logoUrl != null && logoUrl.isNotEmpty
                            ? ClipOval(
                            child: Image.network(logoUrl, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(
                                    Icons.school_rounded,
                                    size: 16,
                                    color: _kSelectedClr)))
                            : const Icon(Icons.school_rounded,
                            size: 16, color: _kSelectedClr),
                      ),
                      title: Text(school.name ?? '',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? _kSelectedClr
                                  : _kTextDefault)),
                      trailing: isSelected
                          ? const Icon(Icons.check_circle_rounded,
                          color: _kSelectedClr, size: 18)
                          : null,
                      onTap: () {
                        controller.selectedSchool.value = school;
                        Get.back();
                      },
                    );
                  },
                ),
              ),
            ]),
          );
        },
      ),
      isScrollControlled: true,
      ignoreSafeArea: false,
      backgroundColor: Colors.transparent,
    );
  }
}

// ─── Menu body ────────────────────────────────────────────────────────────────

class _MenuBody extends StatelessWidget {
  final String role;
  final bool expanded;
  final double progress;
  final void Function(String) onNavigate;
  final ValueNotifier<String> selectedKey;
  final ScrollController scrollController;

  const _MenuBody({
    required this.role,
    required this.expanded,
    required this.progress,
    required this.onNavigate,
    required this.selectedKey,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: SingleChildScrollView(
        controller: scrollController,
        padding: const EdgeInsets.symmetric(vertical: 10),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _getSections(role)
              .map((s) => _SectionBlock(
            section: s,
            expanded: expanded,
            progress: progress,
            onNavigate: onNavigate,
            selectedKey: selectedKey,
          ))
              .toList(),
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────
  // NOTE on "Clubs & Activities" vs "Campus Management":
  //   • "Clubs & Activities" → AppRoutes.CLUBS_ACTIVITIES
  //       (browsing/viewing existing clubs, members, quizzes, leaderboards)
  //   • "Campus Management"  → AppRoutes.CAMPUS_MANAGEMENT_PAGE
  //       (creating/managing clubs and authoring quizzes)
  // This mapping is now applied consistently across every role below —
  // previously Administrator and Vice Principal had these two swapped.
  // ──────────────────────────────────────────────────────────────────────

  /// Builds the role's menu, then makes sure EVERY role has exactly one
  /// "Notifications" entry (pointing at NotificationPage) right after the
  /// first item of the first section.
  static List<_Section> _getSections(String role) {
    final sections = _roleSections(role);

    // Drop any old per-role entries that pointed at the wrong page.
    for (final s in sections) {
      s.items.removeWhere((i) =>
      i.route == '/notifications' || i.route == _kNotificationRoute);
    }

    if (sections.isNotEmpty) {
      final first = sections.first.items;
      first.insert(
        first.isEmpty ? 0 : 1, // right after "Dashboard"
        _Item('Notifications', Icons.notifications_none_rounded,
            _kNotificationRoute),
      );
    }
    return sections;
  }

  static List<_Section> _roleSections(String role) {
    final authCtrl        = Get.isRegistered<AuthController>() ? Get.find<AuthController>() : null;
    final canUploadMarks  = authCtrl?.canUploadMarks ?? false;

    // ── CORRESPONDENT ──────────────────────────────────────────────────────
    if (role == 'correspondent') {
      return [
        _Section('Overview', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.ACCOUNTING_DASHBOARD),
          if (RoleModules.hasModule(role, 'schoolManagement'))
            _Item('School', Icons.business_rounded, AppRoutes.SCHOOL_MANAGEMENT),
         // _Item('Live Trip Control', Icons.business_rounded, AppRoutes.LIVE_TRIP_CONTROL_SCREEN),
          //_Item('Live Trip', Icons.sensors, AppRoutes.LIVE_TRIP),
        ]),
        _Section('Unlock Modules', [
          //_Item('Redeem Code', Icons.local_activity, AppRoutes.redeem_code_page),
          _Item('Register Key', Icons.vpn_key_outlined, AppRoutes.register_key_page),
        ]),
        _Section('Students', [
          _Item('Student Details', Icons.account_circle, AppRoutes.STUDENT_DETAILS),
          _Item('Admission Book', Icons.recent_actors_outlined, AppRoutes.ADMISSION_BOOK),
          _Item('Admission Form', Icons.receipt, AppRoutes.ADMISSION_FORM),
          _Item('Admission Forms', Icons.menu_book, AppRoutes.ADMISSION_FORMS_VIEW),
          _Item('Student Profile Creation', Icons.person_add_alt_1_outlined,
              AppRoutes.STUDENT_PROFILE_CREATION),
          _Item('Student Profile Management', Icons.manage_accounts_rounded,
              AppRoutes.STUDENT_PROFILE_MANAGEMENT),
          _Item('Profile Verification', Icons.perm_contact_calendar_outlined,
              AppRoutes.STUDENT_PROFILE_VERIFICATION),
          _Item('Student Records', Icons.folder_shared_rounded, AppRoutes.STUDENT_RECORDS),
        ]),

        _Section('Academics', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.ATTENDANCE_DASHBOARD),
          _Item('Attendance', Icons.how_to_reg_rounded, AppRoutes.TEACHER_ATTENDANCE),
          _Item('Timetable', Icons.calendar_today_rounded, AppRoutes.TIMETABLE_MANAGEMENT),
          _Item('Homework', Icons.assignment_rounded, AppRoutes.HOMEWORK_MANAGEMENT),
          _Item('Marks Upload', Icons.grade_rounded, AppRoutes.MARKS_UPLOAD),
        ]),

        if (RoleModules.hasModule(role, 'clubs') ||
            RoleModules.hasModule(role, 'campusManagementPage'))
          _Section('Clubs & Activities', [
            if (RoleModules.hasModule(role, 'clubs'))
              _Item('Clubs & Activities', Icons.groups_rounded, AppRoutes.CAMPUS_MANAGEMENT_PAGE),
            if (RoleModules.hasModule(role, 'campusManagementPage'))
              _Item('Campus Management', Icons.account_balance_rounded, AppRoutes.CLUBS_ACTIVITIES),
          ]),

        _Section('Finance', [
          _Item('Bill Book', Icons.book_online_outlined, AppRoutes.BILL_BOOK),
          if (RoleModules.hasModule(role, 'feeCollection'))
            _Item('Fee Collection', Icons.payments_rounded, AppRoutes.FEE_COLLECTION),
          if (RoleModules.hasModule(role, 'feeStructure'))
            _Item('Fee Configuration', Icons.request_quote, AppRoutes.FEE_SETUP),
          _Item('Transactions', Icons.swap_horiz_rounded, '/finance_transactions'),
          if (RoleModules.hasModule(role, 'expenses'))
            _Item('Expenses', Icons.receipt_long_rounded, AppRoutes.EXPENSES),
        ]),

        _Section('Transport', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.TRANSPORTATION_ANALYTICS_DASHBOARD),
          _Item('Driver Module', Icons.group_add_outlined, AppRoutes.DRIVER_MODULE),
          _Item('Bus Module', Icons.directions_bus, AppRoutes.BUS_MODULE),
          _Item('Daily Trip Log', Icons.trip_origin, AppRoutes.DAILY_TRIP_LOG_MODULE),
          _Item('Fuel Log', Icons.gas_meter_outlined, AppRoutes.FUEL_LOG_MODULE),
          _Item('Bus Routes', Icons.roundabout_right, AppRoutes.BUS_ROUTE_MODULE),
        ]),

        _Section('Facilities', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.EB_DASHBOARD),
          _Item('Premises', Icons.apartment, AppRoutes.PREMISES_MODULE),
          _Item('EB Log', Icons.electric_bolt, AppRoutes.EB_LOG_MODULE),
          _Item('Tariff', Icons.featured_play_list_outlined, AppRoutes.TARIFF_MODULE),
        ]),

        _Section('People', [
          _Item('Create Employee Profile', Icons.group_add_outlined, AppRoutes.CREATE_EMPLOYEE_PROFILE),
          _Item('Employee List', Icons.grading, AppRoutes.EMPLOYEE_LIST),
          _Item('Parent List', Icons.accessibility_new_sharp, AppRoutes.PARENT_LIST),
        ]),

        if (RoleModules.hasModule(role, 'announcements') &&
            ApiPermissions.canCreateAnnouncement(role))
          _Section('Communication', [
            _Item('Communications', Icons.campaign_rounded, AppRoutes.COMMUNICATIONS),
          ]),

        _Section('Account', [
          if (RoleModules.hasModule(role, 'subscription'))
            _Item('Subscription', Icons.subscriptions_rounded, AppRoutes.SUBSCRIPTION_MANAGEMENT),
          _Item('Profile', Icons.person_rounded, '/profile'),
          _Item('System', Icons.settings_rounded, '/system-management'),
        ]),
      ];
    }
// ── DRIVER ─────────────────────────────────────────────────────────────
    if (role == 'driver') {
      return [
        _Section('Overview', [
          _Item('Live Trip', Icons.sensors, AppRoutes.LIVE_TRIP),
          _Item('Live Trip Map', Icons.map, AppRoutes.Live_trip_map),
          _Item('Trip Route', Icons.route, AppRoutes.TRIP_ROUTE_VIEW),
        ]),
        _Section('Account', [
          _Item('Profile', Icons.person_rounded, '/profile'),
        ]),
      ];
    }
    // ── ACCOUNTANT ─────────────────────────────────────────────────────────
    if (role == 'accountant') {
      return [
        _Section('Overview', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.ACCOUNTING_DASHBOARD),
        ]),
        _Section('Unlock Modules', [
          //_Item('Redeem Code', Icons.local_activity, AppRoutes.redeem_code_page),
          _Item('Register Key', Icons.vpn_key_outlined, AppRoutes.register_key_page),
        ]),
        _Section('Students', [
          _Item('Student Details', Icons.account_circle, AppRoutes.STUDENT_DETAILS),
          if (RoleModules.hasModule(role, 'studentRecords'))
            _Item('Student Records', Icons.folder_shared_rounded, AppRoutes.STUDENT_RECORDS),
        ]),

        _Section('Finance', [
          if (RoleModules.hasModule(role, 'feeStructure'))
            _Item('Fee Structure', Icons.account_balance_wallet_rounded, AppRoutes.FEE_STRUCTURE),
          _Item('Fee Configuration', Icons.request_quote, AppRoutes.FEE_SETUP),
          if (RoleModules.hasModule(role, 'feeCollection'))
            _Item('Fee Collection', Icons.payments_rounded, AppRoutes.FEE_COLLECTION),
          _Item('Transactions', Icons.swap_horiz_rounded, '/finance_transactions'),
          if (RoleModules.hasModule(role, 'expenses'))
            _Item('Expenses', Icons.receipt_long_rounded, AppRoutes.EXPENSES),
        ]),

        _Section('Clubs & Activities', [
          _Item('Clubs & Activities', Icons.groups_rounded, AppRoutes.CAMPUS_MANAGEMENT_PAGE),
        ]),

        _Section('Facilities', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.EB_DASHBOARD),
          _Item('Premises', Icons.apartment, AppRoutes.PREMISES_MODULE),
          _Item('EB Log', Icons.electric_bolt, AppRoutes.EB_LOG_MODULE),
          _Item('Tariff', Icons.featured_play_list_outlined, AppRoutes.TARIFF_MODULE),
        ]),

        _Section('Account', [
          _Item('Profile', Icons.person_rounded, '/profile'),
        ]),
      ];
    }

    // ── ADMINISTRATOR ──────────────────────────────────────────────────────
    if (role == 'administrator') {
      return [
        _Section('Overview', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.ACCOUNTING_DASHBOARD),
          _Item('School', Icons.business_rounded, AppRoutes.SCHOOL_MANAGEMENT),

        ]),
        _Section('Unlock Modules', [
          //_Item('Redeem Code', Icons.local_activity, AppRoutes.redeem_code_page),
          _Item('Register Key', Icons.vpn_key_outlined, AppRoutes.register_key_page),
        ]),
        _Section('Students', [
          _Item('Student Details', Icons.account_circle, AppRoutes.STUDENT_DETAILS),
          _Item('Admission Book', Icons.recent_actors_outlined, AppRoutes.ADMISSION_BOOK),
          _Item('Admission Form', Icons.receipt, AppRoutes.ADMISSION_FORM),
          _Item('Admission Forms', Icons.menu_book, AppRoutes.ADMISSION_FORMS_VIEW),
          _Item('Student Profile Creation', Icons.person_add_alt_1_outlined,
              AppRoutes.STUDENT_PROFILE_CREATION),
          _Item('Student Management', Icons.manage_accounts_rounded,
              AppRoutes.STUDENT_PROFILE_MANAGEMENT),
          _Item('Profile Verification', Icons.perm_contact_calendar_outlined,
              AppRoutes.STUDENT_PROFILE_VERIFICATION),
          _Item('Student Records', Icons.folder_shared_rounded, AppRoutes.STUDENT_RECORDS),
        ]),

        _Section('Academics', [
          _Item('Attendance Dashboard', Icons.dashboard_rounded, AppRoutes.ATTENDANCE_DASHBOARD),
          _Item('Attendance', Icons.how_to_reg_rounded, AppRoutes.TEACHER_ATTENDANCE),
          _Item('Homework', Icons.assignment_rounded, AppRoutes.HOMEWORK_MANAGEMENT),
          _Item('Marks Upload', Icons.grade_rounded, AppRoutes.MARKS_UPLOAD),
        ]),

        _Section('Clubs & Activities', [
          _Item('Clubs & Activities', Icons.groups_rounded, AppRoutes.CAMPUS_MANAGEMENT_PAGE),
          if (canUploadMarks)
            _Item('Campus Management', Icons.account_balance_rounded, AppRoutes.CLUBS_ACTIVITIES),
        ]),

        _Section('Finance', [
          _Item('Fee Configuration', Icons.request_quote, AppRoutes.FEE_SETUP),
          _Item('Fee Structure', Icons.account_balance_wallet_rounded, AppRoutes.FEE_STRUCTURE),
          if (RoleModules.hasModule(role, 'expenses'))
            _Item('Expenses', Icons.receipt_long_rounded, AppRoutes.EXPENSES),
        ]),

        _Section('Transport', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.TRANSPORTATION_ANALYTICS_DASHBOARD),
          _Item('Bus Analytics', Icons.analytics_rounded, AppRoutes.BUS_ANALYTICS_PAGE),
          _Item('Driver Module', Icons.group_add_outlined, AppRoutes.DRIVER_MODULE),
          _Item('Bus Module', Icons.directions_bus, AppRoutes.BUS_MODULE),
          _Item('Daily Trip Log', Icons.trip_origin, AppRoutes.DAILY_TRIP_LOG_MODULE),
          _Item('Fuel Log', Icons.gas_meter_outlined, AppRoutes.FUEL_LOG_MODULE),
          _Item('Bus Routes', Icons.roundabout_right, AppRoutes.BUS_ROUTE_MODULE),
          _Item('Live Trip', Icons.sensors, AppRoutes.LIVE_TRIP),
          _Item('Live Trip Map', Icons.map, AppRoutes.Live_trip_map),
          _Item('Trip Route', Icons.route, AppRoutes.TRIP_ROUTE_VIEW),
          _Item('Bus Assignment', Icons.assignment_ind_rounded, AppRoutes.BUS_ASSIGNMENT),
          _Item('Geofences', Icons.fmd_good_rounded, AppRoutes.GEOFENCES),
          _Item('Detection Rules', Icons.rule_rounded, AppRoutes.DETECTION_RULES_SCREEN),
          _Item('Fleet Intelligence', Icons.insights_rounded, AppRoutes.FLEET_INTELLIGENCE),

        ]),

        _Section('Facilities', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.EB_DASHBOARD),
          _Item('Premises', Icons.apartment, AppRoutes.PREMISES_MODULE),
          _Item('EB Log', Icons.electric_bolt, AppRoutes.EB_LOG_MODULE),
          _Item('Tariff', Icons.featured_play_list_outlined, AppRoutes.TARIFF_MODULE),
        ]),

        _Section('People', [
          _Item('Create Employee Profile', Icons.group_add_outlined, AppRoutes.CREATE_EMPLOYEE_PROFILE),
          _Item('Employee List', Icons.person_pin_rounded, AppRoutes.EMPLOYEE_LIST),
          _Item('Parent List', Icons.accessibility_new_sharp, AppRoutes.PARENT_LIST),
        ]),

        _Section('Communication', [
          _Item('Communications', Icons.campaign_rounded, AppRoutes.COMMUNICATIONS),
        ]),

        _Section('Account', [
          if (RoleModules.hasModule(role, 'subscription'))
            _Item('Subscription', Icons.subscriptions_rounded, AppRoutes.SUBSCRIPTION_MANAGEMENT),
          _Item('Profile', Icons.person_rounded, '/profile'),
        ]),
      ];
    }

    // ── PRINCIPAL ──────────────────────────────────────────────────────────
    if (role == 'principal') {
      return [
        _Section('Overview', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.ATTENDANCE_DASHBOARD),
        ]),
        _Section('Unlock Modules', [
          //_Item('Redeem Code', Icons.local_activity, AppRoutes.redeem_code_page),
          _Item('Register Key', Icons.vpn_key_outlined, AppRoutes.register_key_page),
        ]),
        _Section('Students', [
          _Item('Student Details', Icons.account_circle, AppRoutes.STUDENT_DETAILS),
          _Item('Admission Book', Icons.recent_actors_outlined, AppRoutes.ADMISSION_BOOK),
          _Item('Admission Form', Icons.receipt, AppRoutes.ADMISSION_FORM),
          _Item('Admission Forms', Icons.menu_book, AppRoutes.ADMISSION_FORMS_VIEW),
          _Item('Student Records', Icons.folder_shared_rounded, AppRoutes.STUDENT_RECORDS),
        ]),

        _Section('Academics', [
          _Item('Timetable', Icons.edit_calendar_rounded, AppRoutes.TIMETABLE_MANAGEMENT1),
          _Item('Marks Upload', Icons.grade_rounded, AppRoutes.MARKS_UPLOAD),
        ]),

        _Section('Clubs & Activities', [
          _Item('Clubs & Activities', Icons.groups_rounded, AppRoutes.CAMPUS_MANAGEMENT_PAGE),
          _Item('Campus Management', Icons.account_balance_rounded, AppRoutes.CLUBS_ACTIVITIES),
        ]),

        _Section('Finance', [
          _Item('Fee Configuration', Icons.request_quote, AppRoutes.FEE_SETUP),
          _Item('Fee Structure', Icons.account_balance_wallet_rounded, AppRoutes.FEE_STRUCTURE),
          if (RoleModules.hasModule(role, 'expenses'))
            _Item('Expenses', Icons.receipt_long_rounded, AppRoutes.EXPENSES),
          _Item('Transactions', Icons.swap_horiz_rounded, '/finance_transactions'),
        ]),

        _Section('Transport', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.TRANSPORTATION_ANALYTICS_DASHBOARD),
          _Item('Driver Module', Icons.group_add_outlined, AppRoutes.DRIVER_MODULE),
          _Item('Bus Module', Icons.directions_bus, AppRoutes.BUS_MODULE),
          _Item('Daily Trip Log', Icons.trip_origin, AppRoutes.DAILY_TRIP_LOG_MODULE),
          _Item('Fuel Log', Icons.gas_meter_outlined, AppRoutes.FUEL_LOG_MODULE),
          _Item('Bus Routes', Icons.roundabout_right, AppRoutes.BUS_ROUTE_MODULE),
        ]),

        _Section('Facilities', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.EB_DASHBOARD),
          _Item('Premises', Icons.apartment, AppRoutes.PREMISES_MODULE),
          _Item('EB Log', Icons.electric_bolt, AppRoutes.EB_LOG_MODULE),
          _Item('Tariff', Icons.featured_play_list_outlined, AppRoutes.TARIFF_MODULE),
        ]),

        _Section('People', [
          _Item('Create Employee Profile', Icons.group_add_outlined, AppRoutes.CREATE_EMPLOYEE_PROFILE),
          _Item('Employee List', Icons.person_pin_rounded, AppRoutes.EMPLOYEE_LIST),
          _Item('Parent List', Icons.accessibility_new_sharp, AppRoutes.PARENT_LIST),
        ]),

        _Section('Communication', [
          _Item('Communications', Icons.campaign_rounded, AppRoutes.COMMUNICATIONS),
        ]),

        _Section('Account', [
          if (RoleModules.hasModule(role, 'subscription'))
            _Item('Subscription', Icons.subscriptions_rounded, AppRoutes.SUBSCRIPTION_MANAGEMENT),
          _Item('Profile', Icons.person_rounded, '/profile'),
        ]),
      ];
    }

    // ── VICE PRINCIPAL ─────────────────────────────────────────────────────
    if (role == 'viceprincipal') {
      return [
        _Section('Overview', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.ATTENDANCE_DASHBOARD),
        ]),

        _Section('Students', [
          _Item('Student Details', Icons.account_circle, AppRoutes.STUDENT_DETAILS),
        ]),

        _Section('Academics', [
          _Item('Attendance', Icons.how_to_reg_rounded, AppRoutes.TEACHER_ATTENDANCE),
          _Item('Homework', Icons.assignment_rounded, AppRoutes.HOMEWORK_MANAGEMENT),
          _Item('Timetable', Icons.edit_calendar_rounded, AppRoutes.TIMETABLE_MANAGEMENT1),
          if (canUploadMarks)
            _Item('Marks Upload', Icons.grade_rounded, AppRoutes.MARKS_UPLOAD),
        ]),

        _Section('Clubs & Activities', [
          _Item('Clubs & Activities', Icons.groups_rounded, AppRoutes.CAMPUS_MANAGEMENT_PAGE),
          _Item('Campus Management', Icons.account_balance_rounded, AppRoutes.CLUBS_ACTIVITIES),
        ]),

        _Section('Finance', [
          _Item('Fee Configuration', Icons.request_quote, AppRoutes.FEE_SETUP),
          _Item('Fee Structure', Icons.account_balance_wallet_rounded, AppRoutes.FEE_STRUCTURE),
          if (RoleModules.hasModule(role, 'expenses'))
            _Item('Expenses', Icons.receipt_long_rounded, AppRoutes.EXPENSES),
          _Item('Transactions', Icons.swap_horiz_rounded, '/finance_transactions'),
        ]),

        _Section('Transport', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.TRANSPORTATION_ANALYTICS_DASHBOARD),
          _Item('Driver Module', Icons.group_add_outlined, AppRoutes.DRIVER_MODULE),
          _Item('Bus Module', Icons.directions_bus, AppRoutes.BUS_MODULE),
          _Item('Daily Trip Log', Icons.trip_origin, AppRoutes.DAILY_TRIP_LOG_MODULE),
          _Item('Fuel Log', Icons.gas_meter_outlined, AppRoutes.FUEL_LOG_MODULE),
          _Item('Bus Routes', Icons.roundabout_right, AppRoutes.BUS_ROUTE_MODULE),
        ]),

        _Section('Facilities', [
          _Item('Premises', Icons.apartment, AppRoutes.PREMISES_MODULE),
          _Item('EB Log', Icons.electric_bolt, AppRoutes.EB_LOG_MODULE),
          _Item('Tariff', Icons.featured_play_list_outlined, AppRoutes.TARIFF_MODULE),
        ]),

        _Section('People', [
          _Item('Create Employee Profile', Icons.group_add_outlined, AppRoutes.CREATE_EMPLOYEE_PROFILE),
          _Item('Employee List', Icons.person_pin_rounded, AppRoutes.EMPLOYEE_LIST),
          _Item('Parent List', Icons.accessibility_new_sharp, AppRoutes.PARENT_LIST),
        ]),

        _Section('Communication', [
          _Item('Communications', Icons.campaign_rounded, AppRoutes.COMMUNICATIONS),
        ]),

        _Section('Account', [
          _Item('Profile', Icons.person_rounded, '/profile'),
        ]),
      ];
    }

    // ── TEACHER ────────────────────────────────────────────────────────────
    if (role == 'teacher') {
      return [
        _Section('Overview', [
          _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.ATTENDANCE_DASHBOARD),
        ]),

        _Section('My Work', [
          _Item('My Schedule', Icons.class_rounded, AppRoutes.SCHEDULE_OF_TEACHER),
          _Item('Attendance', Icons.how_to_reg_rounded, AppRoutes.TEACHER_ATTENDANCE),
          _Item('Timetable', Icons.calendar_today_rounded, AppRoutes.TIMETABLE_MANAGEMENT),
          _Item('Homework', Icons.assignment_rounded, AppRoutes.HOMEWORK_MANAGEMENT),
          _Item('Marks Upload', Icons.grade_rounded, AppRoutes.MARKS_UPLOAD),
        ]),

        _Section('Clubs & Activities', [
          _Item('Clubs & Activities', Icons.groups_rounded, AppRoutes.CAMPUS_MANAGEMENT_PAGE),
        ]),

        _Section('Facilities', [
          _Item('Premises', Icons.apartment, AppRoutes.PREMISES_MODULE),
        ]),

        _Section('Communication', [
          _Item('Communications', Icons.campaign_rounded, AppRoutes.COMMUNICATIONS),
        ]),

        _Section('Account', [
          _Item('Profile', Icons.person_rounded, '/profile'),
        ]),
      ];
    }

    // ── DEFAULT ────────────────────────────────────────────────────────────
    return [
      _Section('Overview', [
        _Item('Dashboard', Icons.dashboard_rounded, AppRoutes.ACCOUNTING_DASHBOARD),
      ]),
      _Section('Account', [
        _Item('Profile', Icons.person_rounded, '/profile'),
      ]),
    ];
  }
}

// ─── Section block ────────────────────────────────────────────────────────────

class _SectionBlock extends StatelessWidget {
  final _Section section;
  final bool expanded;
  final double progress;
  final void Function(String) onNavigate;
  final ValueNotifier<String> selectedKey;

  const _SectionBlock({
    required this.section,
    required this.expanded,
    required this.progress,
    required this.onNavigate,
    required this.selectedKey,
  });

  @override
  Widget build(BuildContext context) {
    if (section.items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (expanded && progress > 0.5)
          Opacity(
            opacity: ((progress - 0.5) / 0.5).clamp(0.0, 1.0),
            child: Padding(
              padding: const EdgeInsets.only(left: 20, top: 18, bottom: 6),
              child: Text(
                section.title.toUpperCase(),
                style: const TextStyle(
                    color: _kSectionLabel,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.3),
              ),
            ),
          ),
        ...section.items.map((item) => _NavItem(
          item: item,
          expanded: expanded,
          progress: progress,
          onNavigate: onNavigate,
          selectedKey: selectedKey,
        )),
      ],
    );
  }
}

// ─── Nav item ─────────────────────────────────────────────────────────────────

class _NavItem extends StatelessWidget {
  final _Item item;
  final bool expanded;
  final double progress;
  final void Function(String) onNavigate;
  final ValueNotifier<String> selectedKey;

  const _NavItem({
    required this.item,
    required this.expanded,
    required this.progress,
    required this.onNavigate,
    required this.selectedKey,
  });

  bool _isActive(String sel) {
    if (sel == item.route) return true;
    return sel.split('?')[0] == item.route.split('?')[0];
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: selectedKey,
      builder: (context, sel, _) {
        final active = _isActive(sel);
        final icon = Icon(item.icon,
            size: 20, color: active ? _kSelectedClr : _kIconDefault);

        return Tooltip(
          message: expanded ? '' : item.label,
          child: GestureDetector(
            onTap: () => onNavigate(item.route),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              padding: EdgeInsets.symmetric(
                  horizontal: progress > 0.8 ? 12 : 0, vertical: 10),
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(
                color: active ? _kSelectedBg : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: progress > 0.3
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 24,
                    // Unread-count badge only on the Notifications item.
                    child: item.route == _kNotificationRoute
                        ? NotificationBadge(right: -4, top: -4, child: icon)
                        : icon,
                  ),
                  if (progress > 0.6)
                    Expanded(
                      child: Opacity(
                        opacity: ((progress - 0.6) / 0.4).clamp(0.0, 1.0),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Text(
                            item.label,
                            style: TextStyle(
                              color: active ? _kSelectedClr : _kTextDefault,
                              fontSize: 13,
                              fontWeight:
                              active ? FontWeight.w600 : FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ─── Footer ───────────────────────────────────────────────────────────────────

class _Footer extends StatelessWidget {
  final bool expanded;
  final double progress;
  const _Footer({required this.expanded, required this.progress});

  @override
  Widget build(BuildContext context) {
    AuthController? auth;
    try {
      auth = Get.isRegistered<AuthController>() ? Get.find<AuthController>() : null;
    } catch (_) {}

    return ClipRect(
      child: Container(
        decoration: const BoxDecoration(
          color: _kFooterBg,
          border: Border(top: BorderSide(color: _kDividerColor)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: progress > 0.25
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                Container(
                  width: 32, height: 32,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                        colors: [Color(0xFF60A5FA), Color(0xFF2563EB)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: auth == null
                        ? const Icon(Icons.person, color: Colors.white, size: 16)
                        : Obx(() {
                      final name   = auth?.user.value?.userName ?? 'U';
                      final letter = name.isNotEmpty
                          ? name.substring(0, 1).toUpperCase()
                          : 'U';
                      return Text(letter,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13));
                    }),
                  ),
                ),
                if (progress > 0.25 && auth != null)
                  Expanded(
                    child: ClipRect(
                      child: Opacity(
                        opacity: ((progress - 0.25) / 0.75).clamp(0.0, 1.0),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Obx(() => Text(
                                auth?.user.value?.userName ?? 'User',
                                style: const TextStyle(
                                    color: _kTextDefault,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              )),
                              Obx(() => Text(
                                auth?.user.value?.email ?? '',
                                style: const TextStyle(
                                    color: _kSectionLabel, fontSize: 10),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              )),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            GestureDetector(
              key: const Key('admin_logout_button'),
              onTap: () => _confirmLogout(auth),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: progress > 0.3
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.logout_rounded,
                        size: 18, color: _kLogoutClr),
                    if (progress > 0.3)
                      Expanded(
                        child: ClipRect(
                          child: Opacity(
                            opacity:
                            ((progress - 0.3) / 0.7).clamp(0.0, 1.0),
                            child: const Padding(
                              padding: EdgeInsets.only(left: 10),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: NeverScrollableScrollPhysics(),
                                child: Text('Logout',
                                  style: TextStyle(
                                      color: _kLogoutClr,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),

                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmLogout(AuthController? auth) {
    Get.dialog(AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Logout',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: const Text('Are you sure you want to logout?'),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
        ElevatedButton(
          key: const Key('confirm_logout_button'),
          onPressed: () {
            if (Get.isRegistered<UserSession>()) {
              final userSession = Get.find<UserSession>();
              userSession.token    = null;
              userSession.schoolId = null;
              userSession.role     = null;
              userSession.update();
            }
            if (Get.isRegistered<SchoolController>()) {
              Get.find<SchoolController>().clearSessionData();
            }
            // The controller is permanent, so wipe it on logout — otherwise
            // the next user on this device would briefly see the old count.
            if (Get.isRegistered<NotificationController>()) {
              Get.delete<NotificationController>(force: true);
            }
            Get.back();
            if (auth != null) auth.logout();
            Get.offAllNamed(AppRoutes.LOGIN);
          },
          style: ElevatedButton.styleFrom(backgroundColor: _kLogoutClr),
          child:
          const Text('Logout', style: TextStyle(color: Colors.white)),
        ),
      ],
    ));
  }
}

// ─── Models ───────────────────────────────────────────────────────────────────

class _Section {
  final String title;
  final List<_Item> items;
  _Section(this.title, this.items);
}

class _Item {
  final String label;
  final IconData icon;
  final String route;
  _Item(this.label, this.icon, this.route);
}