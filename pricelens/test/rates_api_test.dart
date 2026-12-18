import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:pricelens/services/rates_api.dart';

void main() {
  const codes = ['MYR', 'IDR', 'SAR'];

  final mainReply = jsonEncode({
    'result': 'success',
    'time_last_update_unix': 1792713751,
    'rates': {'MYR': 1, 'IDR': 4415.88, 'SAR': 0.918, 'EUR': 0.21},
  });
  final backupReply = jsonEncode({
    'date': '2026-10-22',
    'myr': {'myr': 1, 'idr': 4419.35, 'sar': 0.9186},
  });

  test('prefers the provider that updates every minute', () async {
    final liveReply = jsonEncode({
      'success': true,
      'timestamp': 1797094200,
      'rates': {'MYR': 1, 'IDR': 4407.5, 'SAR': 0.8995},
    });
    final api = RatesApi(
      client: MockClient(
        (request) async => http.Response(request.url.host == 'api.fxratesapi.com' ? liveReply : mainReply, 200),
      ),
    );
    final snapshot = (await api.fetch(codes))!;
    expect(snapshot.source, 'FXRatesAPI');
    expect(snapshot.perMyr['IDR'], 4407.5);
    expect(snapshot.updatedAt, DateTime.fromMillisecondsSinceEpoch(1797094200 * 1000));
  });

  test('falls back to daily rates when the live provider fails', () async {
    final api = RatesApi(client: MockClient((_) async => http.Response(mainReply, 200)));
    final snapshot = (await api.fetch(codes))!;
    expect(snapshot.source, 'ExchangeRate-API');
    expect(snapshot.perMyr, {'MYR': 1.0, 'IDR': 4415.88, 'SAR': 0.918});
  });

  test('falls back to the second backup', () async {
    final api = RatesApi(
      client: MockClient(
        (request) async =>
            request.url.host == 'open.er-api.com' ? http.Response('down', 500) : http.Response(backupReply, 200),
      ),
    );
    final snapshot = (await api.fetch(codes))!;
    expect(snapshot.source, 'Currency API');
    expect(snapshot.perMyr['IDR'], 4419.35);
    expect(snapshot.updatedAt, DateTime(2026, 10, 22));
  });

  test('returns null when every provider fails', () async {
    final api = RatesApi(client: MockClient((_) async => throw http.ClientException('offline')));
    expect(await api.fetch(codes), isNull);
  });
}
