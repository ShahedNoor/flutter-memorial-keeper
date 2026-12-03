import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../domain/entities/memorial.dart';
import '../../domain/usecases/get_memorials_usecase.dart';
import '../../domain/usecases/add_memorial_usecase.dart';
import '../../domain/usecases/update_memorial_usecase.dart';
import '../../domain/usecases/delete_memorial_usecase.dart';
import '../../domain/usecases/toggle_favorite_usecase.dart';
import '../../domain/usecases/sync_memorials_usecase.dart';
import '../../domain/entities/guest_backup.dart';
import '../../domain/usecases/guest_backup_usecases.dart';

// --- Events ---

sealed class MemorialEvent extends Equatable {
  const MemorialEvent();

  @override
  List<Object?> get props => [];
}

class LoadMemorials extends MemorialEvent {
  const LoadMemorials();
}

class AddMemorialEvent extends MemorialEvent {
  const AddMemorialEvent(this.memorial);
  final Memorial memorial;

  @override
  List<Object?> get props => [memorial];
}

class UpdateMemorialEvent extends MemorialEvent {
  const UpdateMemorialEvent(this.memorial);
  final Memorial memorial;

  @override
  List<Object?> get props => [memorial];
}

class DeleteMemorialEvent extends MemorialEvent {
  const DeleteMemorialEvent(this.id);
  final String id;

  @override
  List<Object?> get props => [id];
}

class ToggleFavoriteEvent extends MemorialEvent {
  const ToggleFavoriteEvent(this.id);
  final String id;

  @override
  List<Object?> get props => [id];
}

class CategoryFilterChanged extends MemorialEvent {
  const CategoryFilterChanged(this.category);
  final String category;

  @override
  List<Object?> get props => [category];
}

class SearchQueryChanged extends MemorialEvent {
  const SearchQueryChanged(this.query);
  final String query;

  @override
  List<Object?> get props => [query];
}

class SyncMemorialsEvent extends MemorialEvent {
  const SyncMemorialsEvent({this.userId, this.isManual = false});
  final String? userId;
  final bool isManual;

  @override
  List<Object?> get props => [userId, isManual];
}

/// A user signed in: settle guest memorials, then sync the account.
class AccountSignedIn extends MemorialEvent {
  const AccountSignedIn(this.userId);
  final String userId;

  @override
  List<Object?> get props => [userId];
}

/// The user signed out: show only this device's guest memorials.
class AccountSignedOut extends MemorialEvent {
  const AccountSignedOut();
}

/// The user's answer to "Back up these memorials to this account?":
/// true = back up, false = keep on this device, null = dismissed (no answer
/// recorded; the home banner still offers it).
class GuestBackupAnswered extends MemorialEvent {
  const GuestBackupAnswered({required this.backUp});
  final bool? backUp;

  @override
  List<Object?> get props => [backUp];
}

// --- States ---

class MemorialState extends Equatable {
  const MemorialState({
    this.memorials = const [],
    this.selectedCategory = 'all',
    this.searchQuery = '',
    this.isLoading = false,
    this.isSyncing = false,
    this.errorMessage,
    this.actionSuccessMessage,
    this.guestCount = 0,
    this.guestBackupPrompt,
  });

  /// Guest memorials on this device that no account has backed up.
  final int guestCount;

  /// Set when the signed-in account already has memorials and the user must
  /// decide whether these [guestBackupPrompt] guest memorials join it.
  final int? guestBackupPrompt;

  final List<Memorial> memorials;
  final String selectedCategory;
  final String searchQuery;
  final bool isLoading;
  final bool isSyncing;
  final String? errorMessage;
  final String? actionSuccessMessage;

  List<Memorial> get familyMemorials =>
      memorials.where((m) => m.category == 'family').toList();

  List<Memorial> get othersMemorials =>
      memorials.where((m) => m.category == 'others').toList();

  List<Memorial> get favoriteMemorials =>
      memorials.where((m) => m.isFavorite).toList();

  List<Memorial> get filteredMemorials {
    return memorials.where((m) {
      final matchesCategory = selectedCategory == 'all' ||
          m.category == selectedCategory ||
          m.relationship == selectedCategory;

      final query = searchQuery.trim().toLowerCase();
      final matchesSearch = query.isEmpty ||
          m.fullName.toLowerCase().contains(query) ||
          (m.arabicName?.toLowerCase().contains(query) ?? false) ||
          m.displayRelationship.toLowerCase().contains(query) ||
          (m.cemeteryName?.toLowerCase().contains(query) ?? false) ||
          (m.cemeteryArea?.toLowerCase().contains(query) ?? false) ||
          (m.gravePlot?.toLowerCase().contains(query) ?? false);

      return matchesCategory && matchesSearch;
    }).toList();
  }

  MemorialState copyWith({
    List<Memorial>? memorials,
    String? selectedCategory,
    String? searchQuery,
    bool? isLoading,
    bool? isSyncing,
    String? errorMessage,
    String? actionSuccessMessage,
    bool clearActionSuccess = false,
    bool clearError = false,
    int? guestCount,
    int? guestBackupPrompt,
    bool clearGuestBackupPrompt = false,
  }) {
    return MemorialState(
      memorials: memorials ?? this.memorials,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      searchQuery: searchQuery ?? this.searchQuery,
      isLoading: isLoading ?? this.isLoading,
      isSyncing: isSyncing ?? this.isSyncing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      actionSuccessMessage: clearActionSuccess
          ? null
          : (actionSuccessMessage ?? this.actionSuccessMessage),
      guestCount: guestCount ?? this.guestCount,
      guestBackupPrompt: clearGuestBackupPrompt
          ? null
          : (guestBackupPrompt ?? this.guestBackupPrompt),
    );
  }

  @override
  List<Object?> get props => [
        memorials,
        selectedCategory,
        searchQuery,
        isLoading,
        isSyncing,
        errorMessage,
        actionSuccessMessage,
        guestCount,
        guestBackupPrompt,
      ];
}

// --- BLoC ---

class MemorialBloc extends Bloc<MemorialEvent, MemorialState> {
  MemorialBloc({
    required GetMemorialsUseCase getMemorialsUseCase,
    required AddMemorialUseCase addMemorialUseCase,
    required UpdateMemorialUseCase updateMemorialUseCase,
    required DeleteMemorialUseCase deleteMemorialUseCase,
    required ToggleFavoriteUseCase toggleFavoriteUseCase,
    required SyncMemorialsUseCase syncMemorialsUseCase,
    required PrepareGuestBackupUseCase prepareGuestBackupUseCase,
    required AnswerGuestBackupUseCase answerGuestBackupUseCase,
    required CountGuestMemorialsUseCase countGuestMemorialsUseCase,
  })  : _getMemorialsUseCase = getMemorialsUseCase,
        _addMemorialUseCase = addMemorialUseCase,
        _updateMemorialUseCase = updateMemorialUseCase,
        _deleteMemorialUseCase = deleteMemorialUseCase,
        _toggleFavoriteUseCase = toggleFavoriteUseCase,
        _syncMemorialsUseCase = syncMemorialsUseCase,
        _prepareGuestBackupUseCase = prepareGuestBackupUseCase,
        _answerGuestBackupUseCase = answerGuestBackupUseCase,
        _countGuestMemorialsUseCase = countGuestMemorialsUseCase,
        super(const MemorialState(isLoading: true)) {
    on<LoadMemorials>(_onLoadMemorials);
    on<AddMemorialEvent>(_onAddMemorial);
    on<UpdateMemorialEvent>(_onUpdateMemorial);
    on<DeleteMemorialEvent>(_onDeleteMemorial);
    on<ToggleFavoriteEvent>(_onToggleFavorite);
    on<CategoryFilterChanged>(_onCategoryFilterChanged);
    on<SearchQueryChanged>(_onSearchQueryChanged);
    on<SyncMemorialsEvent>(_onSyncMemorials);
    on<AccountSignedIn>(_onAccountSignedIn);
    on<AccountSignedOut>(_onAccountSignedOut);
    on<GuestBackupAnswered>(_onGuestBackupAnswered);
  }

  final PrepareGuestBackupUseCase _prepareGuestBackupUseCase;
  final AnswerGuestBackupUseCase _answerGuestBackupUseCase;
  final CountGuestMemorialsUseCase _countGuestMemorialsUseCase;

  /// The signed-in account, for answering the guest backup question.
  String? _userId;

  final GetMemorialsUseCase _getMemorialsUseCase;
  final AddMemorialUseCase _addMemorialUseCase;
  final UpdateMemorialUseCase _updateMemorialUseCase;
  final DeleteMemorialUseCase _deleteMemorialUseCase;
  final ToggleFavoriteUseCase _toggleFavoriteUseCase;
  final SyncMemorialsUseCase _syncMemorialsUseCase;

  Future<void> _onLoadMemorials(
    LoadMemorials event,
    Emitter<MemorialState> emit,
  ) async {
    emit(state.copyWith(isLoading: true, clearError: true));
    final result = await _getMemorialsUseCase((
      category: null,
      searchQuery: null,
    ));

    result.fold(
      (failure) => emit(state.copyWith(
        isLoading: false,
        errorMessage: failure.message,
      )),
      (memorials) => emit(state.copyWith(
        isLoading: false,
        memorials: memorials,
        clearError: true,
      )),
    );
  }

  Future<void> _onAddMemorial(
    AddMemorialEvent event,
    Emitter<MemorialState> emit,
  ) async {
    final result = await _addMemorialUseCase(event.memorial);

    await result.fold(
      (failure) async {
        emit(state.copyWith(errorMessage: failure.message));
      },
      (newMemorial) async {
        final updatedList = [newMemorial, ...state.memorials];
        emit(state.copyWith(
          memorials: updatedList,
          actionSuccessMessage: 'Added ${newMemorial.fullName} successfully',
        ));
      },
    );
  }

  Future<void> _onUpdateMemorial(
    UpdateMemorialEvent event,
    Emitter<MemorialState> emit,
  ) async {
    final result = await _updateMemorialUseCase(event.memorial);

    await result.fold(
      (failure) async {
        emit(state.copyWith(errorMessage: failure.message));
      },
      (updated) async {
        final updatedList = state.memorials.map((m) {
          return m.id == updated.id ? updated : m;
        }).toList();
        emit(state.copyWith(
          memorials: updatedList,
          actionSuccessMessage: 'Updated ${updated.fullName} successfully',
        ));
      },
    );
  }

  Future<void> _onDeleteMemorial(
    DeleteMemorialEvent event,
    Emitter<MemorialState> emit,
  ) async {
    final result = await _deleteMemorialUseCase(event.id);

    result.fold(
      (failure) => emit(state.copyWith(errorMessage: failure.message)),
      (_) {
        final updatedList =
            state.memorials.where((m) => m.id != event.id).toList();
        emit(state.copyWith(
          memorials: updatedList,
          actionSuccessMessage: 'Record deleted',
        ));
      },
    );
  }

  Future<void> _onToggleFavorite(
    ToggleFavoriteEvent event,
    Emitter<MemorialState> emit,
  ) async {
    final result = await _toggleFavoriteUseCase(event.id);

    result.fold(
      (failure) => emit(state.copyWith(errorMessage: failure.message)),
      (_) {
        final updatedList = state.memorials.map((m) {
          if (m.id == event.id) {
            return m.copyWith(isFavorite: !m.isFavorite);
          }
          return m;
        }).toList();
        emit(state.copyWith(memorials: updatedList));
      },
    );
  }

  void _onCategoryFilterChanged(
    CategoryFilterChanged event,
    Emitter<MemorialState> emit,
  ) {
    emit(state.copyWith(selectedCategory: event.category));
  }

  void _onSearchQueryChanged(
    SearchQueryChanged event,
    Emitter<MemorialState> emit,
  ) {
    emit(state.copyWith(searchQuery: event.query));
  }

  Future<void> _onSyncMemorials(
    SyncMemorialsEvent event,
    Emitter<MemorialState> emit,
  ) async {
    emit(state.copyWith(isSyncing: true, clearError: true));

    final result = await _syncMemorialsUseCase(event.userId);

    await result.fold(
      (failure) async {
        emit(state.copyWith(
          isSyncing: false,
          errorMessage: event.isManual ? failure.message : null,
        ));
      },
      (syncResult) async {
        // Reload fresh memorial data from SQLite
        final loadResult = await _getMemorialsUseCase((
          category: null,
          searchQuery: null,
        ));

        loadResult.fold(
          (_) => emit(state.copyWith(isSyncing: false)),
          (memorials) => emit(state.copyWith(
            isSyncing: false,
            memorials: memorials,
            actionSuccessMessage:
                event.isManual ? 'Cloud & Local sync completed' : null,
          )),
        );
      },
    );
  }

  Future<void> _onAccountSignedIn(
    AccountSignedIn event,
    Emitter<MemorialState> emit,
  ) async {
    _userId = event.userId;
    emit(state.copyWith(isSyncing: true, clearError: true));

    // On failure (e.g. offline) guest memorials simply stay on the device;
    // the home banner still offers to back them up.
    final outcome = await _prepareGuestBackupUseCase(event.userId);
    final askAbout = outcome.fold(
      (_) => null,
      (o) => switch (o) {
        GuestBackupNeedsAnswer(:final count) => count,
        GuestMemorialsAdopted() || GuestBackupNotNeeded() => null,
      },
    );
    if (askAbout != null) emit(state.copyWith(guestBackupPrompt: askAbout));

    // Guest memorials are never part of an account's sync, so syncing now
    // is safe while the question is still open.
    await _syncMemorialsUseCase(event.userId);
    await _reload(emit);
  }

  Future<void> _onAccountSignedOut(
    AccountSignedOut event,
    Emitter<MemorialState> emit,
  ) async {
    _userId = null;
    emit(state.copyWith(clearGuestBackupPrompt: true));
    await _reload(emit);
  }

  Future<void> _onGuestBackupAnswered(
    GuestBackupAnswered event,
    Emitter<MemorialState> emit,
  ) async {
    final userId = _userId;
    final backUp = event.backUp;
    emit(state.copyWith(clearGuestBackupPrompt: true));
    if (userId == null || backUp == null) return;

    final result =
        await _answerGuestBackupUseCase((userId: userId, backUp: backUp));
    if (backUp && result.isRight()) {
      emit(state.copyWith(isSyncing: true));
      await _syncMemorialsUseCase(userId);
    }
    await _reload(emit);
  }

  /// Reloads the visible memorials and the guest count from the device.
  Future<void> _reload(Emitter<MemorialState> emit) async {
    final memorials = await _getMemorialsUseCase((
      category: null,
      searchQuery: null,
    ));
    final guests = await _countGuestMemorialsUseCase(null);
    emit(state.copyWith(
      isLoading: false,
      isSyncing: false,
      memorials: memorials.getOrElse((_) => state.memorials),
      guestCount: guests.getOrElse((_) => state.guestCount),
    ));
  }
}
