import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/constants.dart';
import '../../config/design_tokens.dart';
import '../../core/fee/gas_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../state/providers/gas_provider.dart';
import 'fee_row.dart';

Future<void> showGasSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    constraints: const BoxConstraints(maxWidth: 600),
    isScrollControlled: true,
    builder: (_) => const _GasSettingsSheet(),
  );
}

class _GasSettingsSheet extends ConsumerStatefulWidget {
  const _GasSettingsSheet();

  @override
  ConsumerState<_GasSettingsSheet> createState() => _GasSettingsSheetState();
}

class _GasSettingsSheetState extends ConsumerState<_GasSettingsSheet> {
  late GasMode _mode;
  final _limitController = TextEditingController();
  final _priceController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final gas = ref.read(gasControllerProvider);
    final settings = gas.settings;
    _mode = settings?.mode ??
        (gas.estimateValue != null ? GasMode.auto : GasMode.manual);
    final initial = settings ?? _fallbackSettings(gas.estimateValue);
    _limitController.text = initial.gasLimit.toString();
    _priceController.text = initial.gasPrice.toString();
  }

  @override
  void dispose() {
    _limitController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  GasSettings _fallbackSettings(FeeEstimate? estimate) {
    if (estimate != null) return GasSettings.auto(estimate);
    return GasSettings(
      mode: GasMode.manual,
      gasLimit: GonkaConstants.fallbackGasLimit,
      gasPrice: BigInt.one,
    );
  }

  GasSettings? _currentSettings(FeeEstimate? estimate) {
    if (_mode == GasMode.auto) {
      return estimate == null ? null : GasSettings.auto(estimate);
    }
    final limit = int.tryParse(_limitController.text) ?? 0;
    final price = BigInt.tryParse(_priceController.text) ?? BigInt.zero;
    return GasSettings(mode: GasMode.manual, gasLimit: limit, gasPrice: price);
  }

  void _setMode(GasMode mode, FeeEstimate? estimate) {
    setState(() {
      _mode = mode;
      if (mode == GasMode.auto && estimate != null) {
        final auto = GasSettings.auto(estimate);
        _limitController.text = auto.gasLimit.toString();
        _priceController.text = auto.gasPrice.toString();
      }
    });
  }

  void _applyPreset(double multiplier, FeeEstimate estimate) {
    setState(() {
      _mode = GasMode.manual;
      _limitController.text = estimate.limitFor(multiplier).toString();
    });
  }

  void _done(FeeEstimate? estimate) {
    final notifier = ref.read(gasControllerProvider.notifier);
    if (_mode == GasMode.auto) {
      notifier.resetAuto();
    } else {
      final s = _currentSettings(estimate)!;
      notifier.applyManual(gasLimit: s.gasLimit, gasPrice: s.gasPrice);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final gas = ref.watch(gasControllerProvider);
    final estimate = gas.estimateValue;
    final settings = _currentSettings(estimate);
    final issues =
        settings == null ? const <GasIssue>[] : validateGas(settings, estimate);
    final canApply = settings != null && !issues.any((i) => i.isBlocking);
    final manual = _mode == GasMode.manual;

    final fee = settings?.fee;
    final feeText = fee == null
        ? '—'
        : fee == BigInt.zero
            ? l10n.gasFeeFree
            : '${formatGnk(fee)} ${GonkaConstants.displayDenom}';

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(l10n.gasTitle, style: theme.textTheme.titleMedium),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SegmentedButton<GasMode>(
                segments: [
                  ButtonSegment(
                    value: GasMode.auto,
                    label: Text(l10n.gasModeAuto),
                    enabled: estimate != null,
                  ),
                  ButtonSegment(
                    value: GasMode.manual,
                    label: Text(l10n.gasModeManual),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => _setMode(s.first, estimate),
              ),
              if (!manual) ...[
                const SizedBox(height: 8),
                Text(l10n.gasAutoDescription, style: theme.textTheme.bodySmall),
              ],
              const SizedBox(height: 20),
              TextField(
                controller: _limitController,
                enabled: manual,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(15),
                ],
                decoration: InputDecoration(labelText: l10n.gasLimitLabel),
                onChanged: (_) => setState(() {}),
              ),
              if (estimate != null) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${l10n.gasHeadroom}:',
                        style: theme.textTheme.bodySmall),
                    for (final k in GonkaConstants.gasPresets)
                      ChoiceChip(
                        label: Text('×$k'),
                        selected: _limitController.text ==
                            estimate.limitFor(k).toString(),
                        onSelected: (_) => _applyPreset(k, estimate),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _priceController,
                enabled: manual,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(12),
                ],
                decoration: InputDecoration(
                  labelText: l10n.gasPriceLabel,
                  suffixText: l10n.gasPriceUnit,
                  helperText: estimate == null
                      ? null
                      : l10n.gasNetworkMinimum(estimate.networkPrice.toString()),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 8),
              _InfoLine(label: l10n.commonFee, value: feeText, strong: true),
              if (fee != null && fee > BigInt.zero)
                _InfoLine(
                  label: '',
                  value: '${formatNgonka(fee)} ${GonkaConstants.baseDenom}',
                ),
              if (estimate != null)
                _InfoLine(
                  label: l10n.gasNetworkEstimate,
                  value: '${formatNgonka(BigInt.from(estimate.gasUsed))} gas',
                ),
              for (final issue in issues)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    gasIssueText(l10n, issue),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: issue.isBlocking
                          ? GonkaColors.error
                          : GonkaColors.warning,
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: estimate == null
                          ? null
                          : () => _setMode(GasMode.auto, estimate),
                      child: Text(l10n.gasReset),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: canApply ? () => _done(estimate) : null,
                      child: Text(l10n.commonDone),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final String label;
  final String value;
  final bool strong;

  const _InfoLine({
    required this.label,
    required this.value,
    this.strong = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const Spacer(),
          Text(
            value,
            style: strong
                ? theme.textTheme.titleMedium
                : theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
