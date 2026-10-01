import '../l10n/app_localizations.dart';

String localizeError(AppLocalizations l10n, String? raw) {
  if (raw == null || raw.isEmpty) return l10n.errorGeneric;
  final msg = raw.replaceFirst('Exception: ', '');

  if (msg.contains('No active node')) return l10n.errorNoActiveNode;
  if (msg.contains('Sender is not a registered participant')) {
    return l10n.pocDelegationErrorSenderNotParticipant;
  }
  if (msg.contains('Delegate is not a registered participant')) {
    return l10n.pocDelegationErrorDelegateNotParticipant;
  }
  final lower = msg.toLowerCase();
  if (lower.contains('insufficient fee')) return l10n.errorInsufficientFee;
  if (lower.contains('transaction fee exceeds maximum')) {
    return l10n.gasIssueFeeAboveMax;
  }
  if (lower.contains('out of gas')) return l10n.errorOutOfGas;
  if (msg.contains('Mnemonic not found')) return l10n.errorMnemonicNotFound;
  if (msg.contains('Invalid mnemonic')) return l10n.errorInvalidMnemonic;

  return msg;
}
