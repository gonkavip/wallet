import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonka_wallet/config/constants.dart';
import 'package:gonka_wallet/core/fee/fee_groups.dart';
import 'package:gonka_wallet/core/fee/fee_params.dart';
import 'package:gonka_wallet/core/fee/gas_settings.dart';
import 'package:gonka_wallet/core/transaction/msg_grant.dart';
import 'package:gonka_wallet/core/transaction/protobuf_utils.dart';
import 'package:gonka_wallet/core/transaction/tx_draft.dart';
import 'package:gonka_wallet/core/walletconnect/auth_info_decoder.dart';

void main() {
  group('FeeGroups', () {
    test('wallet message types map to chain fee groups', () {
      expect(FeeGroups.forTypeUrl(GonkaConstants.msgSendTypeUrl), 'cosmos');
      expect(FeeGroups.forTypeUrl(GonkaConstants.msgGrantTypeUrl), 'cosmos');
      expect(FeeGroups.forTypeUrl(GonkaConstants.msgUnjailTypeUrl), 'cosmos');
      expect(FeeGroups.forTypeUrl(GonkaConstants.msgDepositCollateralTypeUrl),
          'epoch');
      expect(FeeGroups.forTypeUrl(GonkaConstants.msgWithdrawCollateralTypeUrl),
          'epoch');
      expect(FeeGroups.forTypeUrl(GonkaConstants.msgSetPocDelegationTypeUrl),
          'epoch');
      expect(FeeGroups.forTypeUrl(GonkaConstants.msgVoteTypeUrl), 'governance');
    });

    test('vesting accounts stay cosmos, auth params are governance', () {
      expect(
          FeeGroups.forTypeUrl(
              '/cosmos.vesting.v1beta1.MsgCreateVestingAccount'),
          'cosmos');
      expect(FeeGroups.forTypeUrl('/cosmos.auth.v1beta1.MsgUpdateParams'),
          'governance');
    });

    test('MsgExec and unknown types are ungrouped', () {
      expect(FeeGroups.forTypeUrl('/cosmos.authz.v1beta1.MsgExec'), '');
      expect(FeeGroups.forTypeUrl('/inference.inference.MsgUnknown'), '');
    });
  });

  group('FeeParams', () {
    test('pre-v0.2.16 params: everything free', () {
      final p = FeeParams.fromJson({
        'min_gas_price_ngonka': '0',
        'base_validation_gas': '500000',
        'gas_per_poc_count': '100',
      });
      expect(p.priceFor([GonkaConstants.msgSendTypeUrl]), BigInt.zero);
      expect(p.priceFor([GonkaConstants.msgVoteTypeUrl]), BigInt.zero);
    });

    test('v0.2.16 defaults: epoch + cosmos at 1, governance free', () {
      final p = FeeParams.fromJson({
        'min_gas_price_ngonka': '0',
        'enabled_fee_groups': ['epoch', 'cosmos'],
        'groups': [
          {'name': 'epoch', 'min_gas_price': '1'},
          {'name': 'cosmos', 'min_gas_price': '1'},
        ],
      });
      expect(p.priceFor([GonkaConstants.msgSendTypeUrl]), BigInt.one);
      expect(p.priceFor([GonkaConstants.msgDepositCollateralTypeUrl]),
          BigInt.one);
      expect(p.priceFor([GonkaConstants.msgVoteTypeUrl]), BigInt.zero);
    });

    test('tx price is the max over enabled groups of its messages', () {
      final p = FeeParams.fromJson({
        'enabled_fee_groups': ['epoch', 'cosmos'],
        'groups': [
          {'name': 'epoch', 'min_gas_price': '10'},
          {'name': 'cosmos', 'min_gas_price': '3'},
          {'name': 'governance', 'min_gas_price': '50'},
        ],
      });
      expect(
          p.priceFor([
            GonkaConstants.msgSendTypeUrl,
            GonkaConstants.msgDepositCollateralTypeUrl,
          ]),
          BigInt.from(10));
      expect(p.priceFor([GonkaConstants.msgVoteTypeUrl]), BigInt.zero);
    });

    test('legacy global min price applies when no group charges', () {
      final p = FeeParams.fromJson({'min_gas_price_ngonka': '2'});
      expect(p.priceFor([GonkaConstants.msgVoteTypeUrl]), BigInt.from(2));
    });

    test('null json is free', () {
      expect(FeeParams.fromJson(null).priceFor([GonkaConstants.msgSendTypeUrl]),
          BigInt.zero);
    });
  });

  group('GasSettings', () {
    final estimate = FeeEstimate(gasUsed: 84000, networkPrice: BigInt.one);

    test('auto applies 1.5x headroom at network price', () {
      final s = GasSettings.auto(estimate);
      expect(s.mode, GasMode.auto);
      expect(s.gasLimit, 126000);
      expect(s.fee, BigInt.from(126000));
    });

    test('presets scale the network estimate', () {
      expect(estimate.limitFor(1.2), 100800);
      expect(estimate.limitFor(2.0), 168000);
    });

    test('fee uses BigInt math without overflow', () {
      final s = GasSettings(
        mode: GasMode.manual,
        gasLimit: 9000000000000000,
        gasPrice: BigInt.from(1000000),
      );
      expect(s.fee, BigInt.parse('9000000000000000000000'));
    });

    test('validation flags blocking and warning issues', () {
      expect(validateGas(GasSettings.auto(estimate), estimate), isEmpty);

      final zero = GasSettings(
          mode: GasMode.manual, gasLimit: 0, gasPrice: BigInt.one);
      expect(validateGas(zero, estimate), contains(GasIssue.limitZero));

      final cheap = GasSettings(
          mode: GasMode.manual, gasLimit: 126000, gasPrice: BigInt.zero);
      expect(validateGas(cheap, estimate),
          contains(GasIssue.priceBelowMinimum));

      final huge = GasSettings(
          mode: GasMode.manual,
          gasLimit: 200000,
          gasPrice: BigInt.from(1000000));
      expect(validateGas(huge, estimate), contains(GasIssue.feeAboveMax));

      final tight = GasSettings(
          mode: GasMode.manual, gasLimit: 50000, gasPrice: BigInt.one);
      final issues = validateGas(tight, estimate);
      expect(issues, [GasIssue.limitBelowEstimate]);
      expect(issues.single.isBlocking, false);
    });

    test('exactly 100 GNK is allowed, one ngonka more is not', () {
      final atCap = GasSettings(
          mode: GasMode.manual,
          gasLimit: 100000000,
          gasPrice: BigInt.from(1000));
      expect(atCap.fee, BigInt.from(GonkaConstants.maxTxFeeNgonka));
      expect(validateGas(atCap, estimate), isEmpty);

      final over = GasSettings(
          mode: GasMode.manual,
          gasLimit: 100000001,
          gasPrice: BigInt.from(1000));
      expect(validateGas(over, estimate), contains(GasIssue.feeAboveMax));
    });
  });

  group('AuthInfoDecoder', () {
    Uint8List authInfo({List<(String, String)> coins = const [], int gas = 0}) {
      final fee = ProtobufWriter();
      for (final (denom, amount) in coins) {
        final coin = ProtobufWriter()
          ..writeString(1, denom)
          ..writeString(2, amount);
        fee.writeMessage(1, coin.toBytes());
      }
      if (gas > 0) fee.writeUint64(2, gas);
      final signer = ProtobufWriter()..writeUint64(3, 1);
      return (ProtobufWriter()
            ..writeMessage(1, signer.toBytes())
            ..writeMessage(2, fee.toBytes()))
          .toBytes();
    }

    test('decodes ngonka fee and gas limit', () {
      final fee = AuthInfoDecoder.decodeFee(
          authInfo(coins: [('ngonka', '200000')], gas: 200000));
      expect(fee.amount, BigInt.from(200000));
      expect(fee.gasLimit, 200000);
      expect(fee.hasOtherDenoms, false);
      expect(fee.exceedsChainMax, false);
    });

    test('flags fees above the chain cap', () {
      final fee = AuthInfoDecoder.decodeFee(
          authInfo(coins: [('ngonka', '100000000001')], gas: 1));
      expect(fee.exceedsChainMax, true);
    });

    test('empty fee decodes to zero', () {
      final fee = AuthInfoDecoder.decodeFee(authInfo());
      expect(fee.amount, BigInt.zero);
      expect(fee.gasLimit, 0);
    });

    test('other denoms are reported, not summed', () {
      final fee = AuthInfoDecoder.decodeFee(
          authInfo(coins: [('uatom', '5'), ('ngonka', '7')], gas: 10));
      expect(fee.amount, BigInt.from(7));
      expect(fee.hasOtherDenoms, true);
    });
  });

  group('ML ops grant', () {
    test('permission list follows chain version', () {
      expect(mlOpsPermissionsForChainVersion('v0.2.15'), mlOpsPermissionsV0215);
      expect(mlOpsPermissionsForChainVersion('v0.2.9'), mlOpsPermissionsV0215);
      expect(mlOpsPermissionsForChainVersion('v0.2.16'), mlOpsPermissionsV0216);
      expect(mlOpsPermissionsForChainVersion('v0.2.17-rc1'),
          mlOpsPermissionsV0216);
      expect(mlOpsPermissionsForChainVersion('v0.3.0'), mlOpsPermissionsV0216);
      expect(mlOpsPermissionsForChainVersion(''), mlOpsPermissionsV0216);
    });

    test('lists match the chain InferenceOperationKeyPerms', () {
      expect(mlOpsPermissionsV0215.length, 15);
      expect(mlOpsPermissionsV0216.length, 17);
      for (final list in [mlOpsPermissionsV0215, mlOpsPermissionsV0216]) {
        expect(list, isNot(contains('/inference.inference.MsgStartInference')));
        expect(list, contains('/inference.inference.MsgClaimRewards'));
      }
      expect(mlOpsPermissionsV0216,
          contains('/inference.inference.MsgDeclarePoCIntent'));
      expect(mlOpsPermissionsV0216,
          isNot(contains('/inference.bls.MsgRequestThresholdSignature')));
    });

    test('draft adds fee allowance only when requested', () {
      final now = DateTime.utc(2026, 10, 1);
      final withAllowance = TxDraft.grantMlOps(
        fromAddress: 'gonka1cold',
        granteeAddress: 'gonka1warm',
        permissions: mlOpsPermissionsV0215,
        addFeeAllowance: true,
        now: now,
      );
      expect(withAllowance.messages.length, 16);
      expect(withAllowance.typeUrls.last,
          '/cosmos.feegrant.v1beta1.MsgGrantAllowance');
      expect(withAllowance.waitConfirm, true);

      final without = TxDraft.grantMlOps(
        fromAddress: 'gonka1cold',
        granteeAddress: 'gonka1warm',
        permissions: mlOpsPermissionsV0215,
        addFeeAllowance: false,
        now: now,
      );
      expect(without.messages.length, 15);
      expect(without.typeUrls.every((u) => u == GonkaConstants.msgGrantTypeUrl),
          true);
    });

    test('MsgGrantAllowance encodes a 10 GNK BasicAllowance', () {
      final msg = MsgGrantAllowance(
        granter: 'gonka1cold',
        grantee: 'gonka1warm',
        spendLimit: mlOpsFeeAllowanceNgonka,
        expiration: DateTime.utc(2027, 10, 1),
      );
      final fields = <int, Uint8List>{};
      final r = ProtobufReader(msg.encode());
      while (r.hasMore) {
        final (f, _) = r.readTag();
        fields[f] = r.readBytes();
      }
      expect(String.fromCharCodes(fields[1]!), 'gonka1cold');
      expect(String.fromCharCodes(fields[2]!), 'gonka1warm');

      final any = ProtobufReader(fields[3]!);
      var typeUrl = '';
      Uint8List? basic;
      while (any.hasMore) {
        final (f, _) = any.readTag();
        if (f == 1) {
          typeUrl = any.readString();
        } else {
          basic = any.readBytes();
        }
      }
      expect(typeUrl, '/cosmos.feegrant.v1beta1.BasicAllowance');

      final b = ProtobufReader(basic!);
      final (f1, _) = b.readTag();
      expect(f1, 1);
      final coin = ProtobufReader(b.readBytes());
      coin.readTag();
      expect(coin.readString(), 'ngonka');
      coin.readTag();
      expect(coin.readString(), '10000000000');
      final (f2, _) = b.readTag();
      expect(f2, 2, reason: 'expiration timestamp');
    });
  });
}
