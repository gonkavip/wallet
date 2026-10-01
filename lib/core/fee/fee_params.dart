import 'fee_groups.dart';

class FeeParams {
  final BigInt minGasPriceNgonka;
  final Set<String> enabledGroups;
  final Map<String, BigInt> groupPrices;

  const FeeParams({
    required this.minGasPriceNgonka,
    required this.enabledGroups,
    required this.groupPrices,
  });

  static final FeeParams free = FeeParams(
    minGasPriceNgonka: BigInt.zero,
    enabledGroups: const {},
    groupPrices: const {},
  );

  factory FeeParams.fromJson(Map<String, dynamic>? json) {
    if (json == null) return free;
    final enabled = <String>{};
    final rawEnabled = json['enabled_fee_groups'];
    if (rawEnabled is List) {
      for (final g in rawEnabled) {
        enabled.add(g.toString());
      }
    }
    final prices = <String, BigInt>{};
    final rawGroups = json['groups'];
    if (rawGroups is List) {
      for (final g in rawGroups) {
        if (g is! Map) continue;
        final name = g['name']?.toString() ?? '';
        if (name.isEmpty) continue;
        prices[name] = _parseBig(g['min_gas_price']);
      }
    }
    return FeeParams(
      minGasPriceNgonka: _parseBig(json['min_gas_price_ngonka']),
      enabledGroups: enabled,
      groupPrices: prices,
    );
  }

  BigInt priceFor(Iterable<String> typeUrls) {
    var price = BigInt.zero;
    for (final url in typeUrls) {
      final group = FeeGroups.forTypeUrl(url);
      if (group.isEmpty || !enabledGroups.contains(group)) continue;
      final p = groupPrices[group] ?? BigInt.zero;
      if (p > price) price = p;
    }
    if (price == BigInt.zero && minGasPriceNgonka > BigInt.zero) {
      return minGasPriceNgonka;
    }
    return price;
  }

  static BigInt _parseBig(dynamic v) {
    if (v == null) return BigInt.zero;
    return BigInt.tryParse(v.toString()) ?? BigInt.zero;
  }
}
