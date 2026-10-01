import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/fee/gas_settings.dart';
import '../../core/transaction/broadcast_service.dart';
import '../../core/transaction/tx_draft.dart';
import 'send_provider.dart';

class GasState {
  final AsyncValue<FeeEstimate> estimate;

  final GasSettings? settings;

  const GasState({required this.estimate, this.settings});

  FeeEstimate? get estimateValue => estimate.valueOrNull;

  List<GasIssue> get issues =>
      settings == null ? const [] : validateGas(settings!, estimateValue);

  bool get canSubmit =>
      settings != null &&
      !estimate.isLoading &&
      !issues.any((i) => i.isBlocking);

  BigInt get fee => settings?.fee ?? BigInt.zero;
}

class GasController extends StateNotifier<GasState> {
  final BroadcastService _broadcast;
  Future<TxDraft> Function()? _buildDraft;
  String? _address;
  int _generation = 0;

  GasController(this._broadcast)
      : super(const GasState(estimate: AsyncValue.loading()));

  Future<void> estimate(TxDraft draft, String fromAddress) =>
      estimateWith(() async => draft, fromAddress);

  Future<void> estimateWith(
    Future<TxDraft> Function() buildDraft,
    String fromAddress,
  ) async {
    _buildDraft = buildDraft;
    _address = fromAddress;
    final generation = ++_generation;
    state = GasState(
      estimate: const AsyncValue.loading(),
      settings: state.settings,
    );
    try {
      final draft = await buildDraft();
      final estimate =
          await _broadcast.estimate(draft: draft, fromAddress: fromAddress);
      if (!mounted || generation != _generation) return;
      final current = state.settings;
      state = GasState(
        estimate: AsyncValue.data(estimate),
        settings: current != null && current.mode == GasMode.manual
            ? current
            : GasSettings.auto(estimate),
      );
    } catch (e, st) {
      if (!mounted || generation != _generation) return;
      final current = state.settings;
      state = GasState(
        estimate: AsyncValue.error(e, st),
        settings:
            current != null && current.mode == GasMode.manual ? current : null,
      );
    }
  }

  Future<void> retry() async {
    final buildDraft = _buildDraft;
    final address = _address;
    if (buildDraft == null || address == null) return;
    await estimateWith(buildDraft, address);
  }

  void applyManual({required int gasLimit, required BigInt gasPrice}) {
    state = GasState(
      estimate: state.estimate,
      settings: GasSettings(
        mode: GasMode.manual,
        gasLimit: gasLimit,
        gasPrice: gasPrice,
      ),
    );
  }

  void resetAuto() {
    final estimate = state.estimateValue;
    state = GasState(
      estimate: state.estimate,
      settings: estimate == null ? null : GasSettings.auto(estimate),
    );
  }
}

final gasControllerProvider =
    StateNotifierProvider.autoDispose<GasController, GasState>((ref) {
  return GasController(ref.watch(broadcastServiceProvider));
});
