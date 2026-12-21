import 'package:flutter/material.dart';

const Color _humPink = Color(0xFFD94391);

/// Registration-only UI extracted from LoginPage.
/// Authentication and Firebase profile creation remain in LoginPage.
class RegistrationForm extends StatelessWidget {
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmController;
  final bool loading;
  final String signupCountry;
  final Map<String, String> signupCountries;
  final bool hidePassword;
  final bool hideConfirm;
  final ValueChanged<String?> onCountryChanged;
  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirm;
  final VoidCallback onSubmit;
  final VoidCallback onBackToLogin;

  const RegistrationForm({
    super.key,
    required this.emailController,
    required this.passwordController,
    required this.confirmController,
    required this.loading,
    required this.signupCountry,
    required this.signupCountries,
    required this.hidePassword,
    required this.hideConfirm,
    required this.onCountryChanged,
    required this.onTogglePassword,
    required this.onToggleConfirm,
    required this.onSubmit,
    required this.onBackToLogin,
  });

  Widget _inputField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool password = false,
    bool hidden = false,
    VoidCallback? toggle,
    TextInputType keyboard = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboard,
      obscureText: password && hidden,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: _humPink),
        suffixIcon: password
            ? IconButton(
                onPressed: toggle,
                icon: Icon(
                  hidden ? Icons.visibility_off : Icons.visibility,
                  color: _humPink,
                ),
              )
            : null,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(
            color: _humPink.withOpacity(0.2),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(
            color: _humPink,
            width: 1.5,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _inputField(
          controller: emailController,
          label: 'Email Address',
          icon: Icons.email_outlined,
          keyboard: TextInputType.emailAddress,
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          value: signupCountry,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Country (cannot be changed later)',
            prefixIcon: const Icon(Icons.flag_outlined, color: _humPink),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(15),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(15),
              borderSide: BorderSide(color: _humPink.withOpacity(0.2)),
            ),
          ),
          items: signupCountries.entries.map((entry) {
            return DropdownMenuItem<String>(
              value: entry.key,
              child: Text('${entry.key} (${entry.value})'),
            );
          }).toList(),
          onChanged: loading ? null : onCountryChanged,
        ),
        const SizedBox(height: 16),
        _inputField(
          controller: passwordController,
          label: 'Password',
          icon: Icons.lock_outline,
          password: true,
          hidden: hidePassword,
          toggle: onTogglePassword,
        ),
        const SizedBox(height: 16),
        _inputField(
          controller: confirmController,
          label: 'Confirm Password',
          icon: Icons.lock_reset,
          password: true,
          hidden: hideConfirm,
          toggle: onToggleConfirm,
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 55,
          child: ElevatedButton(
            onPressed: loading ? null : onSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: _humPink,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            child: const Text(
              'CREATE ACCOUNT',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: loading ? null : onBackToLogin,
          child: const Text(
            'Already have an account? Login',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _humPink,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}
