import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/me_repository.dart';
import '../../models/user.dart';

/// Mirrors web/src/pages/PendingApproval.tsx — shown instead of the app
/// shell for any signed-in user whose `approvalStatus` isn't `'approved'`.
class PendingApprovalScreen extends ConsumerWidget {
  const PendingApprovalScreen({super.key, required this.status});

  final ApprovalStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rejected = status == ApprovalStatus.rejected;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                rejected ? Icons.block : Icons.hourglass_top,
                size: 48,
                color: rejected ? Colors.red : Colors.orange,
              ),
              const SizedBox(height: 16),
              Text(
                rejected
                    ? 'Your signup was not approved. Contact an admin for details.'
                    : 'Your account is pending admin approval.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 24),
              if (!rejected)
                FilledButton(
                  onPressed: () => ref.invalidate(currentUserProvider),
                  child: const Text('Check again'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
