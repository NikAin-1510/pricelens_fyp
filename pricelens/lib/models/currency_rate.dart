/// Exchange rate of one foreign currency, expressed as units per 1 MYR.
class CurrencyRate {
  final String currency;
  final double rate;
  final String flag;
  final String name;

  const CurrencyRate({required this.currency, required this.rate, required this.flag, required this.name});
}
