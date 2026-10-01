import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:hex/hex.dart';
import '../../config/constants.dart';
import '../crypto/hd_key_service.dart';
import '../fee/fee_params.dart';
import '../fee/gas_settings.dart';
import '../network/node_client.dart';
import '../network/node_manager.dart';
import 'msg_grant.dart';
import 'msg_vote.dart';
import 'tx_builder.dart';
import 'tx_draft.dart';

class _KeyPair {
  final Uint8List privateKey;
  final Uint8List publicKey;
  _KeyPair(this.privateKey, this.publicKey);
}

_KeyPair _keyPairFromHex(String privateKeyHex) {
  final cleaned = normalizePrivateKeyHex(privateKeyHex);
  final priv = Uint8List.fromList(HEX.decode(cleaned));
  final pub = HDKeyService.publicKeyFromPrivate(priv);
  return _KeyPair(priv, pub);
}

class BroadcastService {
  final NodeManager _nodeManager;
  FeeParams? _feeParams;
  DateTime? _feeParamsFetchedAt;

  BroadcastService(this._nodeManager);

  Future<FeeParams> _getFeeParams(NodeClient client) async {
    final cached = _feeParams;
    final fetchedAt = _feeParamsFetchedAt;
    if (cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < GonkaConstants.feeParamsCacheTtl) {
      return cached;
    }
    final fresh = await client.getFeeParams();
    _feeParams = fresh;
    _feeParamsFetchedAt = DateTime.now();
    return fresh;
  }

  void invalidateFeeParams() {
    _feeParams = null;
    _feeParamsFetchedAt = null;
  }

  Future<FeeEstimate> estimate({
    required TxDraft draft,
    required String fromAddress,
  }) async {
    final client = _nodeManager.client;
    if (client == null) throw Exception('No active node');

    try {
      final accountInfo = await client.getAccountInfo(fromAddress);
      final feeParams = await _getFeeParams(client);
      final txBase64 = TxBuilder.buildForSimulation(
        messages: draft.messages,
        sequence: accountInfo.sequence,
        memo: draft.memo,
      );
      final gasUsed = await client.simulateTx(txBase64);
      _nodeManager.reportSuccess();
      return FeeEstimate(
        gasUsed: gasUsed,
        networkPrice: feeParams.priceFor(draft.typeUrls),
      );
    } on DioException {
      _nodeManager.reportError();
      rethrow;
    }
  }

  Future<BroadcastResult> broadcast({
    required TxDraft draft,
    required String privateKeyHex,
    required String fromAddress,
    required GasSettings gas,
  }) async {
    final client = _nodeManager.client;
    if (client == null) throw Exception('No active node');

    final accountInfo = await client.getAccountInfo(fromAddress);
    final kp = _keyPairFromHex(privateKeyHex);
    final privateKey = kp.privateKey;
    final publicKey = kp.publicKey;

    try {
      final txBase64 = TxBuilder.buildAndSign(
        messages: draft.messages,
        publicKey: publicKey,
        privateKey: privateKey,
        accountNumber: accountInfo.accountNumber,
        sequence: accountInfo.sequence,
        gasLimit: gas.gasLimit,
        feeAmount: gas.fee,
        memo: draft.memo,
      );

      final result = await client.broadcastTx(txBase64);
      _nodeManager.reportSuccess();

      if (!result.isSuccess &&
          result.rawLog.toLowerCase().contains('insufficient fee')) {
        invalidateFeeParams();
      }

      if (draft.waitConfirm && result.isSuccess && result.txhash.isNotEmpty) {
        final confirmed = await _confirmTx(client, result.txhash);
        if (confirmed != null) return confirmed;
      }

      return result;
    } catch (e) {
      _nodeManager.reportError();
      rethrow;
    } finally {
      HDKeyService.zeroKey(privateKey);
    }
  }

  Future<BroadcastResult?> _confirmTx(NodeClient client, String txhash) async {
    for (var i = 0; i < 6; i++) {
      await Future.delayed(const Duration(seconds: 2));
      final onChain = await client.getTxByHash(txhash);
      if (onChain != null) return onChain;
    }
    return null;
  }

  Future<BroadcastResult> send({
    required String privateKeyHex,
    required String fromAddress,
    required String toAddress,
    required String amount,
    required GasSettings gas,
    String memo = '',
  }) =>
      broadcast(
        draft: TxDraft.send(
          fromAddress: fromAddress,
          toAddress: toAddress,
          amount: amount,
          memo: memo,
        ),
        privateKeyHex: privateKeyHex,
        fromAddress: fromAddress,
        gas: gas,
      );

  Future<BroadcastResult> depositCollateral({
    required String privateKeyHex,
    required String fromAddress,
    required String amount,
    required GasSettings gas,
  }) =>
      broadcast(
        draft: TxDraft.depositCollateral(
            fromAddress: fromAddress, amount: amount),
        privateKeyHex: privateKeyHex,
        fromAddress: fromAddress,
        gas: gas,
      );

  Future<BroadcastResult> withdrawCollateral({
    required String privateKeyHex,
    required String fromAddress,
    required String amount,
    required GasSettings gas,
  }) =>
      broadcast(
        draft: TxDraft.withdrawCollateral(
            fromAddress: fromAddress, amount: amount),
        privateKeyHex: privateKeyHex,
        fromAddress: fromAddress,
        gas: gas,
      );

  Future<BroadcastResult> setPocDelegation({
    required String privateKeyHex,
    required String fromAddress,
    required String modelId,
    required String delegateTo,
    required GasSettings gas,
  }) =>
      broadcast(
        draft: TxDraft.setPocDelegation(
          fromAddress: fromAddress,
          modelId: modelId,
          delegateTo: delegateTo,
        ),
        privateKeyHex: privateKeyHex,
        fromAddress: fromAddress,
        gas: gas,
      );

  Future<GrantMlOpsDraft> prepareGrantMlOps({
    required String fromAddress,
    required String granteeAddress,
  }) async {
    final client = _nodeManager.client;
    if (client == null) throw Exception('No active node');
    try {
      final version = await client.getChainVersion();
      final hasAllowance =
          await client.hasFeeAllowance(fromAddress, granteeAddress);
      final permissions = mlOpsPermissionsForChainVersion(version);
      return GrantMlOpsDraft(
        draft: TxDraft.grantMlOps(
          fromAddress: fromAddress,
          granteeAddress: granteeAddress,
          permissions: permissions,
          addFeeAllowance: !hasAllowance,
        ),
        permissionCount: permissions.length,
        addsFeeAllowance: !hasAllowance,
      );
    } on DioException {
      _nodeManager.reportError();
      rethrow;
    }
  }

  Future<BroadcastResult> unjail({
    required String privateKeyHex,
    required String fromAddress,
    required GasSettings gas,
  }) =>
      broadcast(
        draft: TxDraft.unjail(fromAddress: fromAddress),
        privateKeyHex: privateKeyHex,
        fromAddress: fromAddress,
        gas: gas,
      );

  Future<BroadcastResult> vote({
    required String privateKeyHex,
    required String fromAddress,
    required int proposalId,
    required VoteOption option,
    required GasSettings gas,
  }) =>
      broadcast(
        draft: TxDraft.vote(
          fromAddress: fromAddress,
          proposalId: proposalId,
          option: option,
        ),
        privateKeyHex: privateKeyHex,
        fromAddress: fromAddress,
        gas: gas,
      );
}
