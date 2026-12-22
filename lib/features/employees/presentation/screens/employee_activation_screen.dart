import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';

class EmployeeActivationScreen extends ConsumerStatefulWidget {
  const EmployeeActivationScreen({super.key, required this.token});

  final String token;

  @override
  ConsumerState<EmployeeActivationScreen> createState() =>
      _EmployeeActivationScreenState();
}

class _EmployeeActivationScreenState
    extends ConsumerState<EmployeeActivationScreen> {
  Future<Map<String, dynamic>>? _activation;

  @override
  void initState() {
    super.initState();
    _activation = widget.token.isEmpty ? null : _activate(widget.token);
  }

  @override
  void didUpdateWidget(covariant EmployeeActivationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      _activation = widget.token.isEmpty ? null : _activate(widget.token);
    }
  }

  Future<Map<String, dynamic>> _activate(String token) async {
    final response = await ref
        .read(apiClientProvider)
        .post(ApiEndpoints.employeeActivate, data: {'token': token});
    final result = ApiResponseParser.extractMap(response);
    if (result == null || result['activated'] != true) {
      throw StateError('The invitation could not be activated.');
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Employee Invitation')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AppCard(
                child: FutureBuilder(
                  future: _activation,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final result = snapshot.data;
                    final error = snapshot.error;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          result == null
                              ? 'Activation Failed'
                              : 'Employee Account Activated',
                          style: AppTypography.h3,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        if (result == null)
                          Text(
                            _activation == null
                                ? 'Missing employee activation token.'
                                : error is ApiException
                                ? error.message
                                : 'The invitation could not be activated.',
                          )
                        else ...[
                          Text('Shop: ${result['shop_name'] ?? ''}'),
                          Text('Email: ${result['email'] ?? ''}'),
                          Text('Role: ${result['role'] ?? ''}'),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            result['already_had_account'] == true
                                ? 'Sign in with your existing password.'
                                : 'Check your email for your one-time password.',
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        AppButton(
                          text: 'Go to Sign In',
                          onPressed: () => context.go('/login'),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
