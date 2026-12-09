class RoleModules {
  static const Map<String, List<String>> _roleModules = {
    'correspondent': [
      'dashboard', 'users', 'schools', 'schoolManagement', 'classes', 'sections', 'teacherAssignments',
      'students', 'studentRecords', 'feeStructure', 'feeCollection', 'attendance',
      'expenses', 'announcements', 'clubs', 'clubVideos', 'financeLedger',
//<<<<<<< Updated upstream
      'auditLogs', 'deleteArchive', 'subscription','userManagement','reports','transactions',
      'teachers', 'campusManagementPage','marks.view'

//>>>>>>> Stashed changes
    ],
    'administrator': [
      'dashboard', 'users', 'schoolManagement', 'classes', 'sections', 'teacherAssignments',
      'students', 'studentRecords', 'feeStructure', 'attendance',
      'announcements', 'clubs', 'clubVideos', 'auditLogs','userManagement','teachers','marks.view', 'marks.upload'
    ],
    'principal': [
      'dashboard', 'students', 'studentRecords', 'feeStructure', 'attendance','transactions','teachers',
      'expenses', 'announcements', 'clubs', 'clubVideos', 'financeLedger','userManagement','reports','marks.view', 'marks.upload'
    ],
    'viceprincipal': [
      'reports','dashboard', 'students', 'attendance', 'announcements', 'clubs', 'clubVideos','userManagement','marks.view', 'marks.upload'
    ],
    'teacher': [
      'dashboard', 'myClasses', 'mySections', 'students', 'attendance',
      'announcements', 'clubs', 'clubVideos','userManagement','marks.view', 'marks.upload'
    ],
    'accountant': [
      'dashboard', 'students', 'studentRecords', 'feeStructure', 'feeCollection',
      'expenses', 'financeLedger', 'clubs', 'clubVideos','reports','transactions'
    ],
    'parent': [
      'dashboard', 'myChildren', 'attendance', 'announcements', 'clubs', 'clubVideos'
    ],
    'driver': [
      'dashboard', 'transport', 'drivers', 'buses', 'dailyTripLogs', 'fuelLogs', 'busRoutes',
      'liveTrip', 'liveTripMap', 'tripRoute',
    ],
  };

  static List<String> getVisibleModules(String role) {
    return _roleModules[role.toLowerCase()] ?? [];
  }

  static bool hasModule(String role, String module) {
    return getVisibleModules(role).contains(module);
  }

  // Feature flags for specific actions
  static bool allowDeleteButtons(String role) {
    return role.toLowerCase() == 'correspondent';
  }

  static bool allowEditSchool(String role) {
    return role.toLowerCase() == 'correspondent';
  }

  static bool allowFeeCollection(String role) {
    final r = role.toLowerCase();
    return r == 'correspondent' || r == 'accountant';
  }

  static bool allowAttendanceMarking(String role) {
    final r = role.toLowerCase();
    return r == 'teacher' || r == 'correspondent';
  }

  static bool allowRoleAssignment(String role) {
    return role.toLowerCase() == 'correspondent';
  }

  static bool allowExpenseApproval(String role) {
    return role.toLowerCase() == 'correspondent';
  }

  static bool allowAuditView(String role) {
    final r = role.toLowerCase();
    return ['correspondent', 'administrator', 'principal', 'viceprincipal'].contains(r);
  }

  // Module access permissions with read/write levels
  static String getModulePermission(String role, String module) {
    final r = role.toLowerCase();

    switch (module) {
      case 'students':
        if (r == 'teacher') return 'classScopedReadOnly';
        if (r == 'accountant') return 'financeView';
        if (['principal', 'viceprincipal'].contains(r)) return 'readOnly';
        return 'full';

      case 'studentRecords':
        if (r == 'administrator') return 'readOnlyExceptAssign';
        if (r == 'principal') return 'viewAndRevert';
        if (r == 'accountant') return 'fullFinance';
        return 'full';

      case 'feeStructure':
        if (r == 'principal') return 'readOnly';
        return 'full';

      case 'attendance':
        if (r == 'teacher') return 'markAndView';
        if (['principal', 'viceprincipal'].contains(r)) return 'reportsOnly';
        if (r == 'parent') return 'ownChildrenOnly';
        return 'full';

      case 'expenses':
        if (r == 'principal') return 'viewOnly';
        return 'full';

      case 'announcements':
        if (['viceprincipal', 'teacher', 'parent'].contains(r)) return 'readOnly';
        return 'full';

      case 'financeLedger':
        if (r == 'principal') return 'readOnly';
        return 'full';
      case 'drivers':
      case 'buses':
      case 'busRoutes':
      case 'transport':
        if (r == 'driver') return 'readOnly';
        if (['principal', 'viceprincipal'].contains(r)) return 'readOnly';
        return 'full';

      case 'dailyTripLogs':
      case 'fuelLogs':
      case 'liveTrip':
        if (r == 'driver') return 'full';
        if (['principal', 'viceprincipal'].contains(r)) return 'readOnly';
        return 'full';

      case 'liveTripMap':
      case 'tripRoute':
        if (r == 'parent') return 'ownChildrenOnly';
        if (['principal', 'viceprincipal'].contains(r)) return 'readOnly';
        return 'full';
      default:
        return 'full';
    }
  }

  // Screen access control
  static bool canAccessScreen(String role, String screenName) {
    final roleModules = getVisibleModules(role);

    switch (screenName.toLowerCase()) {
      case 'profileview':
      case 'enhancedprofileview':
        return true; // All roles can access profile
      case 'studentsview':
      case 'studentmanagementview':
        return roleModules.contains('schoolManagement');
      case 'academicsview':
        return roleModules.contains('classes') || roleModules.contains('sections');
      case 'feecollectionview':
        return roleModules.contains('feeCollection');
      case 'expensesview':
        return roleModules.contains('expenses');
      case 'attendanceview':
        return roleModules.contains('attendance');
      case 'communicationsview':
        return roleModules.contains('announcements');
      case 'clubsactivitiesview':
        return roleModules.contains('clubs');
      case 'reportsview':
        return roleModules.contains('financeLedger');
      case 'studentrecordsview':
      case 'student-records':
        return roleModules.contains('studentRecords');
      case 'subscriptionmanagementview':
        return roleModules.contains('subscription');
      case 'schoolmanagementview':
        return roleModules.contains('schoolManagement');

      case 'campusmanagementview':
        return roleModules.contains('clubs');

      case 'clubsactivitiesview':
        return roleModules.contains('clubs');
      case 'livetrippage':
        return roleModules.contains('liveTrip');
      case 'livetripmappage':
        return roleModules.contains('liveTripMap');
      case 'triprouteview':
        return roleModules.contains('tripRoute');
      case 'driverdirectoryscreen':
        return roleModules.contains('drivers');
      case 'busdirectoryscreen':
        return roleModules.contains('buses');
      case 'dailytriplogdirectoryscreen':
        return roleModules.contains('dailyTripLogs');
      case 'fuelloglistscreen':
        return roleModules.contains('fuelLogs');
      case 'busroutelistscreen':
        return roleModules.contains('busRoutes');
      case 'transportationanalyticsscreen':
        return roleModules.contains('transport');
      default:
        return true;
    }
  }
}