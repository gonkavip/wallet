class FeeGroups {
  static const String epoch = 'epoch';
  static const String cosmos = 'cosmos';
  static const String governance = 'governance';
  static const String ibc = 'ibc';
  static const String wasm = 'wasm';

  static const Map<String, String> _explicit = {
    '/inference.collateral.MsgDepositCollateral': epoch,
    '/inference.collateral.MsgWithdrawCollateral': epoch,
    '/inference.inference.MsgSetPoCDelegation': epoch,
    '/inference.inference.MsgRefusePoCDelegation': epoch,
    '/inference.inference.MsgDeclarePoCIntent': epoch,
    '/inference.inference.MsgClaimRewards': epoch,
    '/inference.streamvesting.MsgTransferWithVesting': cosmos,
    '/inference.streamvesting.MsgBatchTransferWithVesting': cosmos,
  };

  static const List<String> _governancePrefixes = [
    '/cosmos.gov.',
    '/cosmos.upgrade.',
    '/cosmos.consensus.',
    '/cosmos.mint.',
    '/cosmos.auth.v1beta1.',
  ];

  static const List<String> _cosmosPrefixes = [
    '/cosmos.bank.',
    '/cosmos.staking.',
    '/cosmos.distribution.',
    '/cosmos.slashing.',
    '/cosmos.authz.',
    '/cosmos.feegrant.',
    '/cosmos.group.',
    '/cosmos.vesting.',
    '/cosmos.auth.vesting.',
    '/cosmos.evidence.',
    '/cosmos.nft.',
    '/cosmos.circuit.',
    '/cosmos.crisis.',
  ];

  static String forTypeUrl(String typeUrl) {
    final explicit = _explicit[typeUrl];
    if (explicit != null) return explicit;
    if (typeUrl == '/cosmos.authz.v1beta1.MsgExec') return '';
    for (final p in _governancePrefixes) {
      if (typeUrl.startsWith(p)) return governance;
    }
    for (final p in _cosmosPrefixes) {
      if (typeUrl.startsWith(p)) return cosmos;
    }
    if (typeUrl.startsWith('/ibc.')) return ibc;
    if (typeUrl.startsWith('/cosmwasm.wasm.')) return wasm;
    return '';
  }
}
