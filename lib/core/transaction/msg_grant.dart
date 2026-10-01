import 'dart:typed_data';
import '../../config/constants.dart';
import 'protobuf_utils.dart';
import 'tx_message.dart';

class MsgGrant implements TxMessage {
  final String granter;
  final String grantee;
  final String authorizedMsgTypeUrl;
  final DateTime expiration;

  MsgGrant({
    required this.granter,
    required this.grantee,
    required this.authorizedMsgTypeUrl,
    required this.expiration,
  });

  @override
  String get typeUrl => GonkaConstants.msgGrantTypeUrl;

  @override
  Uint8List encode() {
    final writer = ProtobufWriter();
    writer.writeString(1, granter);
    writer.writeString(2, grantee);
    writer.writeMessage(3, _encodeGrant());
    return writer.toBytes();
  }

  Uint8List _encodeGrant() {
    final grant = ProtobufWriter();
    grant.writeMessage(1, _encodeAuthorization());
    grant.writeMessage(2, encodeTimestamp(expiration));
    return grant.toBytes();
  }

  Uint8List _encodeAuthorization() {
    final any = ProtobufWriter();
    any.writeString(1, '/cosmos.authz.v1beta1.GenericAuthorization');
    final generic = ProtobufWriter();
    generic.writeString(1, authorizedMsgTypeUrl);
    any.writeBytes(2, generic.toBytes());
    return any.toBytes();
  }

}

Uint8List encodeTimestamp(DateTime time) {
  final ts = ProtobufWriter();
  final seconds = time.millisecondsSinceEpoch ~/ 1000;
  final nanos = (time.millisecondsSinceEpoch % 1000) * 1000000;
  ts.writeUint64(1, seconds);
  if (nanos > 0) {
    ts.writeVarint(2, nanos);
  }
  return ts.toBytes();
}

const List<String> mlOpsPermissionsV0215 = [
  '/inference.inference.MsgClaimRewards',
  '/inference.inference.MsgSubmitPocBatch',
  '/inference.inference.MsgSubmitPocValidationsV2',
  '/inference.inference.MsgPoCV2StoreCommit',
  '/inference.inference.MsgMLNodeWeightDistribution',
  '/inference.inference.MsgSubmitSeed',
  '/inference.inference.MsgBridgeExchange',
  '/inference.inference.MsgSubmitNewUnfundedParticipant',
  '/inference.inference.MsgSubmitHardwareDiff',
  '/inference.bls.MsgSubmitDealerPart',
  '/inference.bls.MsgSubmitVerificationVector',
  '/inference.bls.MsgRespondDealerComplaints',
  '/inference.bls.MsgRequestThresholdSignature',
  '/inference.bls.MsgSubmitPartialSignature',
  '/inference.bls.MsgSubmitGroupKeyValidationSignature',
];

const List<String> mlOpsPermissionsV0216 = [
  '/inference.inference.MsgClaimRewards',
  '/inference.inference.MsgSubmitPocBatch',
  '/inference.inference.MsgSubmitPocValidationsV2',
  '/inference.inference.MsgPoCV2StoreCommit',
  '/inference.inference.MsgSubmitPoCChallengeValidations',
  '/inference.inference.MsgPoCChallengeStoreCommit',
  '/inference.inference.MsgMLNodeWeightDistribution',
  '/inference.inference.MsgSubmitSeed',
  '/inference.inference.MsgBridgeExchange',
  '/inference.inference.MsgSubmitNewUnfundedParticipant',
  '/inference.inference.MsgSubmitHardwareDiff',
  '/inference.inference.MsgDeclarePoCIntent',
  '/inference.bls.MsgSubmitDealerPart',
  '/inference.bls.MsgSubmitVerificationVector',
  '/inference.bls.MsgRespondDealerComplaints',
  '/inference.bls.MsgSubmitPartialSignature',
  '/inference.bls.MsgSubmitGroupKeyValidationSignature',
];

const Duration mlOpsGrantValidity = Duration(days: 365);

final BigInt mlOpsFeeAllowanceNgonka = BigInt.from(10000000000);

List<String> mlOpsPermissionsForChainVersion(String version) {
  final match = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(version);
  if (match == null) return mlOpsPermissionsV0216;
  final parts = [1, 2, 3].map((i) => int.parse(match.group(i)!)).toList();
  final isBefore0216 = parts[0] == 0 && (parts[1] < 2 || (parts[1] == 2 && parts[2] < 16));
  return isBefore0216 ? mlOpsPermissionsV0215 : mlOpsPermissionsV0216;
}

List<MsgGrant> buildMlOpsGrants({
  required String granter,
  required String grantee,
  required List<String> permissions,
  required DateTime expiration,
}) {
  return permissions
      .map((msgUrl) => MsgGrant(
            granter: granter,
            grantee: grantee,
            authorizedMsgTypeUrl: msgUrl,
            expiration: expiration,
          ))
      .toList();
}

class MsgGrantAllowance implements TxMessage {
  final String granter;
  final String grantee;
  final BigInt spendLimit;
  final DateTime expiration;

  MsgGrantAllowance({
    required this.granter,
    required this.grantee,
    required this.spendLimit,
    required this.expiration,
  });

  @override
  String get typeUrl => GonkaConstants.msgGrantAllowanceTypeUrl;

  @override
  Uint8List encode() {
    final coin = ProtobufWriter()
      ..writeString(1, GonkaConstants.baseDenom)
      ..writeString(2, spendLimit.toString());
    final basic = ProtobufWriter()
      ..writeMessage(1, coin.toBytes())
      ..writeMessage(2, encodeTimestamp(expiration));
    final any = ProtobufWriter()
      ..writeString(1, '/cosmos.feegrant.v1beta1.BasicAllowance')
      ..writeBytes(2, basic.toBytes());

    final writer = ProtobufWriter();
    writer.writeString(1, granter);
    writer.writeString(2, grantee);
    writer.writeMessage(3, any.toBytes());
    return writer.toBytes();
  }
}
