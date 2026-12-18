import 'package:flutter_test/flutter_test.dart';

import 'package:pricelens/models/detected_price.dart';
import 'package:pricelens/services/price_parser.dart';

DetectedPrice? read(List<(String, double)> lines, {String fallback = 'IDR'}) =>
    PriceParser.parse([for (final (text, height) in lines) OcrLine(text, height)], fallbackCurrency: fallback);

void main() {
  test('reads symbol + number, treating 3-digit groups as thousands', () {
    final p = read([('Rp 45.000', 40)])!;
    expect((p.currency, p.originalPrice, p.amount), ('IDR', '45,000', 45000));

    expect(read([('Rp1.250.000', 40)])!.originalPrice, '1,250,000');
    expect(read([('IDR 120,000', 40)])!.amount, 120000);
  });

  test('reads decimals for small-unit currencies', () {
    final sgd = read([(r'S$5.90', 30)])!;
    expect((sgd.currency, sgd.originalPrice, sgd.amount), ('SGD', '5.90', 5.9));

    final usd = read([(r'$12.00', 30)])!;
    expect((usd.currency, usd.originalPrice), ('USD', '12.00'));

    expect(read([(r'US$ 1,299.50', 30)])!.amount, 1299.5);
    expect(read([('RM12.90', 30)])!.currency, 'MYR');
    expect(read([('฿299', 30)])!.currency, 'THB');
    expect(read([('299 THB', 30)])!.amount, 299);
  });

  test('a plain \$ follows the GPS currency when that is a dollar currency', () {
    expect(read([(r'$5.90', 30)], fallback: 'SGD')!.currency, 'SGD');
    expect(read([(r'$5.90', 30)], fallback: 'IDR')!.currency, 'USD');
    expect(read([(r'US$5.90', 30)], fallback: 'SGD')!.currency, 'USD');
    expect(read([(r'$', 12), ('5.90', 40)], fallback: 'SGD')!.currency, 'SGD');
  });

  test('reads the other ASEAN currencies and the Saudi riyal', () {
    String? currencyOf(String text) => read([(text, 30)], fallback: 'MYR')?.currency;

    expect(currencyOf('₱ 120.00'), 'PHP');
    expect(currencyOf('PHP 85'), 'PHP');
    expect(currencyOf('45.000đ'), 'VND');
    expect(currencyOf('₫ 1.250.000'), 'VND');
    expect(currencyOf(r'B$ 3.50'), 'BND');
    expect(currencyOf('៛ 4,000'), 'KHR');
    expect(currencyOf('15,000 Kip'), 'LAK');
    expect(currencyOf('Ks 2,500'), 'MMK');
    expect(currencyOf('2500 Ks'), 'MMK');
    expect(currencyOf('SR 25'), 'SAR');
    expect(currencyOf('25.00 SAR'), 'SAR');
    expect(currencyOf('١٥ ر.س 15'), 'SAR');

    expect(read([('45.000đ', 30)])!.amount, 45000);
    expect(read([(r'$3.50', 30)], fallback: 'BND')!.currency, 'BND');
  });

  test('letters like Ks or SR inside words are not currencies', () {
    expect(read([('Kids snack 12.50', 30)], fallback: 'MYR')!.currency, 'MYR');
    expect(read([('SRIRACHA 9.90', 30)], fallback: 'MYR')!.currency, 'MYR');
  });

  test('a number next to a symbol beats bigger numbers elsewhere', () {
    final p = read([('8991234567890', 60), ('Indomie Goreng 85g', 50), ('Rp 3.500', 20)])!;
    expect((p.currency, p.amount), ('IDR', 3500));
  });

  test('without a symbol, the biggest number wins and GPS currency is used', () {
    final p = read([('Coca Cola 330 ml', 18), ('15.000', 48), ('25%', 30)], fallback: 'IDR')!;
    expect((p.currency, p.amount), ('IDR', 15000));
  });

  test('symbol on a different line still sets the currency', () {
    final p = read([('THB', 12), ('129', 50)], fallback: 'IDR')!;
    expect((p.currency, p.amount), ('THB', 129));
  });

  test('returns null when there is no usable price', () {
    expect(read([('Fresh Milk', 30)]), isNull);
    expect(read([('500 g', 30), ('0', 20)]), isNull);
    expect(read([]), isNull);
  });
}
