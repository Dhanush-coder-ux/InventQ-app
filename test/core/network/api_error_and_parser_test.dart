import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/api_response_parser.dart';

void main() {
  group('ApiErrorParser', () {
    test('parses FastAPI Pydantic 422 validation arrays', () {
      final err = ApiErrorParser.fromStatusAndBody(
        statusCode: 422,
        body: {
          'detail': [
            {
              'loc': ['body', 'sell_price'],
              'msg': 'Input should be greater than 0',
            },
            {
              'loc': ['body', 'name'],
              'msg': 'Field required',
            },
          ],
        },
      );

      expect(err, isA<ValidationException>());
      expect(
        err.message,
        'sell_price: Input should be greater than 0, name: Field required',
      );
    });

    test('distinguishes 403 Subscription Expired from RBAC Access Denied', () {
      final subErr = ApiErrorParser.fromStatusAndBody(
        statusCode: 403,
        body: {
          'detail': {
            'msg': 'Subscription Expired',
            'title': 'Subscription Expired',
            'description':
                'Your subscription has ended. All operations and data views for this workspace are locked until renewed.',
          },
        },
      );
      expect(subErr, isA<SubscriptionExpiredException>());

      final rbacErr = ApiErrorParser.fromStatusAndBody(
        statusCode: 403,
        body: {
          'detail': {
            'msg': 'Access Denied',
            'title': 'Access Denied',
            'description': "Role 'BILLER' does not have 'create_purchase' permission",
          },
        },
      );
      expect(rbacErr, isA<PermissionDeniedException>());
      expect(rbacErr.message, contains('create_purchase'));
    });

    test('prioritizes gateway ui_msg and nested detail ui_msg from inventq services', () {
      final gatewayErr = ApiErrorParser.fromStatusAndBody(
        statusCode: 404,
        body: {'ui_msg': "No service route configured for '/legacy'"},
      );
      expect(gatewayErr.message, "No service route configured for '/legacy'");

      final detailErr = ApiErrorParser.fromStatusAndBody(
        statusCode: 400,
        body: {
          'detail': {'title': 'Bad Request', 'ui_msg': 'Shop name already exists.'},
          'ui_msg': 'fallback',
        },
      );
      expect(detailErr.message, 'Shop name already exists.');
      expect(detailErr.title, 'Bad Request');
    });

    test('maps timeout DioException to NetworkUnavailableException', () {
      final dioErr = DioException(
        requestOptions: RequestOptions(path: '/orders'),
        type: DioExceptionType.receiveTimeout,
      );
      final parsed = ApiErrorParser.fromDioException(dioErr);
      expect(parsed, isA<NetworkUnavailableException>());
      expect(parsed.title, 'Request Timeout');
    });
  });

  group('ApiResponseParser', () {
    test('unwraps nested list envelopes consistently', () {
      expect(
        ApiResponseParser.extractList({
          'data': [
            {'id': '1'},
          ],
        }),
        [
          {'id': '1'},
        ],
      );
      expect(
        ApiResponseParser.extractList({
          'data': {
            'datas': [
              {'id': '2'},
            ],
          },
        }),
        [
          {'id': '2'},
        ],
      );
      expect(
        ApiResponseParser.extractList({
          'data': {
            'items': [
              {'id': '3'},
            ],
          },
        }),
        [
          {'id': '3'},
        ],
      );
      expect(
        ApiResponseParser.extractList([
          {'id': '4'},
        ]),
        [
          {'id': '4'},
        ],
      );
    });

    test('unwraps single-entity maps cleanly', () {
      expect(
        ApiResponseParser.extractMap({
          'data': {'id': 'shop_1', 'name': 'Demo'},
        }),
        {'id': 'shop_1', 'name': 'Demo'},
      );
      expect(
        ApiResponseParser.extractMap({
          'data': [
            {'id': 'shop_2'},
          ],
        }),
        {'id': 'shop_2'},
      );
    });
  });
}
