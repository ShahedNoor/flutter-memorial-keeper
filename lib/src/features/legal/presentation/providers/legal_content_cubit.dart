import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:memorialkeeper/src/utils/utils.dart';

import '../../domain/entities/legal_content.dart';
import '../../domain/usecases/legal_content_use_cases.dart';

/// Shows the saved copy of a legal page at once, then swaps in the
/// Firestore version if one is published and it is at least as new.
class LegalContentCubit extends Cubit<RequestState<LegalContent>> {
  LegalContentCubit({
    required this.type,
    required GetLocalLegalContentUseCase getLocal,
    required RefreshLegalContentUseCase refresh,
  })  : _getLocal = getLocal,
        _refresh = refresh,
        super(const RequestInitial());

  final LegalDocumentType type;
  final GetLocalLegalContentUseCase _getLocal;
  final RefreshLegalContentUseCase _refresh;

  Future<void> load() async {
    emit(const RequestLoading());

    final local = await _getLocal(type);
    if (isClosed) return;
    local.fold(
      (failure) => emit(RequestFailure(failure)),
      (content) => emit(RequestSuccess(content)),
    );

    final remote = await _refresh(type);
    if (isClosed) return;
    // A failed refresh (offline, timeout) is fine: the saved copy stays.
    remote.fold((_) {}, (content) {
      if (content == null) return;
      final shown = switch (state) {
        RequestSuccess(:final data) => data,
        _ => null,
      };
      if (shown == null || (!shown.isNewerThan(content) && shown != content)) {
        emit(RequestSuccess(content));
      }
    });
  }
}
