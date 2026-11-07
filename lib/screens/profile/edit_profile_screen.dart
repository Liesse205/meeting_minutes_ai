import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../models/app_user.dart';
import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/avatars_and_chips.dart';

/// Edits the signed-in user's display name and job title.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final AppUser? _user =
      context.read<ProfileProvider>().profile ??
      context.read<AuthProvider>().user;
  late final TextEditingController _name = TextEditingController(
    text: _user?.name ?? '',
  );
  late final TextEditingController _jobTitle = TextEditingController(
    text: _user?.jobTitle ?? '',
  );

  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _jobTitle.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final ProfileProvider provider = context.read<ProfileProvider>();

    final bool nameSaved = await provider.updateName(_name.text.trim());
    if (!mounted) return;
    if (!nameSaved) {
      setState(() => _saving = false);
      showAppSnackBar(
        context,
        provider.error ?? 'Your name could not be saved.',
        isError: true,
      );
      return;
    }
    final bool titleSaved = await provider.updateJobTitle(
      _jobTitle.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!titleSaved) {
      showAppSnackBar(
        context,
        provider.error ?? 'Your job title could not be saved.',
        isError: true,
      );
      return;
    }
    showAppSnackBar(context, 'Profile updated.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_user == null) {
      return const Scaffold(body: Center(child: Text('Not signed in')));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: <Widget>[
            Center(
              child: Column(
                children: <Widget>[
                  MemberAvatar(
                    name: _name.text.trim().isEmpty
                        ? _user.displayName
                        : _name.text,
                    size: 80,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _user.email,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            AppTextField(
              controller: _name,
              label: 'Full name',
              hint: 'Maria Santos',
              prefixIcon: Icons.person_outline_rounded,
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              validator: Validators.name,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _jobTitle,
              label: 'Job title (optional)',
              hint: 'Product Manager',
              prefixIcon: Icons.badge_outlined,
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              validator: (String? value) =>
                  Validators.optionalMaxLength(value, 60, field: 'Job title'),
            ),
            const SizedBox(height: 18),
            AppCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(
                    Icons.mail_outline_rounded,
                    size: 17,
                    color: AppColors.textTertiary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'Email address',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _user.email,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Email is managed by your sign-in provider and cannot be changed here.',
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.4,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            AppButton(
              label: 'Save changes',
              icon: Icons.check_rounded,
              loading: _saving,
              onPressed: _save,
            ),
            const SizedBox(height: 8),
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.text,
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
