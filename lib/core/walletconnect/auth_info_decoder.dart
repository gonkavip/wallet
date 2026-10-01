import 'dart:typed_data';
import '../../config/constants.dart';
import '../transaction/protobuf_utils.dart';

class AuthInfoFee {
  final BigInt amount;

  final bool hasOtherDenoms;
  final int gasLimit;

  const AuthInfoFee({
    required this.amount,
    required this.hasOtherDenoms,
    required this.gasLimit,
  });

  bool get exceedsChainMax =>
      amount > BigInt.from(GonkaConstants.maxTxFeeNgonka);
}

class AuthInfoDecoder {
  static AuthInfoFee decodeFee(Uint8List authInfoBytes) {
    var amount = BigInt.zero;
    var otherDenoms = false;
    var gasLimit = 0;
    try {
      final reader = ProtobufReader(authInfoBytes);
      while (reader.hasMore) {
        final (field, wireType) = reader.readTag();
        if (field == 2 && wireType == 2) {
          final fee = ProtobufReader(reader.readBytes());
          while (fee.hasMore) {
            final (f, wt) = fee.readTag();
            if (f == 1 && wt == 2) {
              final coin = ProtobufReader(fee.readBytes());
              var denom = '';
              var value = BigInt.zero;
              while (coin.hasMore) {
                final (cf, cwt) = coin.readTag();
                if (cf == 1 && cwt == 2) {
                  denom = coin.readString();
                } else if (cf == 2 && cwt == 2) {
                  value = BigInt.tryParse(coin.readString()) ?? BigInt.zero;
                } else {
                  coin.skip(cwt);
                }
              }
              if (denom == GonkaConstants.baseDenom) {
                amount += value;
              } else if (value > BigInt.zero) {
                otherDenoms = true;
              }
            } else if (f == 2 && wt == 0) {
              gasLimit = fee.readVarint();
            } else {
              fee.skip(wt);
            }
          }
        } else {
          reader.skip(wireType);
        }
      }
    } catch (_) {
    }
    return AuthInfoFee(
      amount: amount,
      hasOtherDenoms: otherDenoms,
      gasLimit: gasLimit,
    );
  }
}
