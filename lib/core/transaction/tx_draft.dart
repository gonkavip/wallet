import '../../config/constants.dart';
import '../crypto/address_service.dart';
import 'msg_collateral.dart';
import 'msg_grant.dart';
import 'msg_send.dart';
import 'msg_set_poc_delegation.dart';
import 'msg_unjail.dart';
import 'msg_vote.dart';
import 'tx_message.dart';

class TxDraft {
  final List<TxMessage> messages;
  final String memo;

  final bool waitConfirm;

  const TxDraft({
    required this.messages,
    this.memo = '',
    this.waitConfirm = false,
  });

  List<String> get typeUrls => messages.map((m) => m.typeUrl).toList();

  factory TxDraft.send({
    required String fromAddress,
    required String toAddress,
    required String amount,
    String memo = '',
  }) =>
      TxDraft(
        messages: [
          MsgSend(
            fromAddress: fromAddress,
            toAddress: toAddress,
            denom: GonkaConstants.baseDenom,
            amount: amount,
          ),
        ],
        memo: memo,
      );

  factory TxDraft.depositCollateral({
    required String fromAddress,
    required String amount,
  }) =>
      TxDraft(messages: [
        MsgDepositCollateral(
          participant: fromAddress,
          denom: GonkaConstants.baseDenom,
          amount: amount,
        ),
      ]);

  factory TxDraft.withdrawCollateral({
    required String fromAddress,
    required String amount,
  }) =>
      TxDraft(messages: [
        MsgWithdrawCollateral(
          participant: fromAddress,
          denom: GonkaConstants.baseDenom,
          amount: amount,
        ),
      ]);

  factory TxDraft.setPocDelegation({
    required String fromAddress,
    required String modelId,
    required String delegateTo,
  }) =>
      TxDraft(
        messages: [
          MsgSetPocDelegation(
            sender: fromAddress,
            modelId: modelId,
            delegateTo: delegateTo,
          ),
        ],
        waitConfirm: true,
      );

  factory TxDraft.grantMlOps({
    required String fromAddress,
    required String granteeAddress,
    required List<String> permissions,
    required bool addFeeAllowance,
    DateTime? now,
  }) {
    final expiration = (now ?? DateTime.now()).toUtc().add(mlOpsGrantValidity);
    return TxDraft(
      messages: [
        ...buildMlOpsGrants(
          granter: fromAddress,
          grantee: granteeAddress,
          permissions: permissions,
          expiration: expiration,
        ),
        if (addFeeAllowance)
          MsgGrantAllowance(
            granter: fromAddress,
            grantee: granteeAddress,
            spendLimit: mlOpsFeeAllowanceNgonka,
            expiration: expiration,
          ),
      ],
      waitConfirm: true,
    );
  }

  factory TxDraft.unjail({required String fromAddress}) => TxDraft(
        messages: [
          MsgUnjail(
              validatorAddr: AddressService.toValoperAddress(fromAddress)),
        ],
        waitConfirm: true,
      );

  factory TxDraft.vote({
    required String fromAddress,
    required int proposalId,
    required VoteOption option,
  }) =>
      TxDraft(
        messages: [
          MsgVote(proposalId: proposalId, voter: fromAddress, option: option),
        ],
        waitConfirm: true,
      );
}

class GrantMlOpsDraft {
  final TxDraft draft;
  final int permissionCount;
  final bool addsFeeAllowance;

  const GrantMlOpsDraft({
    required this.draft,
    required this.permissionCount,
    required this.addsFeeAllowance,
  });
}
