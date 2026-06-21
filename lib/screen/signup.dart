import 'package:chat_bot_app/screen/dashboard_screen.dart';
import 'package:chat_bot_app/utils/util_helper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // ✅ ADDED

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// ✅ FIXED: Complete signup with Firestore + Email Verification
  Future<void> _signup() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // 1. Create Firebase Auth account
      final credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      User? user = credential.user;

      if (user != null) {
    await user.updateDisplayName(_nameController.text.trim());

// ✅ ADD THIS — reload so user object reflects the new displayName
    await user.reload();
    user = FirebaseAuth.instance.currentUser; // re-fetch updated user

// 3. Create Firestore document
    await FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .set({
    'uid': user.uid,
    'email': user.email ?? '',
    'displayName': _nameController.text.trim(), // ✅ Use controller directly to be safe
    'photoURL': user.photoURL ?? '',
    'createdAt': FieldValue.serverTimestamp(),  // ✅ Add this — was missing!
    'lastLogin': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

        // 4. ✅ Send email verification
        await user.sendEmailVerification();

        print('✅ Signup complete! UID: ${user.uid}');
        print('✅ Firestore document created');
        print('✅ Email verification sent to: ${user.email}');

        if (!mounted) return;

        // 5. Show success message & navigate
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Account created successfully! Please check your email to verify.',
              style: mTextStyle15(fontColor: Colors.white),
            ),
            backgroundColor: Colors.green.withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );

        // Navigate to dashboard (or login if you want verification first)
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const DashboardScreen()),
              (route) => false,
        );
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      setState(() {
        switch (e.code) {
          case 'email-already-in-use':
            _errorMessage = "An account already exists with this email.";
            break;
          case 'invalid-email':
            _errorMessage = "Please enter a valid email address.";
            break;
          case 'weak-password':
            _errorMessage = "Password is too weak. Use at least 6 characters.";
            break;
          case 'operation-not-allowed':
            _errorMessage = "Email sign-up is not enabled. Contact support.";
            break;
          case 'network-request-failed':
            _errorMessage = "No internet connection.";
            break;
          default:
            _errorMessage = "Sign up failed: ${e.message}";
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = "Something went wrong: ${e.toString()}";
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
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
                // Back button
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: const Icon(Icons.arrow_back_ios_new,
                        color: Colors.white, size: 18),
                  ),
                ),

                const SizedBox(height: 28),

                Text("Create account",
                    style: mTextStyle25(
                        fontColor: Colors.white, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text("Join ThinkAI and start exploring",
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
                              style: mTextStyle15(fontColor: Colors.redAccent)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Full Name
                Text("Full Name",
                    style: mTextStyle15(fontColor: Colors.white70)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _nameController,
                  keyboardType: TextInputType.name,
                  style: mTextStyle15(fontColor: Colors.white),
                  decoration: _inputDecoration(
                      hint: "Enter your full name",
                      icon: Icons.person_outline),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return "Please enter your name";
                    }
                    if (value.trim().length < 2) {
                      return "Name must be at least 2 characters";
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 20),

                // Email
                Text("Email", style: mTextStyle15(fontColor: Colors.white70)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: mTextStyle15(fontColor: Colors.white),
                  decoration: _inputDecoration(
                      hint: "Enter your email", icon: Icons.email_outlined),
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

                // Password
                Text("Password",
                    style: mTextStyle15(fontColor: Colors.white70)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  style: mTextStyle15(fontColor: Colors.white),
                  decoration: _inputDecoration(
                    hint: "Create a password",
                    icon: Icons.lock_outline,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: Colors.white54,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return "Please enter a password";
                    }
                    if (value.length < 6) {
                      return "Password must be at least 6 characters";
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 20),

                // Confirm Password
                Text("Confirm Password",
                    style: mTextStyle15(fontColor: Colors.white70)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  style: mTextStyle15(fontColor: Colors.white),
                  decoration: _inputDecoration(
                    hint: "Re-enter your password",
                    icon: Icons.lock_outline,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: Colors.white54,
                      ),
                      onPressed: () => setState(() =>
                      _obscureConfirmPassword = !_obscureConfirmPassword),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return "Please confirm your password";
                    }
                    if (value != _passwordController.text) {
                      return "Passwords do not match";
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 36),

                // Signup Button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _signup,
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
                        : Text("Create Account",
                        style: mTextStyle18(
                            fontColor: Colors.white,
                            fontWeight: FontWeight.bold)),
                  ),
                ),

                const SizedBox(height: 28),

                // Login prompt
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text("Already have an account? ",
                        style: mTextStyle15(fontColor: Colors.white54)),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Text("Login",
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