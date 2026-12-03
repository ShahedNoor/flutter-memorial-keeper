/// What signing in did with the memorials made on this device while signed
/// out ("guest" memorials).
sealed class GuestBackupOutcome {
  const GuestBackupOutcome();
}

/// No guest memorials, or the user already chose to keep them local.
final class GuestBackupNotNeeded extends GuestBackupOutcome {
  const GuestBackupNotNeeded();
}

/// Guest memorials were added to the account without asking: the account had
/// nothing to merge with (e.g. a brand-new account), or they were already in
/// its cloud from an earlier install.
final class GuestMemorialsAdopted extends GuestBackupOutcome {
  const GuestMemorialsAdopted(this.count);
  final int count;
}

/// The account already has its own memorials, so the user decides whether
/// these [count] guest memorials join it.
final class GuestBackupNeedsAnswer extends GuestBackupOutcome {
  const GuestBackupNeedsAnswer(this.count);
  final int count;
}
