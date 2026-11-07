import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../providers/auth_provider.dart';
import '../../services/app_services.dart';
import '../../services/demo/demo_seed.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_text_field.dart';
import 'auth_scaffold.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _remember = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final AuthProvider auth = context.read<AuthProvider>();
    final bool success = await auth.signIn(
      email: _email.text.trim(),
      password: _password.text,
    );
    if (!mounted) return;
    if (success) {
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.home, (_) => false);
    }
  }

  Future<void> _signInWithDemo() async {
    _email.text = DemoSeed.demoEmail;
    _password.text = DemoSeed.demoPassword;
    setState(() {});
    await _submit();
  }

  @override
  Widget build(BuildContext context) {
    final AuthProvider auth = context.watch<AuthProvider>();
    final AppServices services = context.read<AppServices>();

    return AuthScaffold(
      title: 'Welcome back',
      subtitle: 'Sign in to pick up where your team left off.',
      showBack: false,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (auth.error != null) ...<Widget>[
              AuthErrorBanner(message: auth.error!, onDismiss: auth.clearError),
              const SizedBox(height: 16),
            ],
            AppTextField(
              controller: _email,
              label: 'Email address',
              hint: 'you@company.com',
              prefixIcon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.none,
              autofillHints: const <String>[AutofillHints.email],
              validator: Validators.email,
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _password,
              label: 'Password',
              hint: 'Your password',
              prefixIcon: Icons.lock_outline_rounded,
              obscureText: true,
              textInputAction: TextInputAction.done,
              autofillHints: const <String>[AutofillHints.password],
              validator: Validators.loginPassword,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                SizedBox(
                  height: 30,
                  child: Checkbox(
                    value: _remember,
                    onChanged: (bool? value) =>
                        setState(() => _remember = value ?? true),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Keep me signed in',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.forgotPassword),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: const Size(0, 34),
                  ),
                  child: const Text(
                    'Forgot password?',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppButton(
              label: 'Sign in',
              icon: Icons.login_rounded,
              loading: auth.busy,
              onPressed: _submit,
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'New here?',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
                const Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 14),
            AppButton(
              label: 'Create an account',
              variant: AppButtonVariant.outline,
              icon: Icons.person_add_alt_1_outlined,
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.register),
            ),
            if (services.isSandbox) ...<Widget>[
              const SizedBox(height: 22),
              NoticeBanner(
                title: 'Offline sandbox workspace',
                icon: Icons.science_outlined,
                message:
                    'Firebase is not configured in this build, so data is stored on this device. '
                    'Sign in with the demo workspace (${DemoSeed.demoEmail} / ${DemoSeed.demoPassword}) '
                    'or create your own empty account.',
                actionLabel: 'Use the demo workspace',
                onAction: auth.busy ? null : _signInWithDemo,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
