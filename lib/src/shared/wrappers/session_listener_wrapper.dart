import 'package:memorialkeeper/src/imports/core_imports.dart';
import 'package:memorialkeeper/src/imports/packages_imports.dart';

import 'package:memorialkeeper/src/features/auth/presentation/providers/session_bloc.dart';
import 'package:memorialkeeper/src/features/memorials/presentation/providers/memorial_bloc.dart';
import 'package:memorialkeeper/src/features/memorials/presentation/widgets/guest_backup_sheet.dart';

class SessionListenerWrapper extends StatelessWidget {
  final Widget child;
  const SessionListenerWrapper({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<SessionBloc, SessionState>(
          listenWhen: (prev, next) => prev.runtimeType != next.runtimeType,
          listener: (context, state) {
            switch (state) {
              case SessionUnknown():
                break;
              case SessionAuthenticated(:final user):
                FlutterNativeSplash.remove();
                context.read<MemorialBloc>().add(AccountSignedIn(user.id));
              case SessionUnauthenticated():
                FlutterNativeSplash.remove();
                context.read<MemorialBloc>().add(const AccountSignedOut());
            }
          },
        ),
        // Signed in to an account that already has memorials while this
        // device has memorials made as a guest: ask before merging them.
        BlocListener<MemorialBloc, MemorialState>(
          listenWhen: (prev, next) =>
              next.guestBackupPrompt != null &&
              prev.guestBackupPrompt != next.guestBackupPrompt,
          listener: (context, state) async {
            final sheetContext = rootContext;
            final count = state.guestBackupPrompt;
            if (sheetContext == null || count == null) return;
            final bloc = context.read<MemorialBloc>();
            final backUp = await showGuestBackupSheet(sheetContext, count);
            // Dismissed: no answer recorded; the home status card still offers it.
            bloc.add(GuestBackupAnswered(backUp: backUp));
          },
        ),
      ],
      child: child,
    );
  }
}
