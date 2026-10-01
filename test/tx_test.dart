import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:gonka_wallet/core/transaction/protobuf_utils.dart';
import 'package:gonka_wallet/core/transaction/msg_send.dart';
import 'package:gonka_wallet/core/transaction/msg_set_poc_delegation.dart';
import 'package:gonka_wallet/config/constants.dart';
import 'package:gonka_wallet/core/transaction/tx_builder.dart';
import 'package:gonka_wallet/core/crypto/mnemonic_service.dart';
import 'package:gonka_wallet/core/crypto/hd_key_service.dart';

void main() {
  group('ProtobufWriter', () {
    test('encodes varint correctly', () {
      final writer = ProtobufWriter();
      writer.writeVarint(1, 150);
      final bytes = writer.toBytes();
      expect(bytes, [0x08, 0x96, 0x01]);
    });

    test('encodes string correctly', () {
      final writer = ProtobufWriter();
      writer.writeString(1, 'abc');
      final bytes = writer.toBytes();
      expect(bytes, [0x0A, 0x03, 0x61, 0x62, 0x63]);
    });

    test('encodes nested message', () {
      final inner = ProtobufWriter();
      inner.writeVarint(1, 1);
      final innerBytes = inner.toBytes();

      final outer = ProtobufWriter();
      outer.writeMessage(1, innerBytes);
      final bytes = outer.toBytes();

      expect(bytes, [0x0A, 0x02, 0x08, 0x01]);
    });
  });

  group('MsgSend', () {
    test('encodes correctly', () {
      final msg = MsgSend(
        fromAddress: 'gonka1abc',
        toAddress: 'gonka1def',
        denom: 'ngonka',
        amount: '1000000000',
      );
      final bytes = msg.encode();
      expect(bytes.isNotEmpty, true);

      final reader = ProtobufReader(bytes);
      final fields = <int, dynamic>{};
      while (reader.hasMore) {
        final (fieldNumber, wireType) = reader.readTag();
        if (wireType == 2) {
          fields[fieldNumber] = reader.readBytes();
        } else {
          reader.skip(wireType);
        }
      }
      expect(fields.containsKey(1), true);
      expect(fields.containsKey(2), true);
      expect(fields.containsKey(3), true);

      expect(utf8.decode(fields[1]), 'gonka1abc');
      expect(utf8.decode(fields[2]), 'gonka1def');
    });
  });

  group('MsgSetPocDelegation', () {
    Map<int, dynamic> decodeFields(List<int> bytes) {
      final reader = ProtobufReader(Uint8List.fromList(bytes));
      final fields = <int, dynamic>{};
      while (reader.hasMore) {
        final (fieldNumber, wireType) = reader.readTag();
        if (wireType == 2) {
          fields[fieldNumber] = reader.readBytes();
        } else {
          reader.skip(wireType);
        }
      }
      return fields;
    }

    test('uses the correct type URL', () {
      final msg = MsgSetPocDelegation(
        sender: 'gonka1sender',
        modelId: 'MiniMaxAI/MiniMax-M2.7',
        delegateTo: 'gonka1delegate',
      );
      expect(msg.typeUrl, '/inference.inference.MsgSetPoCDelegation');
      expect(msg.typeUrl, GonkaConstants.msgSetPocDelegationTypeUrl);
    });

    test('encodes sender, model_id and delegate_to', () {
      final msg = MsgSetPocDelegation(
        sender: 'gonka1sender',
        modelId: 'MiniMaxAI/MiniMax-M2.7',
        delegateTo: 'gonka1delegate',
      );
      final fields = decodeFields(msg.encode());

      expect(fields.containsKey(1), true);
      expect(fields.containsKey(2), true);
      expect(fields.containsKey(3), true);
      expect(utf8.decode(fields[1]), 'gonka1sender');
      expect(utf8.decode(fields[2]), 'MiniMaxAI/MiniMax-M2.7');
      expect(utf8.decode(fields[3]), 'gonka1delegate');
    });

    test('omits delegate_to (field 3) when cleared', () {
      final msg = MsgSetPocDelegation(
        sender: 'gonka1sender',
        modelId: 'MiniMaxAI/MiniMax-M2.7',
        delegateTo: '',
      );
      final fields = decodeFields(msg.encode());

      expect(fields.containsKey(1), true);
      expect(fields.containsKey(2), true);
      expect(fields.containsKey(3), false);
    });
  });

  group('TxBuilder', () {
    test('builds and signs a transaction', () {
      final mnemonic = MnemonicService.generate();
      final privKey = HDKeyService.derivePrivateKey(mnemonic);
      final pubKey = HDKeyService.derivePublicKey(mnemonic);

      final msg = MsgSend(
        fromAddress: 'gonka1sender',
        toAddress: 'gonka1receiver',
        denom: 'ngonka',
        amount: '1000000000',
      );

      final txBase64 = TxBuilder.buildAndSign(
        messages: [msg],
        publicKey: pubKey,
        privateKey: privKey,
        accountNumber: 42,
        sequence: 7,
        gasLimit: 120000,
        feeAmount: BigInt.from(120000),
      );

      final decoded = base64Decode(txBase64);
      expect(decoded.isNotEmpty, true);

      final reader = ProtobufReader(decoded);
      final fieldNumbers = <int>[];
      while (reader.hasMore) {
        final (fieldNumber, wireType) = reader.readTag();
        fieldNumbers.add(fieldNumber);
        reader.skip(wireType);
      }
      expect(fieldNumbers.contains(1), true);
      expect(fieldNumbers.contains(2), true);
      expect(fieldNumbers.contains(3), true);

      HDKeyService.zeroKey(privKey);
    });

    test('same inputs produce same transaction', () {
      final mnemonic = MnemonicService.generate();
      final privKey = HDKeyService.derivePrivateKey(mnemonic);
      final pubKey = HDKeyService.derivePublicKey(mnemonic);

      final msg = MsgSend(
        fromAddress: 'gonka1sender',
        toAddress: 'gonka1receiver',
        denom: 'ngonka',
        amount: '1000000000',
      );

      final tx1 = TxBuilder.buildAndSign(
        messages: [msg],
        publicKey: pubKey,
        privateKey: privKey,
        accountNumber: 1,
        sequence: 0,
        gasLimit: 100000,
        feeAmount: BigInt.zero,
      );

      final tx2 = TxBuilder.buildAndSign(
        messages: [msg],
        publicKey: pubKey,
        privateKey: privKey,
        accountNumber: 1,
        sequence: 0,
        gasLimit: 100000,
        feeAmount: BigInt.zero,
      );

      expect(tx1, tx2);
      HDKeyService.zeroKey(privKey);
    });

    test('encodes fee amount and gas limit in AuthInfo', () {
      final mnemonic = MnemonicService.generate();
      final privKey = HDKeyService.derivePrivateKey(mnemonic);
      final pubKey = HDKeyService.derivePublicKey(mnemonic);

      final txBase64 = TxBuilder.buildAndSign(
        messages: [_sampleSend()],
        publicKey: pubKey,
        privateKey: privKey,
        accountNumber: 1,
        sequence: 3,
        gasLimit: 150000,
        feeAmount: BigInt.from(150000),
      );

      final fee = _decodeFee(base64Decode(txBase64));
      expect(fee.coins, [('ngonka', '150000')]);
      expect(fee.gasLimit, 150000);
      HDKeyService.zeroKey(privKey);
    });

    test('zero fee omits the amount coin', () {
      final mnemonic = MnemonicService.generate();
      final privKey = HDKeyService.derivePrivateKey(mnemonic);
      final pubKey = HDKeyService.derivePublicKey(mnemonic);

      final txBase64 = TxBuilder.buildAndSign(
        messages: [_sampleSend()],
        publicKey: pubKey,
        privateKey: privKey,
        accountNumber: 1,
        sequence: 0,
        gasLimit: 90000,
        feeAmount: BigInt.zero,
      );

      final fee = _decodeFee(base64Decode(txBase64));
      expect(fee.coins, isEmpty);
      expect(fee.gasLimit, 90000);
      HDKeyService.zeroKey(privKey);
    });

    test('simulation tx has no pubkey, empty signature and no fee', () {
      final txBase64 = TxBuilder.buildForSimulation(
        messages: [_sampleSend()],
        sequence: 5,
      );
      final raw = base64Decode(txBase64);

      Uint8List? authInfo;
      final signatures = <Uint8List>[];
      final reader = ProtobufReader(raw);
      while (reader.hasMore) {
        final (field, wireType) = reader.readTag();
        if (field == 2) {
          authInfo = reader.readBytes();
        } else if (field == 3) {
          signatures.add(reader.readBytes());
        } else {
          reader.skip(wireType);
        }
      }
      expect(signatures.length, 1);
      expect(signatures.single, isEmpty);

      final ai = ProtobufReader(authInfo!);
      Uint8List? signerInfo;
      while (ai.hasMore) {
        final (field, wireType) = ai.readTag();
        if (field == 1) {
          signerInfo = ai.readBytes();
        } else {
          ai.skip(wireType);
        }
      }
      final si = ProtobufReader(signerInfo!);
      final siFields = <int>{};
      var sequence = -1;
      while (si.hasMore) {
        final (field, wireType) = si.readTag();
        siFields.add(field);
        if (field == 3) {
          sequence = si.readVarint();
        } else {
          si.skip(wireType);
        }
      }
      expect(siFields.contains(1), false, reason: 'no public key');
      expect(sequence, 5);

      final fee = _decodeFee(raw);
      expect(fee.coins, isEmpty);
      expect(fee.gasLimit, 0);
    });
  });
}

MsgSend _sampleSend() => MsgSend(
      fromAddress: 'gonka1sender',
      toAddress: 'gonka1receiver',
      denom: 'ngonka',
      amount: '1000000000',
    );

({List<(String, String)> coins, int gasLimit}) _decodeFee(Uint8List txRaw) {
  Uint8List? authInfo;
  final raw = ProtobufReader(txRaw);
  while (raw.hasMore) {
    final (field, wireType) = raw.readTag();
    if (field == 2) {
      authInfo = raw.readBytes();
    } else {
      raw.skip(wireType);
    }
  }
  final coins = <(String, String)>[];
  var gasLimit = 0;
  final ai = ProtobufReader(authInfo!);
  while (ai.hasMore) {
    final (field, wireType) = ai.readTag();
    if (field != 2) {
      ai.skip(wireType);
      continue;
    }
    final fee = ProtobufReader(ai.readBytes());
    while (fee.hasMore) {
      final (f, wt) = fee.readTag();
      if (f == 1) {
        final coin = ProtobufReader(fee.readBytes());
        var denom = '';
        var amount = '';
        while (coin.hasMore) {
          final (cf, cwt) = coin.readTag();
          if (cf == 1) {
            denom = coin.readString();
          } else if (cf == 2) {
            amount = coin.readString();
          } else {
            coin.skip(cwt);
          }
        }
        coins.add((denom, amount));
      } else if (f == 2) {
        gasLimit = fee.readVarint();
      } else {
        fee.skip(wt);
      }
    }
  }
  return (coins: coins, gasLimit: gasLimit);
}
