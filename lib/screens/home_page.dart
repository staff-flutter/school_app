import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:school_app/screens/Attendence_page.dart';
import '../controllers/announcement_controller.dart';
import '../controllers/module_access_controller.dart';
import '../controllers/school_controller.dart';
import 'module_locked_page.dart';
import 'parent_profile_page.dart';
import 'profile_selection_page.dart';
import 'student_profile_page.dart';
import 'time_table_page.dart';



import '../controllers/my_children_controller.dart';
import '../controllers/timetable_controller.dart';
import '../core/theme/app_theme.dart';
import '../services/user_session.dart';
// import '../screens/announcements_page.dart'; // TODO: announcements_page.dart not provided
import '../widgets/wrapper_with_no_navbar.dart';
import 'Assignments_page.dart';
// import 'Attendence_page.dart'; // TODO: file not provided in merge
import 'Notice_board_ui.dart';
// import 'Nticeboard_ui.dart'; // TODO: file not provided in merge
import 'clubs&activities_page.dart';
import 'fee_details_page.dart';
import 'marks_list_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}



class _HomePageState extends State<HomePage> {
  final access = Get.put(ModuleAccessController());

  @override
  void initState() {
    super.initState();
    final children = Get.find<MyChildrenController>();
    void reload() {
      final id = children.selectedChild['_id']?.toString();
      if (id != null) access.loadForStudent(id);
    }
    reload();
    ever(children.selectedChild, (_) => reload());
  }


  // -----------------------------------  BUILD METHOD  ------------------------------------------


  @override
  Widget build(BuildContext context) {
    final session = Get.find<UserSession>();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
          backgroundColor: AppTheme.appBackground,
          body:  Stack(
            children: <Widget>[
              Positioned(
                  top:0,left:0,right: 0,


                  // ----------------------------------  HEADER IMAGE  ----------------------------------------------


                  child: Image.asset('assets/images/Scientific UI background design header.png',width: MediaQuery.sizeOf(context).width, fit: BoxFit.cover,)
              ),
              SafeArea(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    padding: EdgeInsets.only(left: 18,right: 18,bottom: 18,top: 50),
                    height: MediaQuery.sizeOf(context).height*0.70,
                    width: MediaQuery.sizeOf(context).width,
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.only(topRight: Radius.circular(20),topLeft: Radius.circular(20))
                    ),
                
                
                  // --------------------------------  GRID VIEW  ---------------------------------------------
                
                
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('QUICK ACCESS',style: TextStyle(fontSize: 15,fontWeight: FontWeight.bold,color: Colors.grey),),
                      SizedBox(height: 30,),
                      Expanded(
                        child: GridView.count(
                          crossAxisCount: 3, // 2 columns, creating a 2x2 grid for 4 items
                          crossAxisSpacing: 8, // Horizontal space between icons
                          mainAxisSpacing: 20,  // Vertical space between icons
                          children:  [

                         // -------------------------------  ATTENDANCE PAGE  --------------------------------------------

                            _buildHomeItem(
                              iconPath: 'assets/images/Attendance_icon.png',
                              label: 'Attendance',
                              moduleKey: 'ATTENDANCE',
                              onTap: () => Get.to(() =>  const AttendancePage()),
                            ),

                         // --------------------------------  FEE DETAILS PAGE  -------------------------------------------

                            _buildHomeItem(
                              iconPath: 'assets/images/coin_transparent.png',
                              label: 'FeeDetails',
                              onTap: () => Get.to(() => const FeeDetailsFirstPage())?.then((_) {
                                final id = Get.find<MyChildrenController>().selectedChild['_id']?.toString();
                                if (id != null) Get.find<ModuleAccessController>().loadForStudent(id);
                              }),                    ),

                          // --------------------------------  MARK LIST PAGE  ----------------------------------------------

                            _buildHomeItem(
                              iconPath: 'assets/images/marklist_icon.png',
                              label: 'Marks List',
                              moduleKey: 'MARKS',
                              onTap: () => Get.to(() =>  MarksList()),
                            ),

                          // ---------------------------------  TIME TABLE PAGE  ----------------------------------------------

                            _buildHomeItem(
                              iconPath: 'assets/images/timetable_icon.png',
                              label: 'Timetable',
                              moduleKey: 'TIMETABLE',
                              onTap: () => Get.to(() => MainWrapperWithNoNavBar(child: const TimeTablePage())),
                            ),

                         // -----------------------------------  CLUBS & ACTIVITIES PAGE  --------------------------------------

                            _buildHomeItem(
                              iconPath: 'assets/images/clubs&activities_icon.png',
                              label: 'Clubs & Activities',
                              moduleKey: 'CLUB',
                              onTap: () => Get.to(() => const ClubAndActivitiesPage()),
                            ),

                          // ----------------------------------  HOMEWORK PAGE  -------------------------------------------------

                            _buildHomeItem(
                              iconPath: 'assets/images/homework_icon.png',
                              label: 'Homework',
                              moduleKey: 'HOMEWORK',
                              onTap: () => Get.to(() =>const AssignmentUI()),
                            ),

                          // -----------------------------------  STUDENT PROFILE  ------------------------------------------------

                            _buildHomeItem(
                              iconPath: 'assets/images/studentprofile_icon.png',
                              label: 'Student Profile',
                              onTap: () {
                                Get.put(SchoolController());
                                Get.to(() => MainWrapperWithNoNavBar(
                                  child: ProfilePage(schoolId: session.schoolId ?? ''),
                                ));
                              },
                            ),

                          // -----------------------------------  PARENT PROFILE  --------------------------------------------------


                            _buildHomeItem(
                              key: const Key('parent_profile_home_button'),
                              iconPath: 'assets/images/parentprofile_icon.png',
                              label: 'Parent Profile',
                              onTap: () => Get.to(() => MainWrapperWithNoNavBar(child: const ParentProfile())),
                            ),

                          // ------------------------------------  NOTICE BOARD  ----------------------------------------------------
                            _buildHomeItem(
                              iconPath: 'assets/images/noticeboard_icon.png',
                              label: 'Notice Board',
                              moduleKey: 'ANNOUNCEMENT',
                              onTap: () => Get.to(
                                    () => const NoticeBoardScreenUi(),
                                binding: BindingsBuilder(() {
                                  // Only register if not already registered (it may already be alive)
                                  if (!Get.isRegistered<AnnouncementController>()) {
                                    Get.put(AnnouncementController());
                                  }
                                }),
                              ),
                            ),


                            // Column(
                            //   children: [
                            //     InkWell(
                            //         onTap: () {
                            //           Navigator.push(
                            //             context,
                            //             MaterialPageRoute(builder: (context) =>  NoticeBoardScreen()),
                            //           );
                            //         },
                            //         child: Image.asset('assets/images/noticeboard_icon.png', width: 50, height: 50,)
                            //     ),
                            //     SizedBox(height: 10),
                            //     Text('Notice Board',style: TextStyle(color: Colors.black,fontSize: 12),)
                            //   ],
                            // ),
                          ],
                        ),
                      ),
                    ],
                  ),
                                ),
                ),
              ),
                ]
          )

      ),
    );
  }
}
Widget _buildHomeItem({
  Key? key,
  required String iconPath,
  required String label,
  required VoidCallback onTap,
  String? moduleKey,
}) {
  Widget tile(bool locked) => Column(
    key: key,
    children: [
      Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          splashColor: Colors.blue.withOpacity(0.2),
          highlightColor: Colors.blue.withOpacity(0.1),
          onTap: () async {
            await Future.delayed(const Duration(milliseconds: 150));
            if (locked) {
              Get.to(() => ModuleLockedPage(moduleName: label));
            } else {
              onTap();
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(10.0),
            child: Stack(clipBehavior: Clip.none, children: [
              Opacity(
                opacity: locked ? 0.4 : 1,
                child: Image.asset(iconPath, width: 40, height: 40),
              ),
              if (locked)
                const Positioned(
                  right: -4,
                  bottom: -4,
                  child: Icon(Icons.lock, size: 16, color: Colors.black54),
                ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(label, style: const TextStyle(fontSize: 10)),
    ],
  );

  if (moduleKey == null) return tile(false);   // no Obx for ungated tiles

  final access = Get.find<ModuleAccessController>();
  return Obx(() => tile(!access.isUnlocked(moduleKey)));
}