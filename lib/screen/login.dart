import 'package:chat_bot_app/screen/dashboard_screen.dart';
import 'package:chat_bot_app/screen/signup.dart';
import 'package:chat_bot_app/utils/util_helper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}
class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// ✅ FIXED: Complete login flow with Firestore integration
  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Firebase login
      UserCredential userCredential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      User? user = userCredential.user;

      if (user != null) {
        // ✅ Save/update user data in Firestore
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({
          'uid': user.uid,
          'email': user.email ?? '',
          'lastLogin': FieldValue.serverTimestamp(),
          'createdAt': user.metadata.creationTime,
          'displayName': user.displayName ?? '',
          'photoURL': user.photoURL ?? '',
        }, SetOptions(merge: true));

        print('✅ User data saved to Firestore for UID: ${user.uid}');
      }

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const DashboardScreen(),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      setState(() {
        switch (e.code) {
          case 'user-not-found':
            _errorMessage = "No account found with this email.";
            break;
          case 'wrong-password':
          case 'invalid-credential':
            _errorMessage = "Incorrect email or password.";
            break;
          case 'invalid-email':
            _errorMessage = "Please enter a valid email address.";
            break;
          case 'user-disabled':
            _errorMessage = "This account has been disabled.";
            break;
          case 'too-many-requests':
            _errorMessage = "Too many attempts. Please try again later.";
            break;
          case 'network-request-failed':
            _errorMessage = "No internet connection.";
            break;
          default:
            _errorMessage = "Login failed: ${e.message}";
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = "Something went wrong: ${e.toString()}";
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// ✅ FIXED: Forgot password dialog (no changes needed, already good)
  Future<void> _forgotPassword() async {
    final dialogController = TextEditingController(
      text: _emailController.text.trim(),
    );

    String? submitted;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.grey[900],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 80,
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title
                Text(
                  'Reset password',
                  style: mTextStyle18(fontColor: Colors.white),
                ),
                const SizedBox(height: 12),

                // Subtitle
                Text(
                  'Enter your email and we\'ll send you a reset link.',
                  style: mTextStyle15(fontColor: Colors.white54),
                ),
                const SizedBox(height: 16),

                // Email field
                TextField(
                  controller: dialogController,
                  keyboardType: TextInputType.emailAddress,
                  autofocus: false,
                  style: mTextStyle15(fontColor: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'your@email.com',
                    hintStyle: mTextStyle15(fontColor: Colors.white38),
                    prefixIcon: const Icon(
                      Icons.email_outlined,
                      color: Colors.white54,
                      size: 20,
                    ),
                    filled: true,
                    fillColor: Colors.grey[850],
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: Colors.orange,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () {
                        submitted = null;
                        Navigator.pop(ctx);
                      },
                      child: Text(
                        'Cancel',
                        style: mTextStyle15(fontColor: Colors.white54),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        submitted = dialogController.text.trim();
                        Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        'Send link',
                        style: mTextStyle15(fontColor: Colors.white),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    dialogController.dispose();

    if (submitted == null || submitted!.isEmpty) return;

    final isValidEmail = RegExp(r'^[\w-.]+@([\w-]+\.)+[\w-]{2,4}$')
        .hasMatch(submitted!);
    if (!isValidEmail) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Please enter a valid email address.');
      return;
    }

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: submitted!);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Reset link sent to $submitted',
            style: mTextStyle15(fontColor: Colors.white),
          ),
          backgroundColor: Colors.orange.withOpacity(0.9),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        switch (e.code) {
          case 'user-not-found':
            _errorMessage = 'No account found with this email.';
            break;
          case 'invalid-email':
            _errorMessage = 'The email address is not valid.';
            break;
          case 'too-many-requests':
            _errorMessage = 'Too many attempts. Please try again later.';
            break;
          case 'network-request-failed':
            _errorMessage = 'No internet connection.';
            break;
          default:
            _errorMessage = 'Error: ${e.code} — ${e.message}';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 30),

                // Logo + Title
                Center(
                  child: Column(
                    children: [
                      Image.asset("assets/icon/robot.png", height: 90),
                      const SizedBox(height: 12),
                      Text.rich(
                        TextSpan(
                          text: "Think",
                          style: mTextStyle25(
                              fontColor: Colors.white,
                              fontWeight: FontWeight.bold),
                          children: [
                            TextSpan(
                              text: "AI",
                              style: mTextStyle25(
                                  fontColor: Colors.orange,
                                  fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 40),

                Text("Welcome back",
                    style: mTextStyle25(
                        fontColor: Colors.white,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text("Sign in to continue",
                    style: mTextStyle15(fontColor: Colors.white54)),

                const SizedBox(height: 30),

                // Firebase error banner
                if (_errorMessage != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.redAccent, width: 0.5),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            color: Colors.redAccent, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_errorMessage!,
                              style: mTextStyle15(
                                  fontColor: Colors.redAccent)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                Text("Email",
                    style: mTextStyle15(fontColor: Colors.white70)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: mTextStyle15(fontColor: Colors.white),
                  decoration: _inputDecoration(
                      hint: "Enter your email",
                      icon: Icons.email_outlined),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return "Please enter your email";
                    }
                    if (!RegExp(r'^[\w-.]+@([\w-]+\.)+[\w-]{2,4}$')
                        .hasMatch(value)) {
                      return "Please enter a valid email";
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 20),

                Text("Password",
                    style: mTextStyle15(fontColor: Colors.white70)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  style: mTextStyle15(fontColor: Colors.white),
                  decoration: _inputDecoration(
                    hint: "Enter your password",
                    icon: Icons.lock_outline,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: Colors.white54,
                      ),
                      onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return "Please enter your password";
                    }
                    if (value.length < 6) {
                      return "Password must be at least 6 characters";
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 12),

                Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: _forgotPassword,
                    child: Text("Forgot password?",
                        style: mTextStyle15(fontColor: Colors.orange)),
                  ),
                ),

                const SizedBox(height: 32),

                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _login,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.orange.withOpacity(0.5),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2.5))
                        : Text("Login",
                        style: mTextStyle18(
                            fontColor: Colors.white,
                            fontWeight: FontWeight.bold)),
                  ),
                ),

                const SizedBox(height: 30),

                Row(children: [
                  Expanded(child: Divider(color: Colors.white24)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text("or",
                        style: mTextStyle15(fontColor: Colors.white38)),
                  ),
                  Expanded(child: Divider(color: Colors.white24)),
                ]),

                const SizedBox(height: 30),

                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text("Don't have an account? ",
                        style: mTextStyle15(fontColor: Colors.white54)),
                    GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SignupScreen()),
                      ),
                      child: Text("Sign up",
                          style: mTextStyle15(
                              fontColor: Colors.orange,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: mTextStyle15(fontColor: Colors.white38),
      prefixIcon: Icon(icon, color: Colors.white54, size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.grey[900],
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white12)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.orange, width: 1.5)),
      errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.redAccent)),
      focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5)),
      errorStyle: mTextStyle11(fontColor: Colors.redAccent),
    );
  }
}