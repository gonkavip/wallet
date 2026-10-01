import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/providers/collateral_provider.dart';
import '../../../state/providers/wallet_provider.dart';
import '../../../state/providers/auth_provider.dart';
import '../../../state/providers/balance_provider.dart';
import '../../../state/providers/gas_provider.dart';
import '../../../core/transaction/tx_draft.dart';
import '../../widgets/fee_row.dart';
import '../../widgets/address_display.dart';
import '../../widgets/amount_display.dart';
import '../../widgets/responsive_center.dart';

class CollateralConfirmScreen extends ConsumerStatefulWidget {
  final String amountNgonka;
  final bool isDeposit;

  final bool isMax;

  const CollateralConfirmScreen({
    super.key,
    required this.amountNgonka,
    required this.isDeposit,
    this.isMax = false,
  });

  @override
  ConsumerState<CollateralConfirmScreen> createState() =>
      _CollateralConfirmScreenState();
}

class _CollateralConfirmScreenState
    extends ConsumerState<CollateralConfirmScreen> {
  bool _authenticating = false;
  bool _broadcasting = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_estimate);
  }

  void _estimate() {
    final wallet = ref.read(activeWalletProvider);
    if (wallet == null) return;
    final draft = widget.isDeposit
        ? TxDraft.depositCollateral(
            fromAddress: wallet.address, amount: widget.amountNgonka)
        : TxDraft.withdrawCollateral(
            fromAddress: wallet.address, amount: widget.amountNgonka);
    ref.read(gasControllerProvider.notifier).estimate(draft, wallet.address);
  }

  BigInt _effectiveAmount() {
    final requested = BigInt.parse(widget.amountNgonka);
    if (!widget.isMax) return requested;
    final spendable = ref.read(balanceProvider).valueOrNull?.spendable;
    if (spendable == null) return requested;
    return spendable - ref.read(gasControllerProvider).fee;
  }

  Future<void> _authenticate() async {
    setState(() => _authenticating = true);
    final auth = ref.read(authServiceProvider);
    final storage = ref.read(secureStorageProvider);
    final reason = AppLocalizations.of(context).authBiometricReason;

    final bioEnabled = await storage.isBiometricEnabled();
    if (bioEnabled) {
      final success = await auth.authenticateBiometric(reason: reason);
      if (success) {
        setState(() => _authenticating = false);
        _execute();
        return;
      }
    }

    if (!mounted) return;
    final success = await context.push<bool>('/auth/pin-verify') ?? false;
    if (success) {
      setState(() => _authenticating = false);
      _execute();
      return;
    }
    setState(() => _authenticating = false);
  }

  void _execute() async {
    final wallet = ref.read(activeWalletProvider);
    final gas = ref.read(gasControllerProvider).settings;
    if (wallet == null || gas == null) return;

    setState(() => _broadcasting = true);

    if (widget.isDeposit) {
      await ref.read(collateralProvider.notifier).deposit(
            gas: gas,
            walletId: wallet.id,
            address: wallet.address,
            amountNgonka: _effectiveAmount().toString(),
          );
    } else {
      await ref.read(collateralProvider.notifier).withdraw(
            gas: gas,
            walletId: wallet.id,
            address: wallet.address,
            amountNgonka: widget.amountNgonka,
          );
    }

    if (!mounted) return;
    final state = ref.read(collateralProvider);
    final result = state.lastTxResult;

    context.push('/miners/collateral/result', extra: {
      'success': result != null && result.isSuccess,
      'txhash': result?.txhash ?? '',
      'error': state.error ?? result?.rawLog ?? '',
      'isDeposit': widget.isDeposit,
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final wallet = ref.watch(activeWalletProvider);
    final gas = ref.watch(gasControllerProvider);
    final spendable = ref.watch(balanceProvider).valueOrNull?.spendable;
    final amount = _effectiveAmount();
    final insufficient = gas.settings != null &&
        spendable != null &&
        (widget.isDeposit
            ? amount <= BigInt.zero || amount + gas.fee > spendable
            : gas.fee > spendable);
    final canConfirm = gas.canSubmit && !insufficient && !_authenticating;
    final title = widget.isDeposit
        ? l10n.collateralConfirmDeposit
        : l10n.collateralConfirmWithdraw;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/miners/collateral');
            }
          },
        ),
      ),
      body: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 16),
        child: ResponsiveCenter(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.commonAction,
                style: Theme.of(context).textTheme.bodySmall),
            Text(
                widget.isDeposit
                    ? l10n.collateralDepositTitle
                    : l10n.collateralWithdrawTitle,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),

            Text(l10n.commonAddress,
                style: Theme.of(context).textTheme.bodySmall),
            if (wallet != null) AddressDisplay(address: wallet.address),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),

            Text(l10n.commonAmount,
                style: Theme.of(context).textTheme.bodySmall),
            AmountDisplay(amountNgonka: amount, exact: true),
            if (widget.isMax)
              Text(l10n.gasMaxMinusFee,
                  style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),

            FeeRow(insufficientBalance: insufficient),

            const Spacer(),

            if (_broadcasting)
              const Center(child: CircularProgressIndicator())
            else
              SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton(
                  onPressed: canConfirm ? _authenticate : null,
                  child: Text(_authenticating
                      ? l10n.confirmSendAuthenticating
                      : (widget.isDeposit
                          ? l10n.collateralConfirmDepositButton
                          : l10n.collateralConfirmWithdrawButton)),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}
