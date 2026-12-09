import 'package:get/get.dart';
import 'package:school_app/screens/login_view.dart';
import 'package:school_app/screens/splash_view.dart';
import 'package:school_app/screens/dashboard_view.dart';
import 'package:school_app/bindings/dashboard_binding.dart';
import 'package:school_app/screens/students_view.dart';
import 'package:school_app/bindings/students_binding.dart';
import 'package:school_app/screens/attendance_view.dart';
import 'package:school_app/controllers/parent_attendance_controller.dart';
import 'package:school_app/bindings/old_attendance_binding.dart';
import 'package:school_app/screens/simple_communications_view.dart';
import 'package:school_app/bindings/communications_binding.dart';
import 'package:school_app/screens/campus_management_view.dart';

class AppRoutes {
  static const String TIMETABLE_MANAGEMENT  = '/timetable-management';
  static const String TIMETABLE_MANAGEMENT1 = '/timetable-management';

  static const String MARKS_UPLOAD        = '/marks-upload';
  static const String HOMEWORK_MANAGEMENT = '/homework-management';
  static const String SPLASH              = '/splash';
  static const String ONBOARDING              = '/onboarding';

  static const String LOGIN               = '/login';
  static const String CREATE_SCHOOL       = '/create-school';
  static const String SCHOOL_MANAGEMENT   = '/school-management';
  static const String DASHBOARD           = '/accounting-dashboard';
  static const String ATTENDANCE_DASHBOARD = '/attendance-dashboard';
  static const String ACCOUNTING_DASHBOARD = '/accounting-dashboard';
  static const String FEE_COLLECTION      = '/fee-collection';
  static const String EXPENSES            = '/expenses';
  static const String SCHEDULE_OF_TEACHER = '/schedule-of-teacher';
  static const String CREATE_EMPLOYEE_PROFILE = '/create-employee-profile';
  static const String EMPLOYEE_LIST       = '/employee-list';
  static const String PARENT_LIST         = '/parent-list';


  static const String FEE_STRUCTURE       = '/fee-structure';
  static const String FEE_CONFIGURATION   = '/fee-configuration';
  //replacing the above two routes with one which is below
  static const String FEE_SETUP           = '/fee-setup';

  static const String BILL_BOOK           = '/bill-book';
  static const String ADMISSION_FORM      = '/admission-form';
  static const String ADMISSION_FORMS_VIEW = '/admission-forms-view';
  static const String ADMISSION_BOOK       = '/admission-book';
  static const String STUDENT_DETAILS     = '/student-details';
  static const String ADMISSION_FORM_DETAIL_VIEW = '/admission-Form-DetailView';


  static const String REPORTS             = '/reports';
  static const String STUDENT_MANAGEMENT  = '/student-management';
  static const String ACADEMICS           = '/academics';
  static const String COMMUNICATIONS      = '/communications';
  static const String CLUBS_ACTIVITIES    = '/clubs-activities';
  static const String CAMPUS_MANAGEMENT_PAGE = '/campus-management-page';
  static const String CLUB_DETAIL         = '/club-detail';
  static const String ATTENDANCE          = '/attendance';
  static const String TEACHER_ATTENDANCE  = '/teacher-attendance';
  static const String STUDENT_MARKS_LIST  = '/student_marks_list';

  static const String STUDENT_RECORDS             = '/student-records';
  static const String STUDENT_PROFILE_CREATION    = '/student-profile-creation';
  // ── NEW ──────────────────────────────────────────────────────────────────
  static const String STUDENT_PROFILE_MANAGEMENT  = '/student-profile-management';
  // ─────────────────────────────────────────────────────────────────────────
  static const String STUDENT_PROFILE_VERIFICATION = '/student-profile-verification';
  static const String SUBSCRIPTION_MANAGEMENT     = '/subscription-management';
  static const String teacherClasses              = '/my-classes';

  // Transport Routes
  static const String DRIVER_MODULE     = '/driver-module';
  static const String BUS_MODULE        = '/bus-module';
  static const String DAILY_TRIP_LOG_MODULE = '/daily-trip-log-module';
  static const String FUEL_LOG_MODULE = '/fuel_log_module';
  static const String BUS_ROUTE_MODULE = '/bus-routes-page';
  static const String TRANSPORTATION_ANALYTICS_DASHBOARD = '/transportation-analytics-dashboard';


  // EB Routes
  static const String PREMISES_MODULE = '/premises-module';
  static const String EB_LOG_MODULE = '/eb-log-module';
  static const String TARIFF_MODULE = '/tariff-module';
  static const String EB_DASHBOARD = '/eb-dashboard';

  // Bus Live Tracking
  static const String LIVE_TRIP_CONTROL_SCREEN = '/live-trip-control-screen';
  static const String Live_trip_map = '/live-trip-map';
  static const LIVE_TRIP = '/live-trip';
  static const PARENT_BUS_TRIP_DETAILS_PAGE = '/parent-bus-trip-details-page';
  static const TRIP_ROUTE_VIEW = '/trip-route-view';
  static const BUS_ASSIGNMENT = '/bus-assignment';
  static const BUS_ANALYTICS_PAGE = '/bus-analytics-page';
  static const GEOFENCES  = '/geofences';
  static const DETECTION_RULES_SCREEN = '/detection-rules-screen';
  static const FLEET_INTELLIGENCE = '/fleet-intelligence';

  // Key Activation

  static const String redeem_code_page = '/redeem-code';
  static const String register_key_page = '/register-key-page';


  // Backward compatibility aliases
  static const String timetableManagement   = TIMETABLE_MANAGEMENT;
  static const String homeworkManagement    = HOMEWORK_MANAGEMENT;
  static const String splash                = SPLASH;
  static const String login                 = LOGIN;
  static const String createSchool          = CREATE_SCHOOL;
  static const String schoolManagement      = SCHOOL_MANAGEMENT;
  static const String dashboard             = DASHBOARD;
  static const String accountingDashboard   = ACCOUNTING_DASHBOARD;
  static const String feeCollection         = FEE_COLLECTION;
  static const String expenses              = EXPENSES;
  static const String feeStructure          = FEE_STRUCTURE;
  static const String reports               = REPORTS;
  static const String studentManagement     = STUDENT_MANAGEMENT;
  static const String academics             = ACADEMICS;
  static const String communications        = COMMUNICATIONS;
  static const String clubsActivities       = CLUBS_ACTIVITIES;
  static const String campusManagementPage  = CAMPUS_MANAGEMENT_PAGE;
  static const String clubDetail            = CLUB_DETAIL;
  static const String attendance            = ATTENDANCE;
  static const String studentRecords        = STUDENT_RECORDS;
  static const String subscriptionManagement = SUBSCRIPTION_MANAGEMENT;
  static const String transactiondetail     = transactionDetail;


  static const String students              = '/students';
  static const String announcements         = '/announcements';
  static const String transactionDetail     = '/transaction_detail';
  static const String receiptDetail         = '/receipt_detail';



  static List<GetPage> routes = [
    GetPage(name: login,     page: () => LoginView()),
    GetPage(
      name: dashboard,
      page: () => const DashboardView(),
      binding: DashboardBinding(),
    ),
    GetPage(
      name: students,
      page: () => StudentsView(),
      binding: StudentsBinding(),
    ),
    GetPage(
      name: attendance,
      page: () => AttendanceView(),
      binding: OldAttendanceBinding(),
    ),
    GetPage(
      name: '${attendance}/student',
      page: () => AttendanceView(),
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<ParentAttendanceController>()) {
          Get.put(ParentAttendanceController());
        }
      }),
    ),
    GetPage(
      name: announcements,
      page: () => const SimpleCommunicationsView(),
      binding: CommunicationsBinding(),
    ),
    GetPage(
      name: clubsActivities,
      page: () => const CampusManagementView(),
    ),
  ];
}