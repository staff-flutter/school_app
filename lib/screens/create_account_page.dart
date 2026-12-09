import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/auth_controller.dart';

class CreateAccountPage extends StatefulWidget {
  const CreateAccountPage({super.key});

  @override
  State<CreateAccountPage> createState() => _CreateAccountPageState();
}

class _CreateAccountPageState extends State<CreateAccountPage> {
  final AuthController controller = Get.find<AuthController>();
  final _formKey = GlobalKey<FormState>();
  final _userNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _obscure = true.obs;

  static const _red = Color(0xFFD32F2F);
  static const _navy = Color(0xFF0F2042);

  @override
  void dispose() {
    _userNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _obscure.close();
    super.dispose();
  }

  InputDecoration _dec(String hint, IconData icon, {Widget? suffix}) {
    OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 16),
      prefixIcon: Icon(icon, color: const Color(0xFF64748B)),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      border: b(const Color(0xFFE2E8F0), 1.5),
      enabledBorder: b(const Color(0xFFE2E8F0), 1.5),
      focusedBorder: b(_red, 1.8),
    );
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    controller.register(
      userName: _userNameCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      phoneNo: _phoneCtrl.text.trim(),
      password: _passwordCtrl.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: _navy),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Create Account',
                    style: TextStyle(
                        color: _navy, fontSize: 26, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                const Text('Sign up as a Correspondent to set up your school.',
                    style: TextStyle(color: Color(0xFF50667F), fontSize: 14)),
                const SizedBox(height: 16),

                // Fixed role indicator
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDECEC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _red.withOpacity(0.3)),
                  ),
                  child: const Row(children: [
                    Icon(Icons.admin_panel_settings, color: _red, size: 20),
                    SizedBox(width: 10),
                    Text('Role: CORRESPONDENT',
                        style: TextStyle(
                            color: _red,
                            fontWeight: FontWeight.w700,
                            fontSize: 14)),
                  ]),
                ),
                const SizedBox(height: 20),

                TextFormField(
                  controller: _userNameCtrl,
                  decoration: _dec('User Name', Icons.person_outline_rounded),
                  validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter user name' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: _dec('Email', Icons.email_outlined),
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.isEmpty) return 'Enter email';
                    if (!GetUtils.isEmail(s)) return 'Enter a valid email';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  decoration: _dec('Phone', Icons.phone_outlined)
                      .copyWith(counterText: ''),
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (!RegExp(r'^[0-9]{10}$').hasMatch(s)) {
                      return 'Phone number has to be 10 digits';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Obx(() => TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscure.value,
                  decoration: _dec(
                    'Password',
                    Icons.lock_outline_rounded,
                    suffix: IconButton(
                      icon: Icon(
                        _obscure.value
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: const Color(0xFF64748B),
                      ),
                      onPressed: () => _obscure.value = !_obscure.value,
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 6)
                      ? 'Password must be at least 6 characters'
                      : null,
                )),
                const SizedBox(height: 16),
                Obx(() => TextFormField(
                  controller: _confirmCtrl,
                  obscureText: _obscure.value,
                  decoration:
                  _dec('Confirm Password', Icons.lock_outline_rounded),
                  validator: (v) => v != _passwordCtrl.text
                      ? 'Passwords do not match'
                      : null,
                )),
                const SizedBox(height: 28),

                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: Obx(() => ElevatedButton(
                    onPressed: controller.isLoading.value ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _red,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    child: controller.isLoading.value
                        ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2.5))
                        : const Text('Create Account',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                  )),
                ),
                const SizedBox(height: 12),
                Center(
                  child: TextButton(
                    onPressed: () => Get.back(),
                    child: const Text('Already have an account? Log in',
                        style: TextStyle(color: Color(0xFF50667F))),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}