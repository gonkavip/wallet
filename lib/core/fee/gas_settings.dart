import '../../config/constants.dart';

enum GasMode { auto, manual }

class FeeEstimate {
  final int gasUsed;

  final BigInt networkPrice;

  const FeeEstimate({required this.gasUsed, required this.networkPrice});

  int limitFor(double multiplier) => (gasUsed * multiplier).ceil();

  int get suggestedLimit => limitFor(GonkaConstants.gasAdjustment);
}

class GasSettings {
  final GasMode mode;
  final int gasLimit;
  final BigInt gasPrice;

  const GasSettings({
    required this.mode,
    required this.gasLimit,
    required this.gasPrice,
  });

  factory GasSettings.auto(FeeEstimate estimate) => GasSettings(
        mode: GasMode.auto,
        gasLimit: estimate.suggestedLimit,
        gasPrice: estimate.networkPrice,
      );

  BigInt get fee => BigInt.from(gasLimit) * gasPrice;

  GasSettings copyWith({GasMode? mode, int? gasLimit, BigInt? gasPrice}) =>
      GasSettings(
        mode: mode ?? this.mode,
        gasLimit: gasLimit ?? this.gasLimit,
        gasPrice: gasPrice ?? this.gasPrice,
      );
}

enum GasIssue {
  limitZero,

  priceBelowMinimum,

  feeAboveMax,

  limitBelowEstimate,
}

extension GasIssueX on GasIssue {
  bool get isBlocking => this != GasIssue.limitBelowEstimate;
}

List<GasIssue> validateGas(GasSettings s, FeeEstimate? estimate) {
  final issues = <GasIssue>[];
  if (s.gasLimit <= 0) issues.add(GasIssue.limitZero);
  if (estimate != null && s.gasPrice < estimate.networkPrice) {
    issues.add(GasIssue.priceBelowMinimum);
  }
  if (s.fee > BigInt.from(GonkaConstants.maxTxFeeNgonka)) {
    issues.add(GasIssue.feeAboveMax);
  }
  if (estimate != null && s.gasLimit > 0 && s.gasLimit < estimate.gasUsed) {
    issues.add(GasIssue.limitBelowEstimate);
  }
  return issues;
}
