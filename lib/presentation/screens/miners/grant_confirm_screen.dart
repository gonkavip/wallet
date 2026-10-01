import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/providers/grant_provider.dart';
import '../../../state/providers/wallet_provider.dart';
import '../../../state/providers/auth_provider.dart';
import '../../../state/providers/balance_provider.dart';
import '../../../state/providers/gas_provider.dart';
import '../../../config/constants.dart';
import '../../../core/transaction/msg_grant.dart';
import '../../../core/transaction/tx_draft.dart';
import '../../../state/providers/send_provider.dart';
import '../../widgets/fee_row.dart';
import '../../widgets/address_display.dart';
import '../../widgets/responsive_center.dart';

class GrantConfirmScreen extends ConsumerStatefulWidget {
  final String granteeAddress;

  const GrantConfirmScreen({
    super.key,
    required this.granteeAddress,
  });

  @override
  ConsumerState<GrantConfirmScreen> createState() =>
      _GrantConfirmScreenState();
}

class _GrantConfirmScreenState extends ConsumerState<GrantConfirmScreen> {
  bool _authenticating = false;
  bool _broadcasting = false;
  GrantMlOpsDraft? _grant;

  @override
  void initState() {
    super.initState();
    Future.microtask(_estimate);
  }

  void _estimate() {
    final wallet = ref.read(activeWalletProvider);
    if (wallet == null) return;
    ref.read(gasControllerProvider.notifier).estimateWith(() async {
      final grant = await ref.read(broadcastServiceProvider).prepareGrantMlOps(
            fromAddress: wallet.address,
            granteeAddress: widget.granteeAddress,
          );
      if (mounted) setState(() => _grant = grant);
      return grant.draft;
    }, wallet.address);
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
    final grant = _grant;
    if (wallet == null || gas == null || grant == null) return;

    setState(() => _broadcasting = true);

    await ref.read(grantProvider.notifier).grantPermissions(
          gas: gas,
          walletId: wallet.id,
          fromAddress: wallet.address,
          draft: grant.draft,
        );

    if (!mounted) return;
    final state = ref.read(grantProvider);
    final result = state.lastTxResult;

    context.push('/miners/grant/result', extra: {
      'success': result != null && result.isSuccess,
      'txhash': result?.txhash ?? '',
      'error': state.error ?? result?.rawLog ?? '',
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final wallet = ref.watch(activeWalletProvider);
    final gas = ref.watch(gasControllerProvider);
    final spendable = ref.watch(balanceProvider).valueOrNull?.spendable;
    final insufficient = gas.settings != null &&
        spendable != null &&
        gas.fee > spendable;
    final canConfirm =
        _grant != null && gas.canSubmit && !insufficient && !_authenticating;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.grantConfirmTitle),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/miners/grant');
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
            Text(l10n.grantConfirmAction,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),

            Text(l10n.commonGranter,
                style: Theme.of(context).textTheme.bodySmall),
            if (wallet != null) AddressDisplay(address: wallet.address),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),

            Text(l10n.commonGrantee,
                style: Theme.of(context).textTheme.bodySmall),
            AddressDisplay(address: widget.granteeAddress, compact: false),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),

            Text(l10n.grantConfirmExpiration,
                style: Theme.of(context).textTheme.bodySmall),
            Text(l10n.grantConfirmExpirationValue,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),

            Text(l10n.grantConfirmPermissions,
                style: Theme.of(context).textTheme.bodySmall),
            Text(
                _grant == null
                    ? '—'
                    : l10n.grantConfirmPermissionsValue(_grant!.permissionCount),
                style: Theme.of(context).textTheme.titleMedium),
            if (_grant != null) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 16),
              Text(l10n.grantConfirmFeeAllowance,
                  style: Theme.of(context).textTheme.bodySmall),
              Text(
                  _grant!.addsFeeAllowance
                      ? '${formatGnk(mlOpsFeeAllowanceNgonka)} ${GonkaConstants.displayDenom}'
                      : l10n.grantConfirmFeeAllowanceExists,
                  style: Theme.of(context).textTheme.titleMedium),
            ],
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
                      : l10n.grantConfirmButton),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}
