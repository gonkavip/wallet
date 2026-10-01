import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/constants.dart';
import '../../config/design_tokens.dart';
import '../../core/fee/gas_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../state/providers/gas_provider.dart';
import '../../state/providers/market_price_provider.dart';
import '../error_l10n.dart';
import 'gas_settings_sheet.dart';
import 'gonka_widgets.dart';

String gasIssueText(AppLocalizations l10n, GasIssue issue) {
  switch (issue) {
    case GasIssue.limitZero:
      return l10n.gasIssueLimitZero;
    case GasIssue.priceBelowMinimum:
      return l10n.gasIssuePriceBelowMinimum;
    case GasIssue.feeAboveMax:
      return l10n.gasIssueFeeAboveMax;
    case GasIssue.limitBelowEstimate:
      return l10n.gasIssueLimitBelowEstimate;
  }
}

class FeeRow extends ConsumerWidget {
  final bool insufficientBalance;

  const FeeRow({super.key, this.insufficientBalance = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final gas = ref.watch(gasControllerProvider);
    final settings = gas.settings;
    final usdPrice = ref.watch(marketPriceProvider).valueOrNull;

    Widget value;
    if (gas.estimate.isLoading && settings == null) {
      value = Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Text(l10n.gasEstimating, style: theme.textTheme.bodyMedium),
        ],
      );
    } else if (settings == null) {
      final error = gas.estimate.error;
      value = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.gasEstimateFailed(localizeError(l10n, error?.toString())),
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: GonkaColors.error),
          ),
          TextButton(
            onPressed: () => ref.read(gasControllerProvider.notifier).retry(),
            child: Text(l10n.commonRetry),
          ),
        ],
      );
    } else {
      final fee = settings.fee;
      final feeText = fee == BigInt.zero
          ? l10n.gasFeeFree
          : '${formatGnk(fee)} ${GonkaConstants.displayDenom}';
      final details = <String>[
        if (fee > BigInt.zero) '${formatNgonka(fee)} ${GonkaConstants.baseDenom}',
        if (fee > BigInt.zero && usdPrice != null) '≈ ${formatUsd(fee, usdPrice)}',
        '${l10n.gasLimitLabel}: ${formatNgonka(BigInt.from(settings.gasLimit))}',
      ];
      value = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(feeText, style: theme.textTheme.titleMedium),
              if (gas.estimate.isLoading) ...[
                const SizedBox(width: 10),
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(details.join(' · '), style: theme.textTheme.bodySmall),
        ],
      );
    }

    final issues = gas.issues;

    return InkWell(
      borderRadius: BorderRadius.circular(GonkaRadius.sm),
      onTap: () => showGasSettingsSheet(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(l10n.commonFee, style: theme.textTheme.bodySmall),
                const SizedBox(width: 8),
                if (settings != null)
                  StatusPill(
                    label: settings.mode == GasMode.auto
                        ? l10n.gasModeAuto
                        : l10n.gasModeManual,
                    color: settings.mode == GasMode.auto
                        ? GonkaColors.accentBlue
                        : GonkaColors.warning,
                  ),
                const Spacer(),
                const Icon(Icons.tune, size: 18, color: GonkaColors.iconMuted),
              ],
            ),
            const SizedBox(height: 6),
            value,
            for (final issue in issues)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  gasIssueText(l10n, issue),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: issue.isBlocking
                        ? GonkaColors.error
                        : GonkaColors.warning,
                  ),
                ),
              ),
            if (insufficientBalance)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l10n.gasInsufficientBalance,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: GonkaColors.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
