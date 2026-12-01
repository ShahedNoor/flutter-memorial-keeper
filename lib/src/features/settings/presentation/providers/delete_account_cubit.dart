import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:memorialkeeper/src/utils/utils.dart';
import 'package:memorialkeeper/src/features/auth/domain/usecases/delete_account_use_case.dart';

/// Drives the "Delete account" flow. The session ends on its own once Firebase
/// removes the user (the auth stream emits null), so this cubit only reports
/// progress and failures to the settings UI.
class DeleteAccountCubit extends Cubit<RequestState<void>> {
  DeleteAccountCubit({required DeleteAccountUseCase deleteAccount})
      : _deleteAccount = deleteAccount,
        super(const RequestInitial());

  final DeleteAccountUseCase _deleteAccount;

  Future<void> deleteAccount() async {
    if (state is RequestLoading) return;
    emit(const RequestLoading());
    final result = await _deleteAccount(());
    emit(result.fold(RequestFailure.new, (_) => const RequestSuccess(null)));
  }

  void reset() => emit(const RequestInitial());
}
