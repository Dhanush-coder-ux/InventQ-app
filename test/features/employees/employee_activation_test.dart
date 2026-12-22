import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/auth_context_interceptor.dart';
import 'package:mobile_app/features/employees/presentation/screens/employee_activation_screen.dart';

void main() {
  testWidgets('validates and activates an employee invitation', (tester) async {
    final requests = <RequestOptions>[];
    final dio = Dio();
    addTearDown(() => dio.close(force: true));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {
                'activated': true,
                'shop_name': 'Disposable Shop',
                'email': 'employee@example.invalid',
                'role': 'BILLER',
                'already_had_account': true,
              },
            ),
          );
        },
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(ApiClient(dio))],
        child: const MaterialApp(home: EmployeeActivationScreen(token: '')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Missing employee activation token.'), findsOneWidget);
    expect(requests, isEmpty);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(ApiClient(dio))],
        child: const MaterialApp(
          home: EmployeeActivationScreen(token: 'disposable-invitation'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requests.single.method, 'POST');
    expect(requests.single.path, '/employees/activate');
    expect(requests.single.data, {'token': 'disposable-invitation'});
    expect(
      AuthContextInterceptor.isPublicAuthPath(requests.single.path),
      isTrue,
    );
    expect(find.text('Employee Account Activated'), findsOneWidget);
    expect(find.text('Shop: Disposable Shop'), findsOneWidget);
    expect(find.text('Sign in with your existing password.'), findsOneWidget);
  });
}
